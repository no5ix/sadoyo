// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Combine
import Foundation

/// SADOYO-owned persistence for Talkify preferences. Runtime enablement is
/// changed only after TalkifyCoordinator passes platform and permission guards.
@MainActor
final class TalkifySettings: ObservableObject {
    static let shared = TalkifySettings()

    private enum Key {
        static let enabled = "talkify.enabled"
        static let languageIdentifier = "talkify.languageIdentifier"
        static let secondaryLanguageIdentifier = "talkify.secondaryLanguageIdentifier"
        static let insertionDestination = "talkify.insertionDestination"
        static let readAloudTranslates = "talkify.readAloudTranslates"
        static let readAloudVoiceID = "talkify.readAloudVoiceID"
        static let promptShapingEnabled = "talkify.promptShapingEnabled"
        static let selectedShapingPromptID = "talkify.selectedShapingPromptID"
        static let shapingPrompts = "talkify.shapingPrompts"
        static let saveDictationHistory = "talkify.saveDictationHistory"
        static let translationTargetLanguageIdentifier = "talkify.translationTargetLanguageIdentifier"
        static let liveTranscriptTranslationTargetLanguageIdentifier = "talkify.liveTranscriptTranslationTargetLanguageIdentifier"
        static let historyFolderPath = "talkify.historyFolderPath"
        static let dropTranscriptionEnabled = "talkify.dropTranscriptionEnabled"
        static let transcriptDestination = "talkify.transcriptDestination"
        static let transcriptFolderPath = "talkify.transcriptFolderPath"
        static let fileTranscriptionLanguageIdentifier = "talkify.fileTranscriptionLanguageIdentifier"
        static let soundsEnabled = "talkify.soundsEnabled"
        static let soundVolume = "talkify.soundVolume"
        static let soundSet = "talkify.soundSet"
        static let duckOtherAudio = "talkify.duckOtherAudioWhileDictating"
        static let hudShowsTranscript = "talkify.hudShowsTranscript"
        static let hudScale = "talkify.hudScale"
        static let hudClearsMenuBar = "talkify.hudClearsMenuBar"
        static let revealStyle = "talkify.revealStyle"
        static let hudPalette = "talkify.hudPalette"
        static let voiceVisual = "talkify.voiceVisual"
        static let waveformStyle = "talkify.waveformStyle"
        static let longDraftStyle = "talkify.longDraftStyle"
        static let flyingGhostShowsDraft = "talkify.flyingGhostShowsDraft"
        static let triggerKey = "talkify.triggerKey"
        static let mouseTrigger = "talkify.mouseTrigger"
        static let secondaryTriggerKey = "talkify.secondaryTriggerKey"
        static let translateTriggerKey = "talkify.translateTriggerKey"
        static let readAloudShortcutKey = "talkify.readAloudShortcutKey"
        static let translateShortcutKey = "talkify.translateShortcutKey"
    }

    private let defaults: UserDefaults

    @Published private(set) var isEnabled: Bool

    @Published var languageIdentifier: String? {
        didSet {
            if let languageIdentifier {
                defaults.set(languageIdentifier, forKey: Key.languageIdentifier)
                if languageIdentifier == secondaryLanguageIdentifier {
                    secondaryLanguageIdentifier = nil
                }
            } else {
                defaults.removeObject(forKey: Key.languageIdentifier)
            }
        }
    }

    @Published var secondaryLanguageIdentifier: String? {
        didSet {
            if let secondaryLanguageIdentifier,
               secondaryLanguageIdentifier == languageIdentifier {
                self.secondaryLanguageIdentifier = nil
                return
            }
            if let secondaryLanguageIdentifier {
                defaults.set(secondaryLanguageIdentifier, forKey: Key.secondaryLanguageIdentifier)
            } else {
                defaults.removeObject(forKey: Key.secondaryLanguageIdentifier)
            }
        }
    }

    @Published var readAloudTranslates: Bool {
        didSet { defaults.set(readAloudTranslates, forKey: Key.readAloudTranslates) }
    }

    @Published var readAloudVoiceID: String {
        didSet { defaults.set(readAloudVoiceID, forKey: Key.readAloudVoiceID) }
    }

