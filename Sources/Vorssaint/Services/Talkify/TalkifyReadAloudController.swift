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
    private let synthesizer = AVSpeechSynthesizer()
    private let translation: TalkifyTranslationCoordinator
    private let textInsertion: TalkifyTextInsertionService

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
        synthesizer.delegate = self
    }

    func toggle() {
        guard TalkifyRuntime.canEnable else {
            hudController.showMessage(TalkifyAvailability.unavailableMessage)
            return
        }
        if synthesizer.isSpeaking {
            stop()
        } else {
            speakSelection()
        }
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func speakSelection() {
        guard TalkifyPermissionService.hasAccessibilityAccess else {
            hudController.showMessage("Accessibility permission required")
            return
        }

        switch selectionReader.selection() {
        case let .text(selected):
            speak(selection: selected)
        case .secureField:
            hudController.showMessage("Secure field")
        case .none:
            Task { [weak self] in
                guard let self else { return }
                guard let copied = await textInsertion.copySelection(),
                      !copied.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    hudController.showMessage("No text selected")
                    return
                }
                speak(selection: copied)
            }
        }
    }

    private func speak(selection text: String) {
        let voice = chosenVoice
        guard settings.readAloudTranslates,
              let target = voice.map({ Locale.Language(identifier: $0.language) })
                ?? Self.systemVoiceLanguage,
              let source = TalkifySelectionLanguage.detect(in: text),
              TalkifySelectionLanguage.needsTranslation(from: source, to: target) else {
            speak(text, with: voice)
            return
        }

        speakTranslated(text, from: source, to: target, with: voice)
    }

    private func speakTranslated(
        _ text: String,
        from source: Locale.Language,
        to target: Locale.Language,
        with voice: AVSpeechSynthesisVoice?
    ) {
        let pair = TalkifyTranslationPair(source: source, target: target)
        Task { [weak self] in
            guard let self else { return }
            guard await translation.canTranslate(pair) else {
                hudController.showMessage("No \(Self.name(of: source)) to \(Self.name(of: target)) translation model")
                return
            }
            guard let translated = try? await translation.translate(text, with: pair) else {
                hudController.showMessage("Couldn't translate")
                return
            }
            speak(translated, with: voice)
        }
    }

    private func speak(_ text: String, with voice: AVSpeechSynthesisVoice?) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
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

extension TalkifyReadAloudController: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didStart utterance: AVSpeechUtterance
    ) {
        Task { @MainActor [weak self] in
            self?.onSpeakingStateChange?(true)
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didFinish utterance: AVSpeechUtterance
    ) {
        Task { @MainActor [weak self] in
            self?.onSpeakingStateChange?(false)
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didCancel utterance: AVSpeechUtterance
    ) {
        Task { @MainActor [weak self] in
            self?.onSpeakingStateChange?(false)
        }
    }
}
