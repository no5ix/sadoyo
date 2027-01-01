// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// Runs the pure Talkify reducer against SADOYO-owned speech, insertion, input,
/// and Notch boundaries. Every asynchronous callback is correlated with the
/// session that created it.
@MainActor
@available(macOS 26.0, *)
final class TalkifyDirectDictationController {
    private let speechService: TalkifySpeechRecognitionService
    private let insertionService: TalkifyTextInsertionService
    private let promptShapingService: TalkifyPromptShapingService
    private let locale: Locale
    private let secondaryLocale: Locale?
    private let translationCoordinator: TalkifyTranslationCoordinator
    private let clock = ContinuousClock()
    private let settings: TalkifySettings
    private let isReadAloudSpeaking: @MainActor () -> Bool
    private let stopReadAloud: @MainActor () -> Void
    private let canBeginSession: @MainActor () -> Bool
    private let triggerReadAloud: @MainActor () -> Void
    private let triggerTranslate: @MainActor () -> Void
    private let inputMonitor = TalkifyInputMonitor()
    private let promptArrowHotkeys = TalkifyPromptArrowHotkeys()
    private let soundFeedback = TalkifySoundFeedback()
    private let audioDuckingSession = TalkifyAudioDuckingSession()

    private var machine = TalkifyDictationSessionMachine()
    private var target: TalkifyTextInsertionService.Target?
    private var activeSessionID: UUID?
    private var activeTriggerSlot: TalkifyInputMonitor.TriggerSlot?
    private var sessionTriggerSlot: TalkifyInputMonitor.TriggerSlot?
    private var sessionLocale: Locale?
    private var committedText = ""
    private var volatileText = ""
    private var sessionHistoryEnabled = false
    private var sessionInsertionDestination: TalkifyInsertionDestination = .insert
    private var sessionHistoryFolderURL: URL?
    private var sessionSoundsEnabled = true
    private var sessionSoundVolume = 0.5
    private var sessionDucksOtherAudio = false
    private var sessionShapingEnabled = false
    private var sessionShapingPrompt: TalkifyShapingPrompt?
    /// Translation settings are immutable for the lifetime of a dictation session.
    private var sessionTranslationTargetLanguageIdentifier: String?
    private var sessionLiveTranslationPair: TalkifyTranslationPair?
    /// Only a bounded queue is retained while translation catches up with speech.
    private var liveTranslationPendingSource = ""
    private var liveTranslatedText = ""
    private var liveTranslationRevision = 0
    /// Invalidates a translation result if queue trimming removed its source prefix.
    private var liveTranslationQueueGeneration = 0
    /// A failed request waits for new speech before retrying.
    private var liveTranslationFailedRevision: Int?
    private var liveTranslationTask: Task<Void, Never>?
    private var startTask: Task<Void, Never>?
    private var finishTask: Task<Void, Never>?
    private var cancellationTask: Task<Void, Never>?
    private let usageTracker = TalkifyUsageTracker.shared
    private let historyStore = TalkifyDictationHistoryStore()

    init(
        speechService: TalkifySpeechRecognitionService,
        insertionService: TalkifyTextInsertionService,
        promptShapingService: TalkifyPromptShapingService,
        locale: Locale,
        secondaryLocale: Locale? = nil,
        translationCoordinator: TalkifyTranslationCoordinator,
        settings: TalkifySettings? = nil,
        isReadAloudSpeaking: @escaping @MainActor () -> Bool = { false },
        stopReadAloud: @escaping @MainActor () -> Void = {},
        canBeginSession: @escaping @MainActor () -> Bool = { true },
        triggerReadAloud: @escaping @MainActor () -> Void = {},
        triggerTranslate: @escaping @MainActor () -> Void = {}
    ) {
        self.speechService = speechService
        self.insertionService = insertionService
        self.promptShapingService = promptShapingService
        self.locale = locale
        self.secondaryLocale = secondaryLocale
        self.translationCoordinator = translationCoordinator
        self.settings = settings ?? .shared
        self.isReadAloudSpeaking = isReadAloudSpeaking
        self.stopReadAloud = stopReadAloud
        self.canBeginSession = canBeginSession
        self.triggerReadAloud = triggerReadAloud
        self.triggerTranslate = triggerTranslate
    }

    var isDictating: Bool { machine.state != .idle }