    @Published var insertionDestination: TalkifyInsertionDestination {
        didSet { defaults.set(insertionDestination.rawValue, forKey: Key.insertionDestination) }
    }

    @Published var translationTargetLanguageIdentifier: String? {
        didSet {
            if let translationTargetLanguageIdentifier {
                defaults.set(translationTargetLanguageIdentifier, forKey: Key.translationTargetLanguageIdentifier)
            } else {
                defaults.removeObject(forKey: Key.translationTargetLanguageIdentifier)
            }
        }
    }

    @Published var liveTranscriptTranslationTargetLanguageIdentifier: String? {
        didSet {
            if let liveTranscriptTranslationTargetLanguageIdentifier {
                defaults.set(liveTranscriptTranslationTargetLanguageIdentifier, forKey: Key.liveTranscriptTranslationTargetLanguageIdentifier)
            } else {
                defaults.removeObject(forKey: Key.liveTranscriptTranslationTargetLanguageIdentifier)
            }
        }
    }

    @Published var saveDictationHistory: Bool {
        didSet { defaults.set(saveDictationHistory, forKey: Key.saveDictationHistory) }
    }

    @Published var historyFolderPath: String? {
        didSet {
            if let historyFolderPath {
                defaults.set(historyFolderPath, forKey: Key.historyFolderPath)
            } else {
                defaults.removeObject(forKey: Key.historyFolderPath)
            }
        }
    }

    var resolvedHistoryFolderURL: URL {
        historyFolderPath.map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? TalkifyDictationHistoryStore.defaultFolderURL
    }

    @Published var promptShapingEnabled: Bool {
        didSet { defaults.set(promptShapingEnabled, forKey: Key.promptShapingEnabled) }
    }

    @Published var selectedShapingPromptID: String {
        didSet { defaults.set(selectedShapingPromptID, forKey: Key.selectedShapingPromptID) }
    }

    @Published var shapingPrompts: [TalkifyShapingPrompt] {
        didSet {
            guard let data = try? JSONEncoder().encode(shapingPrompts) else { return }
            defaults.set(data, forKey: Key.shapingPrompts)
        }
    }

    @Published var dropTranscriptionEnabled: Bool {
        didSet { defaults.set(dropTranscriptionEnabled, forKey: Key.dropTranscriptionEnabled) }
    }

    @Published var transcriptDestination: TalkifyTranscriptDestination.Preference {
        didSet { defaults.set(transcriptDestination.rawValue, forKey: Key.transcriptDestination) }
    }

    @Published var transcriptFolderPath: String? {
        didSet {
            if let transcriptFolderPath {
                defaults.set(transcriptFolderPath, forKey: Key.transcriptFolderPath)
            } else {
                defaults.removeObject(forKey: Key.transcriptFolderPath)
            }
        }
    }

    @Published var fileTranscriptionLanguageIdentifier: String? {
        didSet {
            if let fileTranscriptionLanguageIdentifier {
                defaults.set(fileTranscriptionLanguageIdentifier, forKey: Key.fileTranscriptionLanguageIdentifier)
            } else {
                defaults.removeObject(forKey: Key.fileTranscriptionLanguageIdentifier)
            }
        }
    }

