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

    private let settings = TalkifySettings.shared
    @available(macOS 26.0, *)
    private var speechService: TalkifySpeechRecognitionService?
    @available(macOS 26.0, *)
    private var dictationController: TalkifyDirectDictationController?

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

            let controller = TalkifyDirectDictationController(
                speechService: service,
                insertionService: TalkifyTextInsertionService(),
                locale: locale,
                settings: settings
            )
            controller.start()
            speechService = service
            dictationController = controller
            settings.setEnabled(true)
        } catch {
            await service.shutDown()
            settings.setEnabled(false)
            statusMessage = "Talkify could not prepare speech recognition: \(error.localizedDescription)"
            TalkifyLog.speech.error("speech preparation failed: \(error.localizedDescription, privacy: .public)")
        }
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
            dictationController?.terminate()
            dictationController = nil
            if let speechService {
                Task { await speechService.shutDown() }
            }
            speechService = nil
        }
    }

    private func disable() async {
        if #available(macOS 26.0, *) {
            if let dictationController {
                await dictationController.stop()
            }
            dictationController = nil
            if let speechService {
                await speechService.shutDown()
            }
            speechService = nil
        }
        settings.setEnabled(false)
        statusMessage = nil
    }
}