    func start(translationReady: Bool = true) {
        guard TalkifyRuntime.canEnable, settings.isEnabled else { return }
        inputMonitor.onEvent = { [weak self] event in
            self?.handle(event)
        }
        inputMonitor.start(
            triggerKey: settings.triggerKey,
            secondaryTriggerKey: settings.effectiveSecondaryTriggerKey,
            translateTriggerKey: translationReady ? settings.effectiveTranslateTriggerKey : nil,
            mouseTrigger: settings.mouseTrigger,
            readAloudKey: settings.readAloudShortcutKey,
            translateKey: settings.translateShortcutKey
        )
        updateMouseTriggerHandler()
    }

    func updateShortcuts(translationReady: Bool = true) {
        inputMonitor.updateShortcuts(
            triggerKey: settings.triggerKey,
            secondaryTriggerKey: settings.effectiveSecondaryTriggerKey,
            translateTriggerKey: translationReady ? settings.effectiveTranslateTriggerKey : nil,
            mouseTrigger: settings.mouseTrigger,
            readAloudKey: settings.readAloudShortcutKey,
            translateKey: settings.translateShortcutKey
        )
        updateMouseTriggerHandler()
    }

    private func updateMouseTriggerHandler() {
        if settings.mouseTrigger == .none {
            MouseButtonShortcutService.shared.setTalkifyEventHandler(nil)
        } else {
            MouseButtonShortcutService.shared.setTalkifyEventHandler { [weak self] button, isDown in
                MainActor.assumeIsolated {
                    self?.inputMonitor.handleMouseButton(button, isDown: isDown) ?? false
                }
            }
        }
    }

    /// Stops accepting new gestures. If finalization is already in flight,
    /// let it finish and deliver its finalized text before shutting down the
    /// speech service; otherwise cancel the active recognition session.
    func stop() async {
        inputMonitor.onEvent = nil
        inputMonitor.stop()
        promptArrowHotkeys.stop()
        MouseButtonShortcutService.shared.setTalkifyEventHandler(nil)
        soundFeedback.stop()

        if let finishTask {
            await finishTask.value
        } else {
            startTask?.cancel()
            if let startTask { await startTask.value }
            await speechService.cancel()
        }
        if let cancellationTask {
            await cancellationTask.value
        }

        if let activeSessionID {
            NotchService.shared.releaseTalkifyPresentation(sessionID: activeSessionID)
            clearSession(activeSessionID)
        }
    }

    /// Non-blocking termination path for NSApplicationDelegate. Normal feature
    /// disablement uses the async stop() path above.
    func terminate() {
        inputMonitor.onEvent = nil
        inputMonitor.stop()
        promptArrowHotkeys.stop()
        MouseButtonShortcutService.shared.setTalkifyEventHandler(nil)
        soundFeedback.stop()
        audioDuckingSession.restore()
        startTask?.cancel()
        finishTask?.cancel()
        cancellationTask?.cancel()
        liveTranslationTask?.cancel()
        liveTranslationTask = nil
        sessionLiveTranslationPair = nil
        liveTranslationPendingSource = ""
        liveTranslatedText = ""
        liveTranslationRevision = 0
        liveTranslationQueueGeneration = 0
        liveTranslationFailedRevision = nil
        if let activeSessionID {
            NotchService.shared.releaseTalkifyPresentation(sessionID: activeSessionID)
        }
        activeSessionID = nil
        activeTriggerSlot = nil
        target = nil
    }

    private func handle(_ event: TalkifyInputMonitor.Event) {
        switch event {
        case let .triggerPressed(slot):
            guard activeTriggerSlot == nil else { return }
            activeTriggerSlot = slot
            send(.triggerPressed(now: clock.now))
        case let .triggerReleased(slot):
            guard activeTriggerSlot == slot else { return }
            activeTriggerSlot = nil
            send(.triggerReleased(now: clock.now))
        case .escapePressed:
            send(.escapePressed(now: clock.now))
        case .readAloudPressed:
            guard !isDictating else { return }
            triggerReadAloud()
        case .translatePressed:
            guard !isDictating else { return }
            triggerTranslate()
        }
    }

    private func send(_ action: TalkifyDictationSessionMachine.Action) {
        let effects = machine.reduce(action)
        for effect in effects {
            execute(effect)
        }
    }

