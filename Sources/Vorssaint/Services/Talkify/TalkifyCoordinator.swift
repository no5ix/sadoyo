// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Combine
import Foundation

/// Owns Talkify's optional runtime lifecycle inside SADOYO. Services are
/// prepared only after the platform and permission checks pass, and are shut
/// down when the feature is disabled or the application terminates.
@MainActor
final class TalkifyCoordinator: ObservableObject {
    static let shared = TalkifyCoordinator()

    @Published private(set) var isPreparing = false
    @Published private(set) var modelDownloadProgress: Double?
    @Published private(set) var modelDownloadLanguage: String?
    @Published private(set) var statusMessage: String?
    @Published private(set) var isReadAloudSpeaking = false
    @Published private(set) var translationTargets: [TalkifyTranslationTarget] = []
    @Published private(set) var translationState: TalkifyTranslationModelState = .none
    @Published private(set) var liveTranslationState: TalkifyTranslationModelState = .none
    @Published private(set) var isTranslating = false
    @Published private(set) var isTranscribingFile = false
    @Published private(set) var fileTranscriptionProgress: Double?
    @Published private(set) var fileTranscriptionStatus: String?
    private var transcriptOffer: TalkifyTranscriptOffer?
    private var dragWatcher: TalkifyDragWatcher?
    private var translationRequestID = 0
    private var lifecycleGeneration = 0

    private let settings = TalkifySettings.shared
    private var dictationLocale: Locale?
    private var secondaryDictationLocale: Locale?
    private var insertionService: TalkifyTextInsertionService?
    private var hudPresenter: TalkifyHUDPresenter?
    // The five macOS 26 runtime services cannot be stored properties of this
    // macOS 14-target class: Swift forbids availability-restricted stored
    // properties. One type-erased box holds them, and the typed accessors
    // below are the only way in or out. Every caller reaches them inside an
    // #available(macOS 26.0, *) scope already.
    private var runtimeServicesBox: AnyObject?

    @available(macOS 26.0, *)
    private var runtimeServices: TalkifyRuntimeServices {
        get {
            if let existing = runtimeServicesBox as? TalkifyRuntimeServices { return existing }
            let fresh = TalkifyRuntimeServices()
            runtimeServicesBox = fresh
            return fresh
        }
        set { runtimeServicesBox = newValue }
    }

    @available(macOS 26.0, *)
    private var dropTranscriptionController: TalkifyDropTranscriptionController? {
        get { runtimeServices.dropTranscriptionController }
        set { runtimeServices.dropTranscriptionController = newValue }
    }

    @available(macOS 26.0, *)
    private var speechService: TalkifySpeechRecognitionService? {
        get { runtimeServices.speechService }
        set { runtimeServices.speechService = newValue }
    }

    @available(macOS 26.0, *)
    private var dictationController: TalkifyDirectDictationController? {
        get { runtimeServices.dictationController }
        set { runtimeServices.dictationController = newValue }
    }

    @available(macOS 26.0, *)
    private var readAloudController: TalkifyReadAloudController? {
        get { runtimeServices.readAloudController }
        set { runtimeServices.readAloudController = newValue }
    }

    @available(macOS 26.0, *)
    var translationDownloadPair: TalkifyTranslationPair? { translationCoordinator?.translationDownloadPair }

    @available(macOS 26.0, *)
    var liveTranslationDownloadPair: TalkifyTranslationPair? { translationCoordinator?.liveTranslationDownloadPair }

    @available(macOS 26.0, *)
    private var translationCoordinator: TalkifyTranslationCoordinator? {
        get { runtimeServices.translationCoordinator }
        set { runtimeServices.translationCoordinator = newValue }
    }

    private init() { TalkifyStagedTranscript.sweep() }

