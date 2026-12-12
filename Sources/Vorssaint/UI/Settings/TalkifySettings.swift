// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The dictation page: Talkify's preferences, on a Sadoyo Settings page.
///
/// Every preference is the feature's own, held by `TalkifyCoordinator.shared.settings`
/// under Talkify's key strings, so a dictation setup carried over from Talkify
/// is the setup here. What Sadoyo owns is the shape of the page: its groups use
/// the same Form and Section, the same shortcut recorder field, the same
/// permission rows as the pages beside it, and the session is drawn by Sadoyo's
/// island rather than by a window of Talkify's.
///
/// The page is offered only on a Mac that can run the feature
/// (`TalkifySupport.isSupported`, answered where the page is listed). Every
/// macOS 26 API it drives, the speech language list, the translation targets
/// and the synthesis voices, is reached inside `if #available`, so the file
/// builds and the page renders on macOS 14 with the platform reason named and
/// no control wired to a gated type.
struct TalkifySettingsView: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var router = SettingsRouter.shared
    @AppStorage(DefaultsKey.talkifyEnabled) private var enabled = false
    @State private var languages: [TalkifySpeechLanguage] = []
    @State private var targets: [TalkifyTranslationTarget] = []
    @State private var usage = TalkifyUsageTracker()

    private var settings: TalkifySettings { TalkifyCoordinator.shared.settings }
    private var text: TalkifySettingsStrings { TalkifySettingsStrings.text(l10n.language) }

    var body: some View {
        Form {
            Section(text.pageTitle) {
                Text(text.pageCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle(text.enableToggle, isOn: $enabled)
                    .onChange(of: enabled) { _, _ in
                        // The switch, the island and the system are the gate;
                        // this is the one place that asks for it after a write.
                        TalkifyCoordinator.shared.applyEnabledState()
                    }
                Text(text.enableCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                blockerNotice
                if TalkifySupport.isSupported, TalkifyCoordinator.shared.isRunning {
                    Label(text.runningNow, systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                    Button(text.keyStartNow) { TalkifyCoordinator.shared.toggleDictationFromMenu() }
                }
            }

            if TalkifySupport.isSupported, #available(macOS 26.0, *) {
                keySection
                languageSection
                shapingSection
                insertionSection
                soundSection
                historySection
                insightsSection
                dropSection
                TalkifyReadAloudSection()
                appearanceSection
            }
        }
        .formStyle(.grouped)
        .task { await loadGatedCatalogs() }
    }

    // MARK: - Why it is not running

    @ViewBuilder private var blockerNotice: some View {
        if let blocker = TalkifyCoordinator.shared.blocker {
            VStack(alignment: .leading, spacing: 6) {
                Label(reason(for: blocker), systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                if blocker == .islandOff {
                    Button(text.openIslandSettings) {
                        router.request(FeatureSettingsDestination(.notch))
                    }
                    .controlSize(.small)
                }
            }
        }
    }

    /// The reason, in the words of this page. The platform reason is shown
    /// verbatim on every Mac, including the ones that can run the feature.
    private func reason(for blocker: TalkifySupport.Blocker) -> String {
        switch blocker {
        case .platform: return text.blockerPlatform
        case .islandOff: return text.blockerIsland
        case .off: return text.blockerOff
        }
    }

    // MARK: - Keys

    private var keySection: some View {
        Section(text.keySection) {
            TalkifyKeyRecorderRow(role: .dictation,
                                  title: text.keyDictation,
                                  caption: text.keyDictationCaption,
                                  holdTrigger: true,
                                  defaultBinding: .rightCommandTrigger)
            if settings.isSecondLanguageEnabled {
                TalkifyKeyRecorderRow(role: .secondLanguage,
                                      title: text.secondLanguage,
                                      caption: text.secondLanguageCaption,
                                      holdTrigger: true,
                                      defaultBinding: .rightOptionTrigger)
            }
            if settings.isTranslationEnabled {
                TalkifyKeyRecorderRow(role: .translate,
                                      title: text.keyTranslate,
                                      caption: text.keyTranslateCaption,
                                      holdTrigger: true,
                                      defaultBinding: .rightCommandTrigger)
            }
            TalkifyKeyRecorderRow(role: .readAloud,
                                  title: text.keyReadAloud,
                                  caption: text.readAloudCaption,
                                  holdTrigger: false,
                                  defaultBinding: nil)
            if !permissions.accessibility {
                Text(text.permissionSection)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                PermissionRow(kind: .accessibility)
                PermissionRow(kind: .microphone)
            }
        }
    }

    // MARK: - Languages and translation

    private var languageSection: some View {
        Section(text.languageSection) {
            Picker(text.languageDictation, selection: recognitionBinding) {
                Text(String(format: text.languageAutomaticFormat, automaticName)).tag("")
                ForEach(languages) { language in
                    Text(languageLabel(language)).tag(language.id)
                }
                if !settings.recognitionLocaleIdentifier.isEmpty,
                   !languages.contains(where: { $0.id == settings.recognitionLocaleIdentifier }) {
                    Text(storedLanguageName(settings.recognitionLocaleIdentifier))
                        .tag(settings.recognitionLocaleIdentifier)
                }
            }
            Text(text.languageDictationCaption)
                .font(.caption)
                .foregroundStyle(.secondary)

            Picker(text.secondLanguage, selection: secondaryBinding) {
                Text(text.off).tag("")
                ForEach(languages.filter { $0.id != settings.recognitionLocaleIdentifier }) { language in
                    Text(languageLabel(language)).tag(language.id)
                }
                if !settings.secondaryRecognitionLocaleIdentifier.isEmpty,
                   !languages.contains(where: {
                       $0.id == settings.secondaryRecognitionLocaleIdentifier
                   }) {
                    Text(storedLanguageName(settings.secondaryRecognitionLocaleIdentifier))
                        .tag(settings.secondaryRecognitionLocaleIdentifier)
                }
            }
            Text(settings.isSecondLanguageEnabled
                 ? text.secondLanguageCaption
                 : text.secondLanguageOff)
                .font(.caption)
                .foregroundStyle(.secondary)

            Picker(text.translateInto, selection: translationBinding) {
                Text(text.off).tag("")
                ForEach(targets) { target in
                    Text(target.label).tag(target.id)
                }
                if !settings.translationTargetIdentifier.isEmpty,
                   !targets.contains(where: {
                       $0.id == settings.translationTargetIdentifier
                   }) {
                    Text("\(storedLanguageName(settings.translationTargetIdentifier)) "
                         + "(\(text.languageNotFromYours))")
                        .tag(settings.translationTargetIdentifier)
                }
            }
            Text(settings.isTranslationEnabled ? translationPair : text.translateOff)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(text.languageBothLoaded)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    /// What the pair is called: the dictation language the session listens in,
    /// and the target it inserts.
    private var translationPair: String {
        let source = Locale(identifier: settings.recognitionLocaleIdentifier.isEmpty
                            ? Locale.current.identifier
                            : settings.recognitionLocaleIdentifier)
        guard let pair = settings.translationPair(from: source) else {
            return text.languageNotFromYours
        }
        return String(format: text.languagePairFormat,
                      TalkifySpeechLanguageCatalog.shortName(for: Locale(identifier: pair.source.languageCode?.identifier ?? "")),
                      TalkifySpeechLanguageCatalog.shortName(for: Locale(identifier: pair.target.languageCode?.identifier ?? "")))
    }

    private var automaticName: String {
        let code = Locale.current.language.languageCode?.identifier
        return languages.first { $0.locale.language.languageCode?.identifier == code }?.name ?? "English"
    }

    private func languageLabel(_ language: TalkifySpeechLanguage) -> String {
        language.isInstalled
            ? language.name
            : "\(language.name) (\(text.languageFirstUse))"
    }

    private func storedLanguageName(_ identifier: String) -> String {
        TalkifySpeechLanguageCatalog.shortName(for: Locale(identifier: identifier))
    }

    private var recognitionBinding: Binding<String> {
        Binding(get: { settings.recognitionLocaleIdentifier },
                set: { settings.recognitionLocaleIdentifier = $0 })
    }

    private var secondaryBinding: Binding<String> {
        Binding(get: { settings.secondaryRecognitionLocaleIdentifier },
                set: { settings.secondaryRecognitionLocaleIdentifier = $0 })
    }

    private var translationBinding: Binding<String> {
        Binding(get: { settings.translationTargetIdentifier },
                set: { settings.translationTargetIdentifier = $0 })
    }

    /// The two lists that need macOS 26. Both are read-only reads of what this
    /// Mac ships; a failure leaves the stored picks shown by name.
    @MainActor
    private func loadGatedCatalogs() async {
        guard #available(macOS 26.0, *) else { return }
        if languages.isEmpty {
            languages = await TalkifySpeechLanguageCatalog.available()
        }
        guard settings.isTranslationEnabled, targets.isEmpty,
              let sourceCode = Locale(identifier: settings.recognitionLocaleIdentifier.isEmpty
                                      ? Locale.current.identifier
                                      : settings.recognitionLocaleIdentifier).language.languageCode?.identifier
        else { return }
        let service = TalkifyTranslationService(client: .live)
        targets = await service.targets(from: Locale(identifier: sourceCode))
        await service.shutDown()
    }

    // MARK: - Prompt shaping

    private var shapingSection: some View {
        Section(text.shapingSection) {
            Toggle(text.shapingEnable, isOn: shapingBinding)
            Text(text.shapingCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
            if settings.promptShapingEnabled {
                Picker(text.shapingPrompt, selection: shapingPromptBinding) {
                    ForEach(settings.shapingPrompts) { prompt in
                        Text(prompt.name).tag(prompt.id)
                    }
                }
                Button(text.shapingRestore) { settings.restoreDefaultShapingPrompts() }
                    .controlSize(.small)
            }
        }
    }

    private var shapingBinding: Binding<Bool> {
        Binding(get: { settings.promptShapingEnabled },
                set: { settings.promptShapingEnabled = $0 })
    }

    private var shapingPromptBinding: Binding<String> {
        Binding(get: { settings.promptShapingPromptID },
                set: { settings.promptShapingPromptID = $0 })
    }

    // MARK: - Where the words land, and the sounds around them

    private var insertionSection: some View {
        Section(text.insertionSection) {
            Picker(text.insertionLabel, selection: insertionBinding) {
                Text(text.insertionInsert).tag(TalkifyInsertionDestination.insert)
                Text(text.insertionClipboard).tag(TalkifyInsertionDestination.clipboardOnly)
                Text(text.insertionBoth).tag(TalkifyInsertionDestination.both)
            }
            Text(text.insertionCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var insertionBinding: Binding<TalkifyInsertionDestination> {
        Binding(get: { settings.insertionDestination },
                set: { settings.insertionDestination = $0 })
    }

    private var soundSection: some View {
        Section(text.soundSection) {
            Toggle(text.soundEnable, isOn: soundsEnabledBinding)
            Picker(text.soundSet, selection: soundSetBinding) {
                ForEach(TalkifyDictationSoundSet.allCases, id: \.self) { set in
                    Text(set.rawValue).tag(set)
                }
            }
            .disabled(!settings.dictationSoundsEnabled)
            Slider(value: volumeBinding, in: TalkifyDictationSoundSettings.volumeRange) {
                Text(text.soundVolume)
            }
            .disabled(!settings.dictationSoundsEnabled)
            Toggle(text.soundDuck, isOn: duckBinding)
            Text(text.soundDuckCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var soundsEnabledBinding: Binding<Bool> {
        Binding(get: { settings.dictationSoundsEnabled },
                set: { settings.dictationSoundsEnabled = $0 })
    }

    private var soundSetBinding: Binding<TalkifyDictationSoundSet> {
        Binding(get: { settings.soundSet }, set: { settings.soundSet = $0 })
    }

    private var volumeBinding: Binding<Double> {
        Binding(get: { settings.dictationSoundVolume },
                set: { settings.dictationSoundVolume = $0 })
    }

    private var duckBinding: Binding<Bool> {
        Binding(get: { settings.duckOtherAudioWhileDictating },
                set: { settings.duckOtherAudioWhileDictating = $0 })
    }

    // MARK: - History and insights

    private var historySection: some View {
        Section(text.historySection) {
            Toggle(text.historyEnable, isOn: historyEnabledBinding)
            Text(text.historyCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
            if settings.dictationHistoryEnabled {
                folderRow(folder: settings.dictationHistoryFolder,
                          fallback: TalkifyDictationHistoryStore.defaultFolderURL,
                          label: text.historyFolder,
                          choose: text.historyChoose,
                          reveal: text.historyReveal,
                          onChoose: { picked in settings.dictationHistoryFolder = picked })
            }
        }
    }

    private var historyEnabledBinding: Binding<Bool> {
        Binding(get: { settings.dictationHistoryEnabled },
                set: { settings.dictationHistoryEnabled = $0 })
    }

    private var insightsSection: some View {
        Section(text.insightsSection) {
            Text(text.insightsCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
            let summary = usage.summary()
            if summary.completedSessions == 0 {
                Text(text.insightsNothing)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(String(format: text.insightsWordsFormat, summary.totalWords.formatted()))
                Text(String(format: text.insightsSessionsFormat, summary.completedSessions.formatted()))
                Text(String(format: text.insightsPerMinuteFormat,
                            Int(summary.averageWordsPerMinute.rounded()).formatted()))
                Text(String(format: text.insightsStreakFormat, summary.currentStreak.formatted()))
                let week = usage.momentum()
                Text(String(format: text.insightsWeekFormat, week.currentWordCount.formatted()))
            }
            if let errorMessage = usage.errorMessage {
                Label(String(format: text.insightsFailedFormat, errorMessage),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .task { await usage.load() }
    }

    // MARK: - Drop transcription

    private var dropSection: some View {
        Section(text.dropSection) {
            Text(text.dropCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker(text.dropDestination, selection: transcriptDestinationBinding) {
                Text(text.dropBeside).tag(TalkifyTranscriptDestination.Preference.besideSource)
                Text(text.dropFolderChoice).tag(TalkifyTranscriptDestination.Preference.chosenFolder)
            }
            if settings.transcriptDestination == .chosenFolder {
                folderRow(folder: settings.transcriptFolder,
                          fallback: nil,
                          label: text.dropFolder,
                          choose: text.historyChoose,
                          reveal: text.historyReveal,
                          onChoose: { picked in settings.transcriptFolder = picked })
            }
            Button(text.dropChooseFile) { TalkifyCoordinator.shared.pickDropFile() }
        }
    }

    private var transcriptDestinationBinding: Binding<TalkifyTranscriptDestination.Preference> {
        Binding(get: { settings.transcriptDestination },
                set: { settings.transcriptDestination = $0 })
    }

    // MARK: - The session in the island

    private var appearanceSection: some View {
        Section(text.appearanceSection) {
            Text(text.appearanceCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker(text.appearanceVisual, selection: visualBinding) {
                ForEach(TalkifyHUDVoiceVisualStyle.allCases, id: \.self) { style in
                    Text(style.rawValue).tag(style)
                }
            }
            if settings.voiceVisual == .waveform {
                Picker(text.appearanceWaveform, selection: waveformBinding) {
                    ForEach(TalkifyHUDWaveformStyle.allCases, id: \.self) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
            }
            if settings.voiceVisual.usesEdgeGlow {
                Picker(text.appearanceGlow, selection: glowBinding) {
                    ForEach(TalkifyHUDGlowPalette.allCases, id: \.self) { palette in
                        Text(palette.rawValue).tag(palette)
                    }
                }
            }
            if settings.voiceVisual == .flyingGhost {
                Toggle(text.appearanceShowsDraft, isOn: showsDraftBinding)
            }
            Picker(text.appearanceReveal, selection: revealBinding) {
                Text(text.revealSlide).tag(TalkifyHUDRevealStyle.slide)
                Text(text.revealUnfurl).tag(TalkifyHUDRevealStyle.unfurl)
                Text(text.revealBloom).tag(TalkifyHUDRevealStyle.bloom)
                Text(text.revealDrift).tag(TalkifyHUDRevealStyle.drift)
            }
            Picker(text.appearanceLongDraft, selection: longDraftBinding) {
                Text(text.longDraftTail).tag(TalkifyHUDLongDraftStyle.tailOnly)
                Text(text.longDraftGrow).tag(TalkifyHUDLongDraftStyle.growDown)
                Text(text.longDraftShrink).tag(TalkifyHUDLongDraftStyle.shrinkToFit)
            }
            VStack(alignment: .leading, spacing: 4) {
                Slider(value: scaleBinding,
                       in: TalkifyHUDMetrics.minimumScale...TalkifyHUDMetrics.maximumScale) {
                    Text(text.appearanceSize)
                }
                Text("\(Int((settings.hudScale * 100).rounded()))%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Toggle(text.appearanceClearsMenuBar, isOn: clearsMenuBarBinding)
            Text(text.appearanceClearsMenuBarCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var visualBinding: Binding<TalkifyHUDVoiceVisualStyle> {
        Binding(get: { settings.voiceVisual }, set: { settings.voiceVisual = $0 })
    }

    private var waveformBinding: Binding<TalkifyHUDWaveformStyle> {
        Binding(get: { settings.waveformStyle }, set: { settings.waveformStyle = $0 })
    }

    private var glowBinding: Binding<TalkifyHUDGlowPalette> {
        Binding(get: { settings.glowPalette }, set: { settings.glowPalette = $0 })
    }

    private var showsDraftBinding: Binding<Bool> {
        Binding(get: { settings.flyingGhostShowsDraft },
                set: { settings.flyingGhostShowsDraft = $0 })
    }

    private var revealBinding: Binding<TalkifyHUDRevealStyle> {
        Binding(get: { settings.revealStyle }, set: { settings.revealStyle = $0 })
    }

    private var longDraftBinding: Binding<TalkifyHUDLongDraftStyle> {
        Binding(get: { settings.longDraftStyle }, set: { settings.longDraftStyle = $0 })
    }

    private var scaleBinding: Binding<Double> {
        Binding(get: { settings.hudScale }, set: { settings.hudScale = $0 })
    }

    private var clearsMenuBarBinding: Binding<Bool> {
        Binding(get: { settings.hudClearsMenuBar }, set: { settings.hudClearsMenuBar = $0 })
    }

    // MARK: - Folder rows

    /// A folder, its path, and the two ways out of it. `fallback` is the folder
    /// the feature writes to when the person has not picked one.
    private func folderRow(folder: URL?,
                           fallback: URL?,
                           label: String,
                           choose: String,
                           reveal: String,
                           onChoose: @escaping (URL?) -> Void) -> some View {
        let shown = folder ?? fallback
        return HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                Text(shown.map { abbreviate($0.path) } ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            Spacer()
            HStack(spacing: 6) {
                Button(choose) {
                    onChoose(chooseFolder(startingAt: shown))
                }
                .controlSize(.small)
                Button(reveal) {
                    if let shown { NSWorkspace.shared.activateFileViewerSelecting([shown]) }
                }
                .controlSize(.small)
                .disabled(shown == nil)
            }
        }
    }

    private func abbreviate(_ path: String) -> String {
        path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    private func chooseFolder(startingAt url: URL?) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = url
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }
}

/// One of the feature's own key bindings, recorded in the app's shortcut
/// field. The field is Sadoyo's; the value is `TalkifyKeyBinding`, because the
/// feature's triggers are its own and are stored under its own keys.
private struct TalkifyKeyRecorderRow: View {
    @ObservedObject private var l10n = L10n.shared
    let role: TalkifyBindingRole
    let title: String
    let caption: String
    /// A held trigger (fn, right ⌥) may be recorded as modifiers alone; Read
    /// Aloud fires from a key press and needs a combination.
    let holdTrigger: Bool
    /// The binding the Reset button restores. Nil means the role has no
    /// default — Read Aloud ships without a key, and resetting it removes the
    /// recorded one.
    let defaultBinding: TalkifyKeyBinding?
    @State private var note: String?
    @State private var isRecording = false

    private var settings: TalkifySettings { TalkifyCoordinator.shared.settings }
    private var text: TalkifySettingsStrings { TalkifySettingsStrings.text(l10n.language) }
    private var binding: TalkifyKeyBinding? { settings.binding(for: role) }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 8) {
                ShortcutRowLabel(title: title,
                                 symbolName: nil,
                                 contextLabel: caption,
                                 statusText: nil,
                                 statusIsActive: false)
                Spacer()
                HStack(spacing: 8) {
                    ShortcutRecorderButton(shortcut: displayShortcut,
                                           isEnabled: true,
                                           waitingTitle: l10n.s.shortcutPressKeys,
                                           requiresModifier: !holdTrigger,
                                           emptyTitle: binding?.label ?? text.keyNone,
                                           recordingChanged: { recording in
                                               isRecording = recording
                                               // The feature's own trigger has to
                                               // stand down while the field listens.
                                               settings.isRecordingKeybind = recording
                                           },
                                           captureModifiersAction: holdTrigger
                                               ? { modifiers in commit(binding(forChord: modifiers)) }
                                               : nil,
                                           invalidAction: { note = text.keyHeldNote },
                                           captureAction: { commit(binding(forKey: $0)) })
                        .frame(width: 108)
                    if let defaultBinding {
                        Button(String(format: text.keyResetFormat, defaultBinding.label)) {
                            note = nil
                            settings.setBinding(defaultBinding, for: role)
                        }
                        .disabled(binding?.hasSameInputAndModifiers(as: defaultBinding) ?? false)
                    } else if let binding {
                        Button(text.keyNone) {
                            note = nil
                            settings.setBinding(nil, for: role)
                        }
                        .disabled(false)
                    }
                }
            }
            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else if isRecording {
                Text(ShortcutRecordingCaption.text(l10n.s, canClear: false))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if binding?.isMouseButton == true {
                Text(text.keyMouseNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if let binding, let other = settings.roleUsing(binding, excluding: role) {
                Text(String(format: text.keyAlsoUsedByFormat, roleName(other)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func roleName(_ role: TalkifyBindingRole) -> String {
        switch role {
        case .dictation: return text.roleDictation
        case .secondLanguage: return text.roleSecondLanguage
        case .translate: return text.roleTranslate
        case .readAloud: return text.roleReadAloud
        }
    }

    /// The field's title comes from the binding's own label, which is the only
    /// thing that can name "fn", "right ⌥" or a mouse button. The `GlobalShortcut`
    /// passed to the field is what a new press replaces.
    private var displayShortcut: GlobalShortcut {
        GlobalShortcut(keyCode: binding?.keyCode ?? Self.unrepresentableKeyCode,
                       modifiers: GlobalShortcutModifiers(cgFlags: binding?.modifiers ?? []))
    }

    private static let unrepresentableKeyCode: Int64 = 0xFFFF

    private func commit(_ binding: TalkifyKeyBinding?) {
        guard let binding else { return }
        if let other = settings.roleUsing(binding, excluding: role) {
            note = String(format: text.keyAlsoUsedByFormat, roleName(other))
            return
        }
        note = nil
        settings.setBinding(binding, for: role)
    }

    /// A key press: the key it named, plus the modifiers held beside it.
    private func binding(forKey shortcut: GlobalShortcut) -> TalkifyKeyBinding {
        TalkifyKeyBinding(keyCode: shortcut.keyCode,
                          modifierFlags: shortcut.modifiers.cgFlags.rawValue,
                          isModifierKey: TalkifyKeyBinding.modifierKeyName(forKeyCode: shortcut.keyCode) != nil,
                          label: shortcut.displayString,
                          keyEquivalent: Self.menuKeyEquivalent(for: shortcut))
    }

    /// A held chord. A `TalkifyKeyBinding` is one bound key plus required
    /// modifiers, and the feature's own click-a-keyboard picker makes the last
    /// modifier the bound key, so the same rule is used here; the left-hand key
    /// code stands for the modifier, whose side the recorder does not report.
    private func binding(forChord modifiers: GlobalShortcutModifiers) -> TalkifyKeyBinding? {
        let order: [(GlobalShortcutModifiers, Int64)] = [
            (.command, 55), (.control, 59), (.option, 58), (.shift, 56),
        ]
        var keyCode: Int64?
        var required: NSEvent.ModifierFlags = []
        for (modifier, code) in order where modifiers.contains(modifier) {
            if let previous = keyCode {
                required.insert(TalkifyKeyBinding.cocoaModifier(forKeyCode: previous))
            }
            keyCode = code
        }
        guard let keyCode, let name = TalkifyKeyBinding.modifierKeyName(forKeyCode: keyCode) else {
            return nil
        }
        let symbols = TalkifyKeyBinding.modifierSymbols(required)
        return TalkifyKeyBinding(keyCode: keyCode,
                                 modifierFlags: TalkifyKeyBinding.cgFlags(from: required).rawValue,
                                 isModifierKey: true,
                                 label: symbols.isEmpty ? name : "\(symbols) \(name)",
                                 keyEquivalent: "")
    }

    /// The menu key equivalent, kept in the shape the stored binding has
    /// always had: a printable key as a lowercase character, Escape as Escape.
    private static func menuKeyEquivalent(for shortcut: GlobalShortcut) -> String {
        if shortcut.keyCode == 53 { return "\u{1B}" }
        guard let label = shortcut.keyCaps.last, label.count == 1,
              label.rangeOfCharacter(from: .letters) != nil else { return "" }
        return label.lowercased()
    }
}

/// The Read Aloud section. Its voice list is `AVSpeechSynthesisVoice`'s
/// enhanced, premium and Personal voices, which the ported catalog reads on
/// macOS 26, so the whole section is gated with the catalog.
@available(macOS 26.0, *)
private struct TalkifyReadAloudSection: View {
    @ObservedObject private var l10n = L10n.shared
    @State private var voices = TalkifyVoiceCatalog()

    private var settings: TalkifySettings { TalkifyCoordinator.shared.settings }
    private var text: TalkifySettingsStrings { TalkifySettingsStrings.text(l10n.language) }

    var body: some View {
        Section(text.readAloudSection) {
            Text(text.readAloudCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker(text.readAloudVoice, selection: voiceBinding) {
                Text(text.readAloudSystemVoice).tag("")
                ForEach(voices.voices, id: \.identifier) { voice in
                    Text(TalkifyVoiceCatalog.label(for: voice)).tag(voice.identifier)
                }
                if !settings.readAloudVoiceID.isEmpty,
                   !voices.voices.contains(where: { $0.identifier == settings.readAloudVoiceID }) {
                    Text(settings.readAloudVoiceID).tag(settings.readAloudVoiceID)
                }
            }
            Toggle(text.readAloudTranslates, isOn: translatesBinding)
            Text(text.readAloudTranslatesCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button(text.readAloudNow) { TalkifyCoordinator.shared.toggleReadAloud() }
                Button(text.readAloudDownload) { TalkifyVoiceCatalog.openVoiceDownloadSettings() }
                Button(text.readAloudPersonal) { TalkifyVoiceCatalog.openPersonalVoiceSettings() }
            }
            .controlSize(.small)
        }
    }

    private var voiceBinding: Binding<String> {
        Binding(get: { settings.readAloudVoiceID }, set: { settings.readAloudVoiceID = $0 })
    }

    private var translatesBinding: Binding<Bool> {
        Binding(get: { settings.readAloudTranslates },
                set: { settings.readAloudTranslates = $0 })
    }
}