    private func execute(_ effect: TalkifyDictationSessionMachine.Effect) {
        switch effect {
        case .checkAndBegin:
            checkAndBegin()
        case .beginRecognition:
            beginRecognitionWhenExpanded()
        case let .finishRecognition(speakingDuration, deliversText):
            finishRecognition(speakingDuration: speakingDuration, deliversText: deliversText)
        case .cancelRecognition:
            cancelRecognition()
        case .setEscapeCapture:
            // Escape is observed by the non-consuming input monitor for the
            // controller's lifetime; the reducer decides whether it matters.
            break
        case let .showListening(latched):
            showListening(latched: latched)
        case .showLatched:
            updatePresentation(phase: .latched)
        case .showLiveText:
            updatePresentation(phase: .transcribing)
        case .showFinalizing:
            updatePresentation(phase: .finalizing)
        case .notifyRecording:
            break
        case .triggerReadAloud:
            // Read Aloud is controlled by TalkifyCoordinator. The dictation
            // reducer never starts it while a recording session is active.
            break
        }
    }

    /// All permission and focused-target checks happen synchronously before
    /// the reducer approves a session. That preserves release events while
    /// avoiding an async permission race during the hold gesture.
    private func checkAndBegin() {
        guard canBeginSession() else {
            send(.beginRejected)
            return
        }
        if isReadAloudSpeaking() {
            stopReadAloud()
            send(.beginRejected)
            return
        }
        // Also invalidate a selection-copy or translation still pending before
        // AVSpeechSynthesizer has begun speaking; it must not start audio over
        // the microphone after this dictation session begins.
        stopReadAloud()
        guard TalkifyRuntime.canEnable,
              settings.isEnabled,
              TalkifyPermissionService.hasAccessibilityAccess,
              let capturedTarget = insertionService.captureFocusedTarget(),
              !capturedTarget.isSecure else {
            send(.beginRejected)
            return
        }

        target = capturedTarget
        sessionTriggerSlot = activeTriggerSlot ?? .primary
        sessionLocale = sessionTriggerSlot == .secondary ? secondaryLocale : locale
        guard sessionLocale != nil else {
            target = nil
            sessionTriggerSlot = nil
            send(.beginRejected)
            return
        }
        sessionSoundsEnabled = settings.soundsEnabled
        sessionSoundVolume = settings.soundVolume
        sessionDucksOtherAudio = settings.duckOtherAudioWhileDictating
        soundFeedback.play(.begin, enabled: sessionSoundsEnabled, volume: sessionSoundVolume)
        sessionInsertionDestination = settings.insertionDestination
        sessionHistoryFolderURL = settings.resolvedHistoryFolderURL
        sessionTranslationTargetLanguageIdentifier = settings.translationTargetLanguageIdentifier
        sessionLiveTranslationPair = settings.liveTranscriptTranslationTargetLanguageIdentifier.map {
            TalkifyTranslationPair(source: (sessionLocale ?? locale).language, target: Locale.Language(identifier: $0))
        }
        let isReadOnlyLiveTranslation = sessionLiveTranslationPair != nil
        sessionHistoryEnabled = settings.saveDictationHistory && !isReadOnlyLiveTranslation
        sessionShapingEnabled = settings.promptShapingEnabled && !isReadOnlyLiveTranslation
        sessionShapingPrompt = isReadOnlyLiveTranslation
            ? nil
            : settings.shapingPrompts.first { $0.id == settings.selectedShapingPromptID }
        liveTranslationPendingSource = ""
        liveTranslatedText = ""
        liveTranslationRevision = 0
        liveTranslationQueueGeneration = 0
        liveTranslationFailedRevision = nil
        if sessionShapingEnabled, settings.shapingPrompts.count > 1 {
            promptArrowHotkeys.onPrevious = { [weak self] in self?.cycleShapingPrompt(direction: -1) }
            promptArrowHotkeys.onNext = { [weak self] in self?.cycleShapingPrompt(direction: 1) }
            if !promptArrowHotkeys.setEnabled(true) {
                TalkifyLog.session.error("Prompt Shaping arrow shortcuts could not be registered")
            }
        }
        activeSessionID = UUID()
        committedText = ""
        volatileText = ""
        send(.beginApproved)
    }

