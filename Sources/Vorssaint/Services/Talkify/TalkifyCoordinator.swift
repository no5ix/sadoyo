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
    @Published private(set) var statusMessage: String?
    @Published private(set) var isReadAloudSpeaking = false

    private let settings = TalkifySettings.shared
    @available(macOS 26.0, *)
    private var speechService: TalkifySpeechRecognitionService?
    @available(macOS 26.0, *)
    private var dictationController: TalkifyDirectDictationController?
    @available(macOS 26.0, *)
    private var readAloudController: TalkifyReadAloudController?
    @available(macOS 26.0, *)
    private var translationCoordinator: TalkifyTranslationCoordinator?
    @available(macOS 26.0, *)
    private var hudPresenter: TalkifyHUDPresenter?
    @available(macOS 26.0, *)
    private var voiceCatalog: TalkifyVoiceCatalog?

    private init() {}

    func setEnabled(_ enabled: Bool) async {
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
        await enableOnSupportedSystem()
    }

    @available(macOS 26.0, *)
    private func enableOnSupportedSystem() async {
        guard dictationController == nil else {
            settings.setEnabled(true)
            return
        }
        guard !isPreparing else { return }

        settings.setEnabled(true)
        isPreparing = true
        statusMessage = nil
        defer { isPreparing = false }

        guard TalkifyPermissionService.requestAccessibilityAccess() else {
            statusMessage = "Allow SADOYO in System Settings > Privacy & Security > Accessibility, then enable Talkify again."
            settings.setEnabled(false)
            return
        }
        guard await TalkifyPermissionService.requestMicrophoneAccess() else {
            statusMessage = "Microphone access is required for dictation."
            settings.setEnabled(false)
            return
        }
        guard await TalkifyPermissionService.requestSpeechAccess() else {
            statusMessage = "Speech Recognition access is required for dictation."
            settings.setEnabled(false)
            return
        }

        let service = TalkifySpeechRecognitionService()
        do {
            let locale = try await service.resolveLocale(identifier: settings.languageIdentifier)
            try await service.prewarm(locale: locale)
            await service.retainOnly(locales: [locale])

            let insertionService = TalkifyTextInsertionService()
            let translation = TalkifyTranslationCoordinator(
                service: TalkifyTranslationService(client: .live)
            )
            let hud = TalkifyHUDPresenter()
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
            let voices = TalkifyVoiceCatalog()
            let controller = TalkifyDirectDictationController(
                speechService: service,
                insertionService: insertionService,
                locale: locale,
                settings: settings,
                isReadAloudSpeaking: { [weak readAloud] in readAloud?.isSpeaking ?? false },
                stopReadAloud: { [weak readAloud] in readAloud?.stop() }
            )
            controller.start()
            speechService = service
            dictationController = controller
            translationCoordinator = translation
            hudPresenter = hud
            readAloudController = readAloud
            voiceCatalog = voices
            settings.setEnabled(true)
        } catch {
            await service.shutDown()
            settings.setEnabled(false)
            statusMessage = "Talkify could not prepare speech recognition: \(error.localizedDescription)"
            TalkifyLog.speech.error("speech preparation failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func toggleReadAloud() {
        guard TalkifyRuntime.canEnable else { return }
        guard #available(macOS 26.0, *) else { return }
        if dictationController?.isDictating == true {
            statusMessage = "Finish dictation before using Read Aloud."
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
        await disable()
        await setEnabled(true)
    }

    func terminate() {
        if #available(macOS 26.0, *) {
            readAloudController?.stop()
            hudPresenter?.dismissMessage()
            dictationController?.terminate()
            dictationController = nil
            readAloudController = nil
            if let translationCoordinator {
                Task { await translationCoordinator.shutDown() }
            }
            translationCoordinator = nil
            hudPresenter = nil
            voiceCatalog = nil
            isReadAloudSpeaking = false
            if let speechService {
                Task { await speechService.shutDown() }
            }
            speechService = nil
        }
    }

    private func disable() async {
        if #available(macOS 26.0, *) {
            readAloudController?.stop()
            hudPresenter?.dismissMessage()
            if let dictationController {
                await dictationController.stop()
            }
            dictationController = nil
            readAloudController = nil
            if let translationCoordinator {
                await translationCoordinator.shutDown()
            }
            translationCoordinator = nil
            hudPresenter = nil
            voiceCatalog = nil
            isReadAloudSpeaking = false
            if let speechService {
                await speechService.shutDown()
            }
            speechService = nil
        }
        settings.setEnabled(false)
        statusMessage = nil
    }
}
