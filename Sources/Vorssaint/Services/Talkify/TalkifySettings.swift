// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Combine
import Foundation

/// SADOYO-owned persistence for Talkify preferences. Runtime enablement is
/// changed only after TalkifyCoordinator has passed every platform and
/// permission guard and prepared the recognition service.
@MainActor
final class TalkifySettings: ObservableObject {
    static let shared = TalkifySettings()

    private enum Key {
        static let enabled = "talkify.enabled"
        static let languageIdentifier = "talkify.languageIdentifier"
        static let insertionDestination = "talkify.insertionDestination"
        static let readAloudTranslates = "talkify.readAloudTranslates"
        static let readAloudVoiceID = "talkify.readAloudVoiceID"
        static let promptShapingEnabled = "talkify.promptShapingEnabled"
        static let selectedShapingPromptID = "talkify.selectedShapingPromptID"
        static let shapingPrompts = "talkify.shapingPrompts"
        static let saveDictationHistory = "talkify.saveDictationHistory"
        static let translationTargetLanguageIdentifier = "talkify.translationTargetLanguageIdentifier"
    }

    @Published private(set) var isEnabled: Bool

    @Published var languageIdentifier: String? {
        didSet {
            if let languageIdentifier {
                UserDefaults.standard.set(languageIdentifier, forKey: Key.languageIdentifier)
            } else {
                UserDefaults.standard.removeObject(forKey: Key.languageIdentifier)
            }
        }
    }

    @Published var readAloudTranslates: Bool {
        didSet { UserDefaults.standard.set(readAloudTranslates, forKey: Key.readAloudTranslates) }
    }

    @Published var translationTargetLanguageIdentifier: String? {
        didSet {
            if let translationTargetLanguageIdentifier {
                UserDefaults.standard.set(translationTargetLanguageIdentifier, forKey: Key.translationTargetLanguageIdentifier)
            } else {
                UserDefaults.standard.removeObject(forKey: Key.translationTargetLanguageIdentifier)
            }
        }
    }

    @Published var saveDictationHistory: Bool {
        didSet { UserDefaults.standard.set(saveDictationHistory, forKey: Key.saveDictationHistory) }
    }

    @Published var promptShapingEnabled: Bool {
        didSet { UserDefaults.standard.set(promptShapingEnabled, forKey: Key.promptShapingEnabled) }
    }

    @Published var selectedShapingPromptID: String {
        didSet { UserDefaults.standard.set(selectedShapingPromptID, forKey: Key.selectedShapingPromptID) }
    }

    @Published var shapingPrompts: [TalkifyShapingPrompt] {
        didSet {
            guard let data = try? JSONEncoder().encode(shapingPrompts) else { return }
            UserDefaults.standard.set(data, forKey: Key.shapingPrompts)
        }
    }

    @Published var readAloudVoiceID: String {
        didSet { UserDefaults.standard.set(readAloudVoiceID, forKey: Key.readAloudVoiceID) }
    }

    @Published var insertionDestination: TalkifyInsertionDestination {
        didSet {
            UserDefaults.standard.set(insertionDestination.rawValue, forKey: Key.insertionDestination)
        }
    }

    private init(defaults: UserDefaults = .standard) {
        isEnabled = defaults.bool(forKey: Key.enabled)
        languageIdentifier = defaults.string(forKey: Key.languageIdentifier)
        readAloudTranslates = defaults.bool(forKey: Key.readAloudTranslates)
        readAloudVoiceID = defaults.string(forKey: Key.readAloudVoiceID) ?? ""
        translationTargetLanguageIdentifier = defaults.string(forKey: Key.translationTargetLanguageIdentifier)
        saveDictationHistory = defaults.bool(forKey: Key.saveDictationHistory)
        promptShapingEnabled = defaults.bool(forKey: Key.promptShapingEnabled)
        if let data = defaults.data(forKey: Key.shapingPrompts),
           let saved = try? JSONDecoder().decode([TalkifyShapingPrompt].self, from: data),
           !saved.isEmpty {
            shapingPrompts = saved
        } else {
            shapingPrompts = TalkifyShapingPrompt.defaults
        }
        selectedShapingPromptID = defaults.string(forKey: Key.selectedShapingPromptID)
            ?? shapingPrompts.first?.id ?? ""
        insertionDestination = TalkifyInsertionDestination(
            rawValue: defaults.string(forKey: Key.insertionDestination) ?? ""
        ) ?? .insert
    }

    func setEnabled(_ enabled: Bool) {
        let accepted = enabled && TalkifyRuntime.canEnable
        isEnabled = accepted
        UserDefaults.standard.set(accepted, forKey: Key.enabled)
    }
}