    /// Phase B of the startup: the island's opening owns this timing. The
    /// microphone, the SpeechAnalyzer, and the level taps start only when that
    /// animation has actually settled, so none of dictation's expensive setup
    /// rides on the spring. The completion is the island's own animation
    /// report, not a guess at its duration.
    private func beginRecognitionWhenExpanded() {
        guard let sessionID = activeSessionID else {
            send(.recognitionFailed(wasCancelled: true))
            return
        }
        NotchService.shared.whenTalkifyPresentationSettled(sessionID: sessionID) { [weak self] in
            guard let self, self.activeSessionID == sessionID else { return }
            // The session may have stopped, been replaced, or been cancelled
            // while the island opened. A session that finished the gesture
            // during the opening (a quick tap) still starts, because the
            // reducer's finish-queued-while-starting rule delivers its text
            // once recognition reports in; a cancelling session starts nothing.
            switch self.machine.state {
            case .starting, .finishing:
                self.beginRecognition()
            case .idle, .recording, .cancelling:
                break
            }
        }
    }

    private func beginRecognition() {
        guard let sessionID = activeSessionID else {
            send(.recognitionFailed(wasCancelled: true))
            return
        }

        let recognitionLocale = sessionLocale ?? locale
        let retainTranscript = sessionLiveTranslationPair == nil
        if sessionDucksOtherAudio { audioDuckingSession.duck() }
        startTask = Task { [weak self, speechService] in
            do {
                try await speechService.start(
                    locale: recognitionLocale,
                    updateHandler: { [weak self] update in
                        Task { @MainActor [weak self] in
                            self?.receive(update, for: sessionID)
                        }
                    },
                    failureHandler: { [weak self] message in
                        Task { @MainActor [weak self] in
                            self?.recognitionFailed(message, for: sessionID)
                        }
                    },
                    levelHandler: { [weak self] level in
                        Task { @MainActor [weak self] in
                            self?.receiveAudioLevel(level, for: sessionID)
                        }
                    },
                    retainTranscript: retainTranscript
                )
                await MainActor.run { [weak self] in
                    guard let self, self.activeSessionID == sessionID else { return }
                    self.startTask = nil
                    self.send(.recognitionStarted(now: self.clock.now))
                }
            } catch {
                let wasCancelled = Task.isCancelled
                await MainActor.run { [weak self] in
                    guard let self, self.activeSessionID == sessionID else { return }
                    self.startTask = nil
                    self.send(.recognitionFailed(wasCancelled: wasCancelled))
                    if wasCancelled {
                        self.clearSession(sessionID)
                    }
                }
            }
        }
    }

    private func receive(_ update: TalkifySpeechRecognitionService.Update, for sessionID: UUID) {
        guard activeSessionID == sessionID else { return }
        committedText = update.finalizedText
        volatileText = update.volatileText
        if sessionLiveTranslationPair != nil {
            // Translate only newly finalized speech. The recognizer and HUD
            // retain a rolling display window, never a session-long transcript.
            scheduleLiveTranslation(update.finalizedChunk, for: sessionID)
        }
        send(.updateReceived)
    }