    var transcriptFolderURL: URL? {
        transcriptFolderPath.map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    @Published var soundsEnabled: Bool {
        didSet { defaults.set(soundsEnabled, forKey: Key.soundsEnabled) }
    }

    @Published var soundSet: TalkifySoundSet {
        didSet { defaults.set(soundSet.rawValue, forKey: Key.soundSet) }
    }

    @Published var duckOtherAudioWhileDictating: Bool {
        didSet { defaults.set(duckOtherAudioWhileDictating, forKey: Key.duckOtherAudio) }
    }

    @Published var soundVolume: Double {
        didSet {
            let normalized = min(max(soundVolume, 0), 1)
            if normalized != soundVolume { soundVolume = normalized }
            defaults.set(normalized, forKey: Key.soundVolume)
        }
    }

    @Published var hudShowsTranscript: Bool {
        didSet { defaults.set(hudShowsTranscript, forKey: Key.hudShowsTranscript) }
    }

    @Published var hudScale: Double {
        didSet {
            let normalized = min(max(hudScale, 0.2), 1.0)
            if normalized != hudScale { hudScale = normalized }
            defaults.set(normalized, forKey: Key.hudScale)
        }
    }

    @Published var hudClearsMenuBar: Bool {
        didSet { defaults.set(hudClearsMenuBar, forKey: Key.hudClearsMenuBar) }
    }

    @Published var revealStyle: TalkifyRevealStyle {
        didSet { defaults.set(revealStyle.rawValue, forKey: Key.revealStyle) }
    }

    @Published var hudPalette: TalkifyHUDPalette {
        didSet { defaults.set(hudPalette.rawValue, forKey: Key.hudPalette) }
    }

    @Published var voiceVisual: TalkifyVoiceVisualStyle {
        didSet { defaults.set(voiceVisual.rawValue, forKey: Key.voiceVisual) }
    }

    @Published var waveformStyle: TalkifyWaveformStyle {
        didSet { defaults.set(waveformStyle.rawValue, forKey: Key.waveformStyle) }
    }

    @Published var longDraftStyle: TalkifyLongDraftStyle {
        didSet { defaults.set(longDraftStyle.rawValue, forKey: Key.longDraftStyle) }
    }

    @Published var flyingGhostShowsDraft: Bool {
        didSet { defaults.set(flyingGhostShowsDraft, forKey: Key.flyingGhostShowsDraft) }
    }

    @Published var triggerKey: TalkifyTriggerKey {
        didSet { defaults.set(triggerKey.rawValue, forKey: Key.triggerKey) }
    }

    @Published var mouseTrigger: TalkifyMouseTrigger {
        didSet { defaults.set(mouseTrigger.rawValue, forKey: Key.mouseTrigger) }
    }

    @Published var secondaryTriggerKey: TalkifyTriggerKey {
        didSet { defaults.set(secondaryTriggerKey.rawValue, forKey: Key.secondaryTriggerKey) }
    }

    @Published var translateTriggerKey: TalkifyTriggerKey {
        didSet { defaults.set(translateTriggerKey.rawValue, forKey: Key.translateTriggerKey) }
    }

    var effectiveSecondaryTriggerKey: TalkifyTriggerKey? {
        guard secondaryLanguageIdentifier != nil, secondaryTriggerKey != triggerKey else { return nil }
        return secondaryTriggerKey
    }

    var effectiveTranslateTriggerKey: TalkifyTriggerKey? {
        guard translationTargetLanguageIdentifier != nil,
              translateTriggerKey != triggerKey,
              secondaryLanguageIdentifier == nil || translateTriggerKey != secondaryTriggerKey else { return nil }
        return translateTriggerKey
    }

    @Published var readAloudShortcutKey: TalkifyActionShortcut {
        didSet {
            if readAloudShortcutKey == translateShortcutKey {
                translateShortcutKey = TalkifyActionShortcut.allCases.first { $0 != readAloudShortcutKey } ?? .translateT
            }
            defaults.set(readAloudShortcutKey.rawValue, forKey: Key.readAloudShortcutKey)
        }
    }

    @Published var translateShortcutKey: TalkifyActionShortcut {
        didSet {
            if translateShortcutKey == readAloudShortcutKey {
                readAloudShortcutKey = TalkifyActionShortcut.allCases.first { $0 != translateShortcutKey } ?? .readAloudR
            }
            defaults.set(translateShortcutKey.rawValue, forKey: Key.translateShortcutKey)
        }
    }

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isEnabled = defaults.bool(forKey: Key.enabled)
        let languageIdentifier = defaults.string(forKey: Key.languageIdentifier)
        let savedSecondaryLanguage = defaults.string(forKey: Key.secondaryLanguageIdentifier)
        self.languageIdentifier = languageIdentifier
        secondaryLanguageIdentifier = savedSecondaryLanguage == languageIdentifier ? nil : savedSecondaryLanguage
        readAloudTranslates = defaults.bool(forKey: Key.readAloudTranslates)
        readAloudVoiceID = defaults.string(forKey: Key.readAloudVoiceID) ?? ""
        insertionDestination = TalkifyInsertionDestination(
            rawValue: defaults.string(forKey: Key.insertionDestination) ?? ""
        ) ?? .insert
        translationTargetLanguageIdentifier = defaults.string(forKey: Key.translationTargetLanguageIdentifier)
        liveTranscriptTranslationTargetLanguageIdentifier = defaults.string(forKey: Key.liveTranscriptTranslationTargetLanguageIdentifier)
        saveDictationHistory = defaults.bool(forKey: Key.saveDictationHistory)
        historyFolderPath = defaults.string(forKey: Key.historyFolderPath)
        promptShapingEnabled = defaults.bool(forKey: Key.promptShapingEnabled)
        let prompts: [TalkifyShapingPrompt]
        if let data = defaults.data(forKey: Key.shapingPrompts),
           let saved = try? JSONDecoder().decode([TalkifyShapingPrompt].self, from: data),
           !saved.isEmpty {
            prompts = saved
        } else {
            prompts = TalkifyShapingPrompt.defaults
        }
        shapingPrompts = prompts
        let savedPromptID = defaults.string(forKey: Key.selectedShapingPromptID)
        selectedShapingPromptID = prompts.first(where: { $0.id == savedPromptID })?.id
            ?? prompts.first?.id ?? ""
        dropTranscriptionEnabled = defaults.bool(forKey: Key.dropTranscriptionEnabled)
        transcriptDestination = TalkifyTranscriptDestination.Preference(
            rawValue: defaults.string(forKey: Key.transcriptDestination) ?? ""
        ) ?? .besideSource
        transcriptFolderPath = defaults.string(forKey: Key.transcriptFolderPath)
        fileTranscriptionLanguageIdentifier = defaults.string(forKey: Key.fileTranscriptionLanguageIdentifier)
        soundsEnabled = defaults.object(forKey: Key.soundsEnabled) as? Bool ?? true
        soundVolume = defaults.object(forKey: Key.soundVolume) as? Double ?? 0.5
        soundSet = TalkifySoundSet(rawValue: defaults.string(forKey: Key.soundSet) ?? "") ?? .chime
        duckOtherAudioWhileDictating = defaults.bool(forKey: Key.duckOtherAudio)
        hudShowsTranscript = defaults.object(forKey: Key.hudShowsTranscript) as? Bool ?? true
        hudScale = defaults.object(forKey: Key.hudScale) as? Double ?? 1.0
        hudClearsMenuBar = defaults.object(forKey: Key.hudClearsMenuBar) as? Bool ?? false
        revealStyle = TalkifyRevealStyle(rawValue: defaults.string(forKey: Key.revealStyle) ?? "") ?? .slide
        hudPalette = TalkifyHUDPalette(rawValue: defaults.string(forKey: Key.hudPalette) ?? "") ?? .intelligence
        voiceVisual = TalkifyVoiceVisualStyle(rawValue: defaults.string(forKey: Key.voiceVisual) ?? "") ?? .edgeGlowDraft
        waveformStyle = TalkifyWaveformStyle(rawValue: defaults.string(forKey: Key.waveformStyle) ?? "") ?? .chartLine
        longDraftStyle = TalkifyLongDraftStyle(rawValue: defaults.string(forKey: Key.longDraftStyle) ?? "") ?? .growDown
        flyingGhostShowsDraft = defaults.object(forKey: Key.flyingGhostShowsDraft) as? Bool ?? true
        triggerKey = TalkifyTriggerKey(rawValue: defaults.string(forKey: Key.triggerKey) ?? "") ?? .fn
        mouseTrigger = TalkifyMouseTrigger(rawValue: defaults.string(forKey: Key.mouseTrigger) ?? "") ?? .none
        secondaryTriggerKey = TalkifyTriggerKey(rawValue: defaults.string(forKey: Key.secondaryTriggerKey) ?? "") ?? .rightOption
        translateTriggerKey = TalkifyTriggerKey(rawValue: defaults.string(forKey: Key.translateTriggerKey) ?? "") ?? .rightCommand
        readAloudShortcutKey = TalkifyActionShortcut(rawValue: defaults.string(forKey: Key.readAloudShortcutKey) ?? "") ?? .readAloudR
        translateShortcutKey = TalkifyActionShortcut(rawValue: defaults.string(forKey: Key.translateShortcutKey) ?? "") ?? .translateT
    }

    func setEnabled(_ enabled: Bool) {
        let accepted = enabled && TalkifyRuntime.canEnable
        isEnabled = accepted
        defaults.set(accepted, forKey: Key.enabled)
    }
}
