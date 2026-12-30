// Adapted from Talkify by Tornike Gomareli.
// Copyright (c) 2026 Tornike Gomareli. Licensed under the MIT License.
// See ThirdPartyNotices/Talkify-MIT-LICENSE.

import Foundation
import Translation

/// One of the two files that import Translation. Everything above it works in
/// `TalkifyTranslationPair` and `TalkifyTranslationAvailability`, so the framework can be
/// faked at the seam and cannot leak into the rest of the app.
@available(macOS 26.0, *)
extension TalkifyTranslationService.Client {
  static var live: Self {
    let translator = TalkifyLiveTranslator()
    return Self(
      availability: { await translator.availability(of: $0) },
      prepare: { try await translator.prepare($0) },
      translate: { try await translator.translate($1, with: $0) },
      candidateTargets: { await supportedTargetLanguages() },
      retain: { await translator.retain($0) },
      shutDown: { await translator.shutDown() }
    )
  }
}

/// Read outside any actor on purpose. `supportedLanguages` is a nonisolated
/// async property on a non-Sendable class, so reading it from inside an actor
/// is a Swift 6 error: the class would have to leave that actor's isolation.
/// The same shape blocks `TranslationSession.isReady`, which is why nothing
/// here uses it.
@available(macOS 26.0, *)
private func supportedTargetLanguages() async -> [Locale.Language] {
  await LanguageAvailability().supportedLanguages
}

/// Holds the prewarmed sessions.
///
/// An actor because `TranslationSession` is not Sendable: it never leaves this
/// actor's isolation, and the box below exists only so a `Task` can carry one
/// between two points inside it.
@available(macOS 26.0, *)
private actor TalkifyLiveTranslator {
  /// `Task` requires a Sendable success value. The session inside never
  /// crosses an isolation boundary, so the box is a compiler formality rather
  /// than a claim about the session. Same box, same reason, as
  /// `SpeechRecognitionService.PreparedSession`.
  private struct Held: @unchecked Sendable {
    let session: TranslationSession
  }

  private var sessions: [TalkifyTranslationPair: Held] = [:]
  /// Only the selected-text and live-transcript pairs are retained. Sessions
  /// for older targets are released after any in-flight translation completes.
  private var retained: Set<TalkifyTranslationPair> = []
  private var isShuttingDown = false
  /// In-flight builds, so pressing the translate key while a model downloads
  /// joins that download instead of starting a second install of the same pair.
  private var buildTasks: [TalkifyTranslationPair: Task<Held, any Error>] = [:]

  func availability(of pair: TalkifyTranslationPair) async -> TalkifyTranslationAvailability {
    switch await LanguageAvailability().status(from: pair.source, to: pair.target) {
    case .installed: .installed
    case .supported: .downloadable
    case .unsupported: .unsupported
    @unknown default: .unsupported
    }
  }

  func prepare(_ pair: TalkifyTranslationPair) async throws {
    guard !isShuttingDown else { throw CancellationError() }
    _ = try await held(for: pair)
  }

  func translate(_ text: String, with pair: TalkifyTranslationPair) async throws -> String {
    guard !isShuttingDown else { throw CancellationError() }
    let held = try await held(for: pair)
    try Task.checkCancellation()
    return try await withTaskCancellationHandler {
      try await held.session.translate(text).targetText
    } onCancel: {
      // Cancelling is not free: a cancelled session throws alreadyCancelled
      // from then on, so it has to be thrown away rather than reused. This one
      // and no other: by the time a timed-out translation unwinds, the target
      // may have moved away and back, and a newer session for the same pair
      // would then be the one thrown away.
      Task { await self.discard(held.session, for: pair) }
      held.session.cancel()
    }
  }

  /// Drops every held pair outside this small active set, without cancelling what it drops.
  ///
  /// Dropping, not cancelling, because a session this actor no longer wants
  /// can still be translating for a dictation session that snapshotted it at
  /// its start (ADR-0004). Cancelling would fail that translation and send the
  /// user's words to the rescue path over a Settings change they made after
  /// they finished speaking. Releasing the reference lets the session
  /// deallocate once the translation using it returns, and a build task that
  /// completes after being dropped no longer owns its slot, so it cannot
  /// reinstall itself.
  func retain(_ pairs: Set<TalkifyTranslationPair>) async {
    guard !isShuttingDown else { return }
    retained = pairs
    sessions = sessions.filter { pairs.contains($0.key) }
    buildTasks = buildTasks.filter { pairs.contains($0.key) }
  }

  /// Cancels everything, because the process is going away and there is no
  /// later translation left to protect.
  func shutDown() async {
    isShuttingDown = true
    for held in sessions.values { held.session.cancel() }
    sessions.removeAll()
    for task in buildTasks.values { task.cancel() }
    buildTasks.removeAll()
  }

  /// Drops one session, and only if it is still the one held for its pair.
  ///
  /// Nothing is done about builds in flight: a build for this pair started
  /// after this session was cancelled is newer work, and cancelling it would
  /// leave the current target with no model at all.
  private func discard(_ session: TranslationSession, for pair: TalkifyTranslationPair) {
    guard sessions[pair]?.session === session else { return }
    sessions[pair] = nil
  }

  /// Waits for the shared build without letting one caller cancel it for
  /// every other caller. The caller checks its own cancellation after the
  /// shared result arrives; shutdown remains the owner that cancels the build.
  private func value(of task: Task<Held, any Error>) async throws -> Held {
    let held = try await task.value
    try Task.checkCancellation()
    return held
  }

  /// One build per pair, however many callers arrive. `prepareTranslation()`
  /// suspends while a model downloads, and this actor is reentrant across that
  /// suspension, so without the task table two presses start two installs.
  private func held(for pair: TalkifyTranslationPair) async throws -> Held {
    guard !isShuttingDown else { throw CancellationError() }
    try Task.checkCancellation()
    if let existing = sessions[pair] { return existing }
    if let building = buildTasks[pair] {
      return try await resolve(building, for: pair)
    }

    let task = Task<Held, any Error> {
      let session = TranslationSession(installedSource: pair.source, target: pair.target)
      try await session.prepareTranslation()
      return Held(session: session)
    }
    buildTasks[pair] = task
    return try await resolve(task, for: pair)
  }

  /// Every waiter follows the same completion path. In particular, a caller
  /// that joined an existing build must also publish the prepared session and
  /// clear the build slot; otherwise the completed task remains cached forever.
  private func resolve(_ task: Task<Held, any Error>, for pair: TalkifyTranslationPair) async throws -> Held {
    do {
      let built = try await value(of: task)
      // Only the build that still owns the slot may claim it: a retain that
      // dropped this pair mid-build must not have its decision undone.
      if buildTasks[pair] == task {
        buildTasks[pair] = nil
        // Built for the pair still wanted: keep it. Built for one a language
        // change has passed: hand it back and hold nothing, or the model stays
        // loaded until the next target change or the quit.
        if retained.contains(pair) { sessions[pair] = built }
      }
      return built
    } catch {
      // A cancelled waiter must not remove a shared build that another waiter
      // still needs. A later waiter will clear a completed failed task.
      if buildTasks[pair] == task, !Task.isCancelled { buildTasks[pair] = nil }
      throw error
    }
  }
}