    /// Translates newly finalized speech from a bounded queue. The subtitle
    /// surface keeps only its newest window, and a slow model cannot turn the
    /// pending work queue into another full transcript.
    private func scheduleLiveTranslation(_ finalizedChunk: String, for sessionID: UUID) {
        guard sessionLiveTranslationPair != nil else { return }
        if !finalizedChunk.isEmpty {
            let previousPendingSource = liveTranslationPendingSource
            liveTranslationPendingSource = Self.appendPendingBounded(
                previousPendingSource,
                finalizedChunk,
                limit: 2_400
            )
            if !previousPendingSource.isEmpty,
               !liveTranslationPendingSource.hasPrefix(previousPendingSource) {
                liveTranslationQueueGeneration += 1
            }
            liveTranslationRevision += 1
            liveTranslationFailedRevision = nil
        }
        guard liveTranslationTask == nil,
              !liveTranslationPendingSource.isEmpty,
              liveTranslationFailedRevision != liveTranslationRevision else { return }

        liveTranslationTask = Task { [weak self, translationCoordinator = self.translationCoordinator] in
            do {
                try await Task.sleep(for: .milliseconds(180))
            } catch {
                // Cancellation is handled by the loop condition below.
            }

            translationLoop: while !Task.isCancelled {
                guard let self, self.activeSessionID == sessionID,
                      let pair = self.sessionLiveTranslationPair else { break }
                let piece = TalkifyLiveTranslationChunk.next(from: self.liveTranslationPendingSource)
                guard !piece.consumedSource.isEmpty else { break }

                // Whitespace belongs to source coverage but needs no request.
                guard !piece.translationInput.isEmpty else {
                    self.liveTranslationPendingSource = String(
                        self.liveTranslationPendingSource.dropFirst(piece.consumedSource.count)
                    )
                    continue
                }

                let queueGeneration = self.liveTranslationQueueGeneration
                var translated: String?
                for attempt in 0..<3 {
                    guard !Task.isCancelled, self.activeSessionID == sessionID else { break }
                    do {
                        translated = try await translationCoordinator.translateLive(
                            piece.translationInput,
                            with: pair
                        )
                        break
                    } catch is CancellationError {
                        break
                    } catch let failure as TalkifyTranslationFailure {
                        TalkifyLog.session.error(
                            "live transcript translation stopped: \(String(describing: failure), privacy: .public)"
                        )
                        break
                    } catch {
                        TalkifyLog.session.error(
                            "live transcript translation failed (attempt \(attempt + 1)): \(String(describing: error), privacy: .public)"
                        )
                        guard attempt < 2, !Task.isCancelled else { break }
                        do {
                            try await Task.sleep(for: .milliseconds(300 * (attempt + 1)))
                        } catch {
                            break
                        }
                    }
                }

                guard !Task.isCancelled, self.activeSessionID == sessionID else { break }
                // A full queue may have dropped this in-flight chunk while the
                // model was suspended. Never append a translation for text
                // that is no longer at the head of the pending window.
                guard self.liveTranslationQueueGeneration == queueGeneration else {
                    continue translationLoop
                }
                guard let translated else {
                    // Keep the bounded pending text, but do not spin on a
                    // stable failure. New finalized speech permits one retry.
                    self.liveTranslationFailedRevision = self.liveTranslationRevision
                    break
                }

                // The queue is append-only while this task runs, so the exact
                // consumed prefix remains valid even if more speech arrived.
                guard self.liveTranslationPendingSource.hasPrefix(piece.consumedSource) else {
                    break translationLoop
                }
                self.liveTranslationPendingSource = String(
                    self.liveTranslationPendingSource.dropFirst(piece.consumedSource.count)
                )
                let separator = Self.liveTranslationSeparator(for: pair.target)
                self.liveTranslatedText = Self.appendBounded(
                    TalkifyLiveTranslationChunk.join(
                        self.liveTranslatedText,
                        translated,
                        separator: separator
                    ),
                    limit: 1_200
                )
                self.updatePresentation(
                    phase: NotchService.shared.talkifyPresentation?.phase ?? .listening
                )
            }

            if let self, self.activeSessionID == sessionID {
                self.liveTranslationTask = nil
                // Drain queued speech after a successful pass. A failed pass
                // waits until the next recognition update changes the revision.
                if !self.liveTranslationPendingSource.isEmpty,
                   self.liveTranslationFailedRevision != self.liveTranslationRevision {
                    self.scheduleLiveTranslation("", for: sessionID)
                }
            }
        }
    }

    private static func appendPendingBounded(_ existing: String, _ added: String, limit: Int) -> String {
        guard limit > 0 else { return "" }
        let combined = existing + added
        guard combined.count > limit else { return combined }
        let suffix = String(combined.suffix(limit))
        guard let boundary = suffix.firstIndex(where: \.isWhitespace) else { return suffix }
        return String(suffix[suffix.index(after: boundary)...])
    }

    private static func appendBounded(_ text: String, limit: Int) -> String {
        guard limit > 0 else { return "" }
        return text.count > limit ? String(text.suffix(limit)) : text
    }

    private static func liveTranslationSeparator(for language: Locale.Language) -> String {
        // These writing systems conventionally do not separate words with
        // spaces. Adding one at every chunk boundary makes a long live
        // translation visibly and linguistically fragmented.
        let code = language.languageCode?.identifier.lowercased() ?? ""
        return ["zh", "yue", "ja", "ko", "th", "lo", "km", "my"].contains(code) ? "" : " "
    }