    func setEnabled(_ enabled: Bool) async {
        if enabled && isPreparing { return }
        lifecycleGeneration += 1
        let generation = lifecycleGeneration
        guard enabled else {
            await disable()
            return
        }

        guard TalkifyRuntime.canEnable else {
            settings.setEnabled(false)
            statusMessage = TalkifyAvailability.unavailableMessage
            return
        }
        guard #available(macOS 26.0, *) else {
            settings.setEnabled(false)
            statusMessage = TalkifyAvailability.requirementMessage
            return
        }
        await enableOnSupportedSystem(generation: generation)
    }

    @available(macOS 26.0, *)
    private func enableOnSupportedSystem(generation: Int) async {
        guard dictationController == nil else {
            settings.setEnabled(true)
            return
        }
        guard !isPreparing else { return }

        settings.setEnabled(true)
        isPreparing = true
        statusMessage = nil
        defer { if generation == lifecycleGeneration { isPreparing = false } }

        guard TalkifyPermissionService.requestAccessibilityAccess() else {
            statusMessage = "Allow SADOYO in System Settings > Privacy & Security > Accessibility, then enable Talkify again."
            settings.setEnabled(false)
            return
        }
        guard await TalkifyPermissionService.requestMicrophoneAccess() else {
            guard generation == lifecycleGeneration else { return }
            statusMessage = "Microphone access is required for dictation."
            settings.setEnabled(false)
            return
        }
        guard generation == lifecycleGeneration else { return }
        guard await TalkifyPermissionService.requestSpeechAccess() else {
            guard generation == lifecycleGeneration else { return }
            statusMessage = "Speech Recognition access is required for dictation."
            settings.setEnabled(false)
            return
        }
        guard generation == lifecycleGeneration else { return }

        // Move first-use Metal shader compilation off the first dictation's
        // frames. The island's opening, and the glow that rides it, then start
        // with the shaders compiled; the overlay's own warm-up stays as the
        // path for a re-enabled feature.
        TalkifyMetalShaderWarmUp.start()

        let service = TalkifySpeechRecognitionService()
        await service.setDownloadHandler { [weak self] download in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.modelDownloadProgress = download.fraction
                self.modelDownloadLanguage = download.fraction == nil
                    ? nil
                    : (Locale.current.localizedString(forIdentifier: download.locale.identifier)
                        ?? download.locale.identifier)
            }
        }
        // Keep startup independent of Speech framework model discovery.
        // The selected identifiers are validated/resolved by the recognition
        // service when the first dictation actually begins.
        let locale = Locale(identifier: settings.languageIdentifier ?? Locale.current.identifier)
        let secondaryLocale: Locale?
        if let secondaryIdentifier = settings.secondaryLanguageIdentifier {
            secondaryLocale = Locale(identifier: secondaryIdentifier)
        } else {
            secondaryLocale = nil
        }
        guard generation == lifecycleGeneration else {
            await service.shutDown()
            return
        }
        // Keep the selected locales bound without reserving speech assets.
        // Building a SpeechTranscriber/Analyzer can load substantial system
        // resources, so the recognition service creates them on first use.
        await service.retainOnly(locales: [locale] + (secondaryLocale.map { [$0] } ?? []))
        guard generation == lifecycleGeneration else {
            await service.shutDown()
            return
        }

        let insertionService = TalkifyTextInsertionService()
        let translation = TalkifyTranslationCoordinator(
            service: TalkifyTranslationService(client: .live)
        )
        translation.onTargetsChange = { [weak self] targets, _ in
            self?.translationTargets = targets
        }
        translation.onStateChange = { [weak self] state in
            self?.translationState = state
            self?.dictationController?.updateShortcuts(translationReady: state == .ready)
        }
        let hud = TalkifyHUDPresenter()
        let dropTranscription = TalkifyDropTranscriptionController()
        dropTranscriptionController = dropTranscription
        let transcriptOffer = TalkifyTranscriptOffer.shared
        self.transcriptOffer = transcriptOffer
        dropTranscription.onComplete = { [weak transcriptOffer, weak hud] staged, text, wordCount, duration in
            hud?.dismissMessage()
            transcriptOffer?.present(staged, text: text, wordCount: wordCount, duration: duration)
        }
        let dragWatcher = TalkifyDragWatcher()
        dragWatcher.onDrop = { [weak self] url, useSecondaryLanguage in
            self?.transcribeFile(url, useSecondaryLanguage: useSecondaryLanguage)
        }
        self.dragWatcher = dragWatcher
        if settings.dropTranscriptionEnabled { dragWatcher.start() }
        let readAloud = TalkifyReadAloudController(
            settings: settings,
            hudController: hud,
            translation: translation,
            textInsertion: insertionService
        )
        readAloud.onSpeakingStateChange = { [weak self, weak hud] speaking in
            self?.isReadAloudSpeaking = speaking
            if speaking {
                hud?.showPersistentMessage("Reading aloud")
            } else {
                hud?.dismissMessage()
            }
        }
        let controller = TalkifyDirectDictationController(
            speechService: service,
            insertionService: insertionService,
            promptShapingService: TalkifyPromptShapingService(client: .aiEngine()),
            locale: locale,
            secondaryLocale: secondaryLocale,
            translationCoordinator: translation,
            settings: settings,
            isReadAloudSpeaking: { [weak readAloud] in readAloud?.isSpeaking ?? false },
            stopReadAloud: { [weak readAloud] in readAloud?.stop() },
            canBeginSession: { [weak self] in self?.isTranslating != true },
            triggerReadAloud: { [weak self] in self?.toggleReadAloud() },
            triggerTranslate: { [weak self] in
                Task { @MainActor [weak self] in await self?.translateSelection() }
            }
        )
        guard generation == lifecycleGeneration else {
            dropTranscription.cancel()
            await translation.shutDown()
            await service.shutDown()
            return
        }
        controller.start(translationReady: translation.isReady)
        speechService = service
        dictationController = controller
        self.insertionService = insertionService
        dictationLocale = locale
        self.secondaryDictationLocale = secondaryLocale
        translationCoordinator = translation
        let translationPair = settings.translationTargetLanguageIdentifier.map {
            TalkifyTranslationPair(source: locale.language, target: Locale.Language(identifier: $0))
        }
        let livePair = settings.liveTranscriptTranslationTargetLanguageIdentifier.map {
            TalkifyTranslationPair(source: locale.language, target: Locale.Language(identifier: $0))
        }
        let translationRequest = translation.invalidate()
        Task {
            await translation.apply(translationPair, from: locale, request: translationRequest)
            await translation.updateLivePair(livePair)
            self.liveTranslationState = translation.liveTranslationState
        }
        hudPresenter = hud
        readAloudController = readAloud
        settings.setEnabled(true)
    }

    func updateDropTranscriptionEnabled(_ enabled: Bool) {
        guard #available(macOS 26.0, *), settings.isEnabled else { return }
        if enabled { dragWatcher?.start() } else { dragWatcher?.stop() }
    }

    func updateShortcuts() {
        guard #available(macOS 26.0, *), let dictationController else { return }
        dictationController.updateShortcuts(translationReady: translationCoordinator?.isReady == true)
    }

    func transcribeFile(_ url: URL, useSecondaryLanguage: Bool = false) {
        guard TalkifyRuntime.canEnable, settings.isEnabled, settings.dropTranscriptionEnabled else {
            fileTranscriptionStatus = TalkifyAvailability.unavailableMessage
            return
        }
        guard #available(macOS 26.0, *), let dropTranscriptionController else {
            fileTranscriptionStatus = TalkifyAvailability.unavailableMessage
            return
        }
        guard !isTranscribingFile else {
            fileTranscriptionStatus = "A file is already being transcribed."
            return
        }
        let transcriptionLanguageIdentifier: String?
        if useSecondaryLanguage, let secondary = settings.secondaryLanguageIdentifier {
            transcriptionLanguageIdentifier = secondary
        } else {
            transcriptionLanguageIdentifier = settings.fileTranscriptionLanguageIdentifier ?? settings.languageIdentifier
        }
        hudPresenter?.showPersistentMessage("Transcribing \(url.lastPathComponent)")
        isTranscribingFile = true
        fileTranscriptionProgress = 0
        fileTranscriptionStatus = nil
        dropTranscriptionController.transcribe(
            url,
            localeIdentifier: transcriptionLanguageIdentifier ?? ""
        )
        Task { @MainActor [weak self, weak dropTranscriptionController] in
            while let self, let dropTranscriptionController, dropTranscriptionController.isRunning {
                self.fileTranscriptionProgress = dropTranscriptionController.progress
                self.fileTranscriptionStatus = dropTranscriptionController.statusMessage
                try? await Task.sleep(for: .milliseconds(120))
            }
            guard let self else { return }
            self.isTranscribingFile = false
            self.fileTranscriptionProgress = nil
            if let dropTranscriptionController {
                self.fileTranscriptionStatus = dropTranscriptionController.statusMessage
                if let status = dropTranscriptionController.statusMessage {
                    self.hudPresenter?.showMessage(status)
                }
            }
        }
    }

    func cancelFileTranscription() {
        guard #available(macOS 26.0, *) else { return }
        dropTranscriptionController?.cancel()
    }

    func updateTranslationTarget(_ identifier: String?) async {
        translationRequestID += 1
        isTranslating = false
        settings.translationTargetLanguageIdentifier = identifier
        guard #available(macOS 26.0, *),
              let translationCoordinator,
              let dictationLocale else { return }
        let pair = identifier.map {
            TalkifyTranslationPair(source: dictationLocale.language, target: Locale.Language(identifier: $0))
        }
        let request = translationCoordinator.invalidate()
        await translationCoordinator.apply(pair, from: dictationLocale, request: request)
        updateShortcuts()
    }

    func updateLiveTranscriptTranslationTarget(_ identifier: String?) async {
        settings.liveTranscriptTranslationTargetLanguageIdentifier = identifier
        guard #available(macOS 26.0, *), let translationCoordinator, let dictationLocale else {
            liveTranslationState = identifier == nil ? .none : .needsDownload
            return
        }
        let pair = identifier.map {
            TalkifyTranslationPair(source: dictationLocale.language, target: Locale.Language(identifier: $0))
        }
        await translationCoordinator.updateLivePair(pair)
        liveTranslationState = translationCoordinator.liveTranslationState
    }

    func installLiveTranscriptTranslationModel() async {
        guard #available(macOS 26.0, *), let translationCoordinator else { return }
        await translationCoordinator.installLivePair()
        liveTranslationState = translationCoordinator.liveTranslationState
    }

    func installTranslationModel() async {
        translationRequestID += 1
        let requestID = translationRequestID
        guard #available(macOS 26.0, *),
              let translationCoordinator,
              let dictationLocale,
              let targetIdentifier = settings.translationTargetLanguageIdentifier else { return }
        let pair = TalkifyTranslationPair(
            source: dictationLocale.language,
            target: Locale.Language(identifier: targetIdentifier)
        )
        let outcome = await translationCoordinator.install(pair)
        guard requestID == translationRequestID else { return }
        switch outcome {
        case .installed:
            statusMessage = nil
        case .unavailable:
            statusMessage = "The translation model could not be downloaded."
        case .superseded:
            break
        }
    }

    func translateSelection() async {
        guard #available(macOS 26.0, *),
              TalkifyRuntime.canEnable,
              settings.isEnabled,
              !isTranslating,
              let translationCoordinator,
              let insertionService,
              let dictationLocale,
              let targetIdentifier = settings.translationTargetLanguageIdentifier,
              dictationController?.isDictating != true,
              !isReadAloudSpeaking,
              !isTranscribingFile else { return }
        translationRequestID += 1
        let requestID = translationRequestID
        guard let target = insertionService.captureFocusedTarget(), !target.isSecure else {
            statusMessage = "Select text in a non-secure text field first."
            return
        }

        isTranslating = true
        defer { if requestID == translationRequestID { isTranslating = false } }

        guard let selectedText = await insertionService.copySelection(),
              requestID == translationRequestID,
              !selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            statusMessage = "No text is selected."
            return
        }

        let sourceLanguage = TalkifySelectionLanguage.detect(in: selectedText) ?? dictationLocale.language
        let targetLanguage = Locale.Language(identifier: targetIdentifier)
        guard TalkifySelectionLanguage.needsTranslation(from: sourceLanguage, to: targetLanguage) else {
            statusMessage = "The selected text is already in the target language."
            return
        }

        let pair = TalkifyTranslationPair(source: sourceLanguage, target: targetLanguage)
        guard await translationCoordinator.canTranslate(pair),
              requestID == translationRequestID else {
            if requestID == translationRequestID {
                statusMessage = "Download the translation model before translating."
            }
            return
        }

        do {
            let translated = try await translationCoordinator.translate(selectedText, with: pair)
            guard requestID == translationRequestID, settings.isEnabled else { return }
            let outcome = await insertionService.insert(translated, into: target, destination: .insert)
            statusMessage = outcome == .unavailable
                ? "Couldn't insert the translation; it remains on the clipboard."
                : nil
        } catch {
            guard requestID == translationRequestID else { return }
            statusMessage = "Translation failed: \(error.localizedDescription)"
        }
    }

    func toggleReadAloud() {
        guard TalkifyRuntime.canEnable else { return }
        guard #available(macOS 26.0, *) else { return }
        if isTranslating || isTranscribingFile || dictationController?.isDictating == true {
            statusMessage = "Finish the current operation before using Read Aloud."
            return
        }
        readAloudController?.toggle()
    }

    func syncAtLaunch() async {
        guard settings.isEnabled else { return }
        await setEnabled(true)
    }

    func reloadLanguage() async {
        guard settings.isEnabled else { return }
        // disable() advances the lifecycle generation. If another user action
        // (especially an explicit disable) supersedes this reload while its
        // asynchronous teardown is running, do not let the old reload turn the
        // feature back on afterwards.
        let expectedGeneration = lifecycleGeneration + 1
        await disable()
        guard lifecycleGeneration == expectedGeneration else { return }
        await setEnabled(true)
    }

    func terminate() {
        lifecycleGeneration += 1
        translationRequestID += 1
        isTranslating = false
        if #available(macOS 26.0, *) {
            let controller = dictationController
            let speech = speechService
            let translation = translationCoordinator
            readAloudController?.stop()
            hudPresenter?.dismissMessage()
            controller?.terminate()
            dropTranscriptionController?.cancel()
            transcriptOffer?.commit()
            transcriptOffer = nil
            dictationController = nil
            readAloudController = nil
            dragWatcher?.stop()
            dragWatcher = nil
            dropTranscriptionController = nil
            isTranscribingFile = false
            fileTranscriptionProgress = nil
            translationCoordinator = nil
            translationTargets = []
            translationState = .none
            liveTranslationState = .none
            modelDownloadProgress = nil
            modelDownloadLanguage = nil
            insertionService = nil
            dictationLocale = nil
            secondaryDictationLocale = nil
            hudPresenter = nil
            isReadAloudSpeaking = false
            speechService = nil
            Task {
                await controller?.stop()
                await translation?.shutDown()
                await speech?.shutDown()
            }
        }
    }

    private func disable() async {
        lifecycleGeneration += 1
        let generation = lifecycleGeneration
        translationRequestID += 1
        isTranslating = false
        isPreparing = true
        defer { if generation == lifecycleGeneration { isPreparing = false } }
        if #available(macOS 26.0, *) {
            readAloudController?.stop()
            hudPresenter?.dismissMessage()
            dragWatcher?.stop()
            dragWatcher = nil
            if let dictationController {
                await dictationController.stop()
            }
            guard generation == lifecycleGeneration else { return }
            dictationController = nil
            readAloudController = nil
            dropTranscriptionController?.cancel()
            transcriptOffer?.commit()
            transcriptOffer = nil
            dropTranscriptionController = nil
            isTranscribingFile = false
            fileTranscriptionProgress = nil
            if let translationCoordinator {
                await translationCoordinator.shutDown()
            }
            guard generation == lifecycleGeneration else { return }
            translationCoordinator = nil
            translationTargets = []
            translationState = .none
            liveTranslationState = .none
            modelDownloadProgress = nil
            modelDownloadLanguage = nil
            insertionService = nil
            dictationLocale = nil
            secondaryDictationLocale = nil
            hudPresenter = nil
            isReadAloudSpeaking = false
            if let speechService {
                await speechService.shutDown()
            }
            guard generation == lifecycleGeneration else { return }
            speechService = nil
        }
        settings.setEnabled(false)
        statusMessage = nil
    }
}

/// Owns the availability-restricted Talkify runtime services together. A
/// macOS 14 deployment forbids storing them directly on the coordinator; this
/// box is created on first use inside a macOS 26 availability scope.
@available(macOS 26.0, *)
private final class TalkifyRuntimeServices {
    var dropTranscriptionController: TalkifyDropTranscriptionController?
    var speechService: TalkifySpeechRecognitionService?
    var dictationController: TalkifyDirectDictationController?
    var readAloudController: TalkifyReadAloudController?
    var translationCoordinator: TalkifyTranslationCoordinator?
}
