// Adapted from Talkify by Tornike Gomareli.
// Copyright (c) 2026 Tornike Gomareli. Licensed under the MIT License.
// See ThirdPartyNotices/Talkify-MIT-LICENSE.

import Foundation

/// A cancellation-aware, one-shot timeout race. The operation runs in an
/// unstructured task so a non-cooperative framework child cannot keep the
/// caller suspended after the deadline. The lock protects the continuation
/// and result because completion may race continuation installation.
private final class TalkifyTranslationTimeoutRace<Value: Sendable>: @unchecked Sendable {
  private let lock = NSLock()
  private var continuation: CheckedContinuation<Value, any Error>?
  private var pendingResult: Result<Value, any Error>?
  private var operationTask: Task<Void, Never>?
  private var timeoutTask: Task<Void, Never>?
  private var isFinished = false

  func run(
    timeout: Duration,
    operation: @escaping @Sendable () async throws -> Value
  ) async throws -> Value {
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        let operationTask = Task {
          do {
            self.finish(.success(try await operation()))
          } catch {
            self.finish(.failure(error))
          }
        }
        let timeoutTask = Task {
          do {
            try await Task.sleep(for: timeout)
          } catch {
            return
          }
          self.finish(.failure(TalkifyTranslationFailure.timedOut))
        }
        install(
          continuation,
          operationTask: operationTask,
          timeoutTask: timeoutTask
        )
      }
    } onCancel: {
      self.finish(.failure(CancellationError()))
    }
  }

  private func install(
    _ continuation: CheckedContinuation<Value, any Error>,
    operationTask: Task<Void, Never>,
    timeoutTask: Task<Void, Never>
  ) {
    lock.lock()
    if isFinished {
      let result = pendingResult
      pendingResult = nil
      lock.unlock()
      operationTask.cancel()
      timeoutTask.cancel()
      if let result { continuation.resume(with: result) }
      return
    }
    self.continuation = continuation
    self.operationTask = operationTask
    self.timeoutTask = timeoutTask
    lock.unlock()
  }

  private func finish(_ result: Result<Value, any Error>) {
    lock.lock()
    guard !isFinished else {
      lock.unlock()
      return
    }
    isFinished = true
    let continuation = self.continuation
    self.continuation = nil
    if continuation == nil { pendingResult = result }
    let operationTask = self.operationTask
    self.operationTask = nil
    let timeoutTask = self.timeoutTask
    self.timeoutTask = nil
    lock.unlock()

    operationTask?.cancel()
    timeoutTask?.cancel()
    continuation?.resume(with: result)
  }
}


/// The policy half of Dictate and Translate: when a pair may be used, how long
/// a translation is allowed to take, and what an empty draft means.
///
/// It holds no framework type. Everything Apple's translator does arrives
/// through `Client`, which is the same shape `TextInsertionService.Dependencies`
/// uses for the pasteboard, and for the same reason: every rule below is then
/// testable without a translator, and the rules are the part that can be wrong.
@available(macOS 26.0, *)
struct TalkifyTranslationService: Sendable {
  struct Client: Sendable {
    var availability: @Sendable (TalkifyTranslationPair) async -> TalkifyTranslationAvailability
    /// Loads the pair's model, downloading it if this Mac does not have it.
    var prepare: @Sendable (TalkifyTranslationPair) async throws -> Void
    var translate: @Sendable (TalkifyTranslationPair, String) async throws -> String
    /// Releases held sessions outside this set. In-flight translations keep
    /// their own references until they finish.
    var retain: @Sendable (Set<TalkifyTranslationPair>) async -> Void
    /// Every language this Mac can translate into, before availability is
    /// known for any particular pair.
    var candidateTargets: @Sendable () async -> [Locale.Language]
    var retain: @Sendable (Set<TalkifyTranslationPair>) async -> Void
    var shutDown: @Sendable () async -> Void
  }

  /// Long enough that a long draft is not cut off by a stopwatch, short enough
  /// that a wedged translator cannot hold the user's words. Measured on this
  /// machine: 250–410ms warm, 590–1050ms cold, for a sentence.
  static let defaultTimeout = Duration.seconds(6)

  let client: Client
  var timeout = Self.defaultTimeout
  /// How often an install is checked, and how long it is given. Apple reports
  /// no progress and its own sheet says minutes, so the budget is generous
  /// and the interval is cheap.
  var installPollInterval = Duration.seconds(1)
  var installBudget = Duration.seconds(600)

  func availability(of pair: TalkifyTranslationPair) async -> TalkifyTranslationAvailability {
    await client.availability(pair)
  }

  /// Loads an installed pair, answering whether it can translate right now.
  ///
  /// Installed is a hard requirement, not a preference. Preparing a pair whose
  /// model is missing does not fetch it; it wants Apple's download sheet, and
  /// with no window to present one the call never returns. That wedged the
  /// held session for the pair, so every later attempt joined the same dead
  /// wait and only relaunching the app cleared it.
  ///
  /// Never throws. A translation model that will not load must not fail the
  /// preparation that plain dictation depends on: the user may never press the
  /// translate key at all, and refusing to dictate because of it would be the
  /// wrong trade.
  func prewarm(_ pair: TalkifyTranslationPair) async -> Bool {
    guard await client.availability(pair) == .installed else { return false }
    do {
      try await client.prepare(pair)
      return true
    } catch {
      return false
    }
  }