    private func receiveAudioLevel(_ level: Float, for sessionID: UUID) {
        guard activeSessionID == sessionID else { return }
        NotchService.shared.updateTalkifyAudioLevel(sessionID: sessionID, level: Double(level))
    }

    private func recognitionFailed(_ message: String, for sessionID: UUID) {
        guard activeSessionID == sessionID else { return }
        TalkifyLog.session.error("dictation recognition failed: \(message, privacy: .public)")
        send(.recognitionFailed(wasCancelled: false))
    }

    /// The shared end of a session: the stop gesture and Escape both run
    /// this. `deliversText` is false for Escape: recognition finalizes and
    /// the island closes exactly as it does for the stop gesture, and the
    /// transcript is dropped - no shaping, translation, history, insertion,
    /// or metrics run.
    private func finishRecognition(speakingDuration: TimeInterval, deliversText: Bool) {
        guard let sessionID = activeSessionID else { return }
        let destination = sessionInsertionDestination
        let target = self.target
        let shouldShape = sessionShapingEnabled
        let shouldSaveHistory = sessionHistoryEnabled
        let shapingPrompt = sessionShapingPrompt
        let shapingService = promptShapingService
        let historyStore = self.historyStore
        let sourceApplicationName = target?.applicationName
        let historyFolder = sessionHistoryFolderURL ?? settings.resolvedHistoryFolderURL
        let triggerSlot = sessionTriggerSlot ?? .primary
        let sourceLocale = sessionLocale ?? locale
        let translationTarget = sessionTranslationTargetLanguageIdentifier
        let isReadOnlyLiveTranslation = sessionLiveTranslationPair != nil

        finishTask = Task { [weak self, speechService, insertionService, shapingService, historyStore, translationCoordinator] in
            do {
                let spokenText = try await speechService.finish()
                try Task.checkCancellation()
                if !deliversText || isReadOnlyLiveTranslation {
                    // Escape and live subtitle sessions finalize recognition
                    // only to close cleanly. Neither retains, saves, shapes,
                    // inserts, nor copies the recognized text.
                    _ = spokenText
                    await MainActor.run { [weak self] in
                        guard let self, self.activeSessionID == sessionID else { return }
                        self.finishTask = nil
                        self.endSession(sessionID)
                    }
                    return
                }
                var translatedText: String?
                var translationRecord: TalkifyDictationHistoryStore.Translation?
                var deliveryDestination = destination
                if triggerSlot == .translate, let translationTarget, !spokenText.isEmpty {
                    let targetLanguage = Locale.Language(identifier: translationTarget)
                    let pair = TalkifyTranslationPair(source: sourceLocale.language, target: targetLanguage)
                    do {
                        guard await translationCoordinator.canTranslate(pair) else {
                            throw NSError(domain: "TalkifyTranslation", code: 1, userInfo: [NSLocalizedDescriptionKey: "The selected translation model is not ready."])
                        }
                        let translated = try await translationCoordinator.translate(spokenText, with: pair)
                        try Task.checkCancellation()
                        translatedText = translated
                        translationRecord = TalkifyDictationHistoryStore.Translation(
                            spokenTag: sourceLocale.language.languageCode?.identifier.uppercased() ?? "SRC",
                            deliveredTag: targetLanguage.languageCode?.identifier.uppercased() ?? "DST",
                            text: translated
                        )
                    } catch {
                        deliveryDestination = .clipboardOnly
                        TalkifyLog.delivery.error("dictation translation failed; preserving spoken text on clipboard: \(error.localizedDescription, privacy: .public)")
                    }
                }
                let unshapedText = translatedText ?? spokenText
                var finalText = unshapedText
                if shouldShape, let shapingPrompt, !unshapedText.isEmpty {
                    await MainActor.run { [weak self] in
                        self?.updatePresentation(phase: .shaping)
                    }
                    finalText = await shapingService.shape(unshapedText, with: shapingPrompt)
                    try Task.checkCancellation()
                }
                try Task.checkCancellation()
                if shouldSaveHistory && !spokenText.isEmpty {
                    do {
                        let shapingRecord = finalText == unshapedText ? nil : TalkifyDictationHistoryStore.Shaping(
                            promptName: shapingPrompt?.name ?? "Prompt Shaping",
                            text: finalText
                        )
                        try await historyStore.record(
                            spokenText,
                            translation: translationRecord,
                            shaping: shapingRecord,
                            from: sourceApplicationName,
                            in: historyFolder
                        )
                    } catch {
                        TalkifyLog.delivery.error("could not save dictation history: \(error.localizedDescription, privacy: .public)")
                    }
                }
                try Task.checkCancellation()
                let outcome = await insertionService.insert(
                    finalText,
                    into: target,
                    destination: deliveryDestination
                )
                if !spokenText.isEmpty && outcome != .unavailable {
                    await self?.usageTracker.recordSession(
                        wordCount: TalkifyUsageMetrics.wordCount(in: spokenText),
                        speakingDuration: speakingDuration
                    )
                }
                await MainActor.run { [weak self] in
                    guard let self, self.activeSessionID == sessionID else { return }
                    self.finishTask = nil
                    if outcome == .unavailable {
                        TalkifyLog.delivery.error("dictation text could not be delivered")
                    }
                    if outcome == .inserted {
                        self.soundFeedback.play(.paste, enabled: self.sessionSoundsEnabled, volume: self.sessionSoundVolume)
                    }
                    self.endSession(sessionID)
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self, self.activeSessionID == sessionID else { return }
                    self.finishTask = nil
                    TalkifyLog.session.error("dictation finalization failed: \(error.localizedDescription, privacy: .public)")
                    self.send(.recognitionFailed(wasCancelled: false))
                }
            }
        }
    }

