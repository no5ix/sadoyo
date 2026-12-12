// Adapted from Talkify by Tornike Gomareli.
// Copyright (c) 2026 Tornike Gomareli. Licensed under the MIT License.
// See ThirdPartyNotices/Talkify-MIT-LICENSE.

import AppKit
import AVFAudio

@MainActor
@available(macOS 26.0, *)
final class TalkifyReadAloudController: NSObject {
    var onSpeakingStateChange: ((Bool) -> Void)?
    var isSpeaking: Bool { synthesizer.isSpeaking }

    private let settings: TalkifySettings
    private let hudController: TalkifyHUDPresenter
    private let selectionReader = TalkifyFocusedSelectionReader()
    private lazy var synthesizer: AVSpeechSynthesizer = {
        let synthesizer = AVSpeechSynthesizer()
        synthesizer.delegate = self
        return synthesizer
    }()
    private let translation: TalkifyTranslationCoordinator
    private let textInsertion: TalkifyTextInsertionService
    /// Invalidates selection/translation work when playback is stopped or replaced.
    private var operationGeneration = 0
    private var activeUtteranceID: ObjectIdentifier?

    init(
        settings: TalkifySettings,
        hudController: TalkifyHUDPresenter,
        translation: TalkifyTranslationCoordinator,
        textInsertion: TalkifyTextInsertionService
    ) {
        self.settings = settings
        self.hudController = hudController
        self.translation = translation
        self.textInsertion = textInsertion
        super.init()
    }

    func toggle() {
        guard TalkifyRuntime.canEnable else {
            hudController.showMessage(TalkifyAvailability.unavailableMessage)
            return
        }
        if synthesizer.isSpeaking {
            stop()
        } else {
            operationGeneration += 1
            speakSelection(operationID: operationGeneration)
        }
    }

    func stop() {
        operationGeneration += 1
        activeUtteranceID = nil
        synthesizer.stopSpeaking(at: .immediate)
        onSpeakingStateChange?(false)
    }

    private func speakSelection(operationID: Int) {
        guard TalkifyPermissionService.hasAccessibilityAccess else {
            hudController.showMessage("Accessibility permission required")
            return
        }

        switch selectionReader.selection() {
        case let .text(selected):
            speak(selection: selected, operationID: operationID)
        case .secureField:
            hudController.showMessage("Secure field")
        case .none:
            Task { [weak self] in
                guard let self, self.operationGeneration == operationID else { return }
                guard let copied = await textInsertion.copySelection() else {
                    guard self.operationGeneration == operationID else { return }
                    hudController.showMessage("No text selected")
                    return
                }
                guard self.operationGeneration == operationID else { return }
                guard !copied.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    hudController.showMessage("No text selected")
                    return
                }
                speak(selection: copied, operationID: operationID)
            }
        }
    }

    private func speak(selection text: String, operationID: Int) {
        let voice = chosenVoice
        guard settings.readAloudTranslates,
              let target = voice.map({ Locale.Language(identifier: $0.language) })
                ?? Self.systemVoiceLanguage,
              let source = TalkifySelectionLanguage.detect(in: text),
              TalkifySelectionLanguage.needsTranslation(from: source, to: target) else {
            speak(text, with: voice, operationID: operationID)
            return
        }

        speakTranslated(text, from: source, to: target, with: voice, operationID: operationID)
    }

    private func speakTranslated(
        _ text: String,
        from source: Locale.Language,
        to target: Locale.Language,
        with voice: AVSpeechSynthesisVoice?,
        operationID: Int
    ) {
        let pair = TalkifyTranslationPair(source: source, target: target)
        Task { [weak self] in
            guard let self, self.operationGeneration == operationID, !Task.isCancelled else { return }
            guard await translation.canTranslate(pair) else {
                guard self.operationGeneration == operationID, !Task.isCancelled else { return }
                hudController.showMessage("No \(Self.name(of: source)) to \(Self.name(of: target)) translation model")
                return
            }
            guard self.operationGeneration == operationID, !Task.isCancelled else { return }
            guard let translated = try? await translation.translate(text, with: pair) else {
                guard self.operationGeneration == operationID, !Task.isCancelled else { return }
                hudController.showMessage("Couldn't translate")
                return
            }
            guard self.operationGeneration == operationID, !Task.isCancelled else { return }
            speak(translated, with: voice, operationID: operationID)
        }
    }

    private func speak(_ text: String, with voice: AVSpeechSynthesisVoice?, operationID: Int) {
        guard operationGeneration == operationID else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        activeUtteranceID = ObjectIdentifier(utterance)
        synthesizer.speak(utterance)
    }

    private var chosenVoice: AVSpeechSynthesisVoice? {
        guard !settings.readAloudVoiceID.isEmpty else { return nil }
        return AVSpeechSynthesisVoice(identifier: settings.readAloudVoiceID)
    }

    private static var systemVoiceLanguage: Locale.Language? {
        Locale.Language(identifier: AVSpeechSynthesisVoice.currentLanguageCode())
    }

    private static func name(of language: Locale.Language) -> String {
        guard let code = language.languageCode?.identifier else { return "that" }
        return TalkifySpeechLanguageCatalog.shortName(for: Locale(identifier: code))
    }
}

@available(macOS 26.0, *)
extension TalkifyReadAloudController: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didStart utterance: AVSpeechUtterance
    ) {
        let utteranceID = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard self?.activeUtteranceID == utteranceID else { return }
            self?.onSpeakingStateChange?(true)
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didFinish utterance: AVSpeechUtterance
    ) {
        let utteranceID = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard let self, self.activeUtteranceID == utteranceID else { return }
            self.activeUtteranceID = nil
            self.onSpeakingStateChange?(false)
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didCancel utterance: AVSpeechUtterance
    ) {
        let utteranceID = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard let self, self.activeUtteranceID == utteranceID else { return }
            self.activeUtteranceID = nil
            self.onSpeakingStateChange?(false)
        }
    }
}