  /// Waits for a model Apple was asked to install, answering whether it landed.
  ///
  /// Polled rather than awaited. The install call presents Apple's sheet and
  /// does not return when the download that sheet started finishes, so
  /// availability is the only truthful signal that the model is usable.
  func awaitInstall(_ pair: TalkifyTranslationPair) async -> Bool {
    let deadline = ContinuousClock.now.advanced(by: installBudget)
    while true {
      guard !Task.isCancelled else { return false }
      let availability = await client.availability(pair)
      // A cancelled poll must not report a late installation as success.
      guard !Task.isCancelled else { return false }
      if availability == .installed { return true }
      guard ContinuousClock.now < deadline else { return false }
      do {
        try await Task.sleep(for: installPollInterval)
      } catch {
        return false
      }
    }
  }

  func translate(_ text: String, with pair: TalkifyTranslationPair) async throws -> String {
    // Nothing to translate is not a failure, and Apple's translator reports it
    // as one. A session that heard only silence must not show an error.
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return text
    }
    return try await withTimeout(text, pair)
  }

  /// Live dictation requires an already-installed model. Keep this check inside
  /// the timeout race so a stalled availability query is budgeted too, without
  /// doing a duplicate query before entering the race.
  func translateLive(_ text: String, with pair: TalkifyTranslationPair) async throws -> String {
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return text
    }
    return try await withTimeout(text, pair, requireInstalled: true)
  }

  /// Every target worth offering for this source, named and sorted, with what
  /// this Mac can do about each. Unsupported pairs are dropped rather than
  /// listed and refused, and the source is never offered as its own target.
  func targets(from source: Locale) async -> [TalkifyTranslationTarget] {
    guard let sourceCode = source.language.languageCode?.identifier else { return [] }

    // One row per language, not per regional variant. Apple offers the
    // variants separately (zh-Hans-CN, zh-Hant-TW, es-ES, es-MX, es-419,
    // pt-BR, pt-PT), and listing them all gave three Spanishes and three
    // Chineses with nothing to tell them apart, because the preference stores
    // a language code and drops the region anyway. Installed wins over
    // downloadable, so a language available either way is offered as ready.
    var best: [String: (id: String, availability: TalkifyTranslationAvailability)] = [:]
    for language in await client.candidateTargets() {
      guard let code = language.languageCode?.identifier, code != sourceCode else { continue }
      let pair = TalkifyTranslationPair(source: source.language, target: language)
      let availability = await client.availability(pair)
      guard availability != .unsupported else { continue }
      let identifier = language.minimalIdentifier
      guard let winner = best[code] else {
        best[code] = (identifier, availability)
        continue
      }
      // The variant that answered is the one the row stands for, because the
      // preference stores this identifier and the pair is rebuilt from it.
      // Installed beats downloadable, and among equals the plain language
      // beats a regional variant, so a pick stays "es" rather than "es-MX".
      let isBetter = availability == .installed && winner.availability != .installed
        || availability == winner.availability && identifier == code && winner.id != code
      if isBetter { best[code] = (identifier, availability) }
    }

    let targets = best.map { code, winner in
      TalkifyTranslationTarget(
        id: winner.id,
        name: TalkifySpeechLanguageCatalog.shortName(for: Locale(identifier: code)),
        availability: winner.availability
      )
    }
    // Installed first, because those work now, then alphabetically inside
    // each group so a list of sixteen is scannable.
    return targets.sorted {
      if ($0.availability == .installed) != ($1.availability == .installed) {
        return $0.availability == .installed
      }
      return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
    }
  }

  func retain(_ pairs: Set<TalkifyTranslationPair>) async {
    await client.retain(pairs)
  }

  func shutDown() async {
    await client.shutDown()
  }

  /// Races translation against the budget using unstructured tasks. A
  /// structured task group waits for cancelled children before leaving scope,
  /// so a framework call that ignores cancellation can defeat its timeout.
  /// This one-shot race returns as soon as either side wins; cancellation is
  /// still forwarded to the losing operation so the live client can discard
  /// a cancelled TranslationSession.
  private func withTimeout(
    _ text: String,
    _ pair: TalkifyTranslationPair,
    requireInstalled: Bool = false
  ) async throws -> String {
    let client = client
    return try await TalkifyTranslationTimeoutRace<String>().run(timeout: timeout) {
      // Availability is part of the same budget as translation because this
      // framework query can stall before a session is even requested.
      try Task.checkCancellation()
      let availability = await client.availability(pair)
      try Task.checkCancellation()
      if requireInstalled {
        guard availability == .installed else {
          throw TalkifyTranslationFailure.unsupported
        }
      } else {
        guard availability != .unsupported else {
          throw TalkifyTranslationFailure.unsupported
        }
      }
      try Task.checkCancellation()
      return try await client.translate(pair, text)
    }
  }
}