    private func cancelRecognition() {
        guard let sessionID = activeSessionID else { return }
        cancellationTask?.cancel()
        cancellationTask = Task { [weak self, speechService] in
            await speechService.cancel()
            await MainActor.run { [weak self] in
                guard let self, self.activeSessionID == sessionID else { return }
                self.cancellationTask = nil
                self.endSession(sessionID)
            }
        }
    }

    private func endSession(_ sessionID: UUID) {
        guard activeSessionID == sessionID else { return }
        // Read the session's sound settings before clearSession resets them.
        let soundsEnabled = sessionSoundsEnabled
        let soundVolume = sessionSoundVolume
        // The island closes first. The ducker's restoration - a synchronous
        // CoreAudio write - and the session's end sound are dictation's own
        // services, and like the microphone's start they ride the island's
        // animation completion, not a frame of its closing spring.
        releasePresentation(closeSound: true, soundsEnabled: soundsEnabled, soundVolume: soundVolume)
        // The deferred completion owns the volume restoration on this path.
        clearSession(sessionID, restoreAudio: false)
        send(.sessionEnded)
    }

    /// Clears the session's settings and state. `restoreAudio` keeps the
    /// ducked output volume's restoration for paths that end with no closing
    /// animation to ride: `endSession` defers it to the island's completion
    /// and clears with the flag off.
    private func clearSession(_ sessionID: UUID, restoreAudio: Bool = true) {
        guard activeSessionID == sessionID else { return }
        if restoreAudio { audioDuckingSession.restore() }
        promptArrowHotkeys.stop()
        promptArrowHotkeys.onPrevious = nil
        promptArrowHotkeys.onNext = nil
        activeSessionID = nil
        activeTriggerSlot = nil
        sessionTriggerSlot = nil
        sessionLocale = nil
        target = nil
        committedText = ""
        volatileText = ""
        sessionHistoryEnabled = false
        sessionInsertionDestination = .insert
        sessionHistoryFolderURL = nil
        sessionSoundsEnabled = true
        sessionSoundVolume = 0.5
        sessionDucksOtherAudio = false
        sessionShapingEnabled = false
        sessionShapingPrompt = nil
        sessionTranslationTargetLanguageIdentifier = nil
        liveTranslationTask?.cancel()
        liveTranslationTask = nil
        sessionLiveTranslationPair = nil
        liveTranslationPendingSource = ""
        liveTranslatedText = ""
        liveTranslationRevision = 0
        liveTranslationQueueGeneration = 0
        liveTranslationFailedRevision = nil
        startTask = nil
        finishTask = nil
        cancellationTask = nil
    }

