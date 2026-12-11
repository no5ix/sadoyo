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