    private func showListening(latched: Bool) {
        guard let sessionID = activeSessionID else { return }
        var snapshot = TalkifyHUDSnapshot(
            sessionID: sessionID,
            phase: latched ? .latched : .listening
        )
        snapshot.caption = sessionShapingPrompt.map { "Prompt: \($0.name)" }
        snapshot.voiceVisual = settings.voiceVisual
        snapshot.waveformStyle = settings.waveformStyle
        snapshot.longDraftStyle = settings.longDraftStyle
        snapshot.hudPalette = settings.hudPalette
        snapshot.hudShowsTranscript = settings.hudShowsTranscript
        snapshot.hudScale = settings.hudScale
        snapshot.flyingGhostShowsDraft = settings.flyingGhostShowsDraft
        snapshot.liveTranslationEnabled = sessionLiveTranslationPair != nil
        snapshot.translatedText = liveTranslatedText
        snapshot.hudClearsMenuBar = settings.hudClearsMenuBar
        snapshot.revealStyle = settings.revealStyle
        guard NotchService.shared.acquireTalkifyPresentation(sessionID: sessionID, on: target?.displayID) else {
            send(.recognitionFailed(wasCancelled: false))
            return
        }
        NotchService.shared.updateTalkifyPresentation(sessionID: sessionID, snapshot: snapshot)
    }

    private func updatePresentation(phase: TalkifyHUDPhase) {
        guard let sessionID = activeSessionID else { return }
        var snapshot = NotchService.shared.talkifyPresentation
            ?? TalkifyHUDSnapshot(sessionID: sessionID, phase: phase)
        snapshot.phase = phase
        snapshot.caption = sessionShapingPrompt.map { "Prompt: \($0.name)" }
        snapshot.committedText = committedText
        snapshot.volatileText = volatileText
        snapshot.liveTranslationEnabled = sessionLiveTranslationPair != nil
        snapshot.translatedText = liveTranslatedText
        NotchService.shared.updateTalkifyPresentation(sessionID: sessionID, snapshot: snapshot)
    }

    /// Phase A of the shutdown, then the island's own close: the dictation's
    /// work stops first - capture, levels, live translation, off the main
    /// thread where they are expensive - and only then does the island ask
    /// for the collapse a hover leaving asks for, with the HUD left mounted
    /// while the shape closes around it. Removing the HUD is the island's work
    /// on that animation's completion, not a timer. The session's main-thread
    /// restoration - the ducked volume, its end sound - is asked of the same
    /// completion: the closing spring's frames belong to the island, as the
    /// opening's belong to it before the microphone starts.
    private func releasePresentation(closeSound: Bool, soundsEnabled: Bool = true,
                                     soundVolume: Double = 0.5) {
        guard let sessionID = activeSessionID else { return }
        stopDictationProcessing()
        NotchService.shared.retireTalkifyPresentation(sessionID: sessionID)
        NotchService.shared.whenTalkifyPresentationClosed(sessionID: sessionID) { [weak self] in
            self?.audioDuckingSession.restore()
            if closeSound {
                self?.soundFeedback.play(.finish, enabled: soundsEnabled, volume: soundVolume)
            }
        }
    }

    /// Stops what the dictation feeds the island's surface: microphone capture
    /// and its level taps, and the live translation. Recognition's own finish
    /// or cancel keeps its task, off the main actor, and nothing it publishes
    /// afterwards reaches the surface: the departing HUD refuses updates, and
    /// a level of a session the island no longer presents is dropped.
    private func stopDictationProcessing() {
        liveTranslationTask?.cancel()
        liveTranslationTask = nil
        liveTranslationPendingSource = ""
        // AVAudioEngine's stop is off the main actor: the collapse animation
        // gets the main thread and the render server to itself.
        Task { [speechService] in
            await speechService.stopCapture()
        }
    }

    private func cycleShapingPrompt(direction: Int) {
        guard sessionShapingEnabled, !settings.shapingPrompts.isEmpty else { return }
        let prompts = settings.shapingPrompts
        let currentID = sessionShapingPrompt?.id ?? settings.selectedShapingPromptID
        let currentIndex = prompts.firstIndex { $0.id == currentID } ?? 0
        let nextIndex = (currentIndex + direction + prompts.count) % prompts.count
        let prompt = prompts[nextIndex]
        sessionShapingPrompt = prompt
        settings.selectedShapingPromptID = prompt.id
        let phase = NotchService.shared.talkifyPresentation?.phase ?? .listening
        updatePresentation(phase: phase)
    }
}
