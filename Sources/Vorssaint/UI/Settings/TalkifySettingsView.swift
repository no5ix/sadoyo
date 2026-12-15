// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Talkify remains discoverable on every supported SADOYO system. On older
/// systems its master switch is disabled and no persisted preference can start
/// a service.
struct TalkifySettingsView: View {
    @ObservedObject private var settings = TalkifySettings.shared
    @ObservedObject private var coordinator = TalkifyCoordinator.shared
    @State private var languages: [TalkifySpeechLanguage] = []
    @State private var isLoadingLanguages = false
    @State private var voiceCatalog: TalkifyVoiceCatalog?
    @State private var editingPromptID: String?
    @State private var isPromptEditorPresented = false
    @State private var isDropTargeted = false
    @State private var previewSessionID = UUID()
    @StateObject private var previewLiveState = TalkifyHUDLiveState(audioLevel: 0.42)
    @State private var personalVoiceStatus: String?
    @State private var isConfirmingHistoryClear = false
    @State private var historyActionError: String?
    @State private var soundPreviewTask: Task<Void, Never>?
    @State private var soundPreview = TalkifySoundFeedback()
    private let historyStore = TalkifyDictationHistoryStore()

    /// Why Prompt Shaping cannot rewrite right now, shown beside its toggle.
    /// Shaping answers through the shared AI engine, so this reason comes
    /// from the engine's answering provider and names the configuration that
    /// is actually missing: AI switched off, a server provider without a URL
    /// in Settings under General, AI, or an Apple Intelligence configuration
    /// without the on-device model - reported long before a dictation
    /// session proves it. Nil while the answering provider can answer. Kept
    /// off the view's FoundationModels import: the engine and the live
    /// client own that framework alone.
    private var shapingUnavailabilityReason: String? {
        guard TalkifyRuntime.canEnable, #available(macOS 26.0, *) else { return nil }
        return TalkifyPromptShapingService(client: .aiEngine()).client.unavailabilityReason()
    }

    private var liveTranscriptTranslationSelection: Binding<String> {
        Binding(
            get: { settings.liveTranscriptTranslationTargetLanguageIdentifier ?? "" },
            set: { value in
                Task { await coordinator.updateLiveTranscriptTranslationTarget(value.isEmpty ? nil : value) }
            }
        )
    }

    private var translationTargetSelection: Binding<String> {
        Binding(
            get: { settings.translationTargetLanguageIdentifier ?? "" },
            set: { value in
                Task { await coordinator.updateTranslationTarget(value.isEmpty ? nil : value) }
            }
        )
    }

    private var languageSelection: Binding<String> {
        Binding(
            get: { settings.languageIdentifier ?? "" },
            set: { settings.languageIdentifier = $0.isEmpty ? nil : $0 }
        )
    }

    private var secondaryLanguageSelection: Binding<String> {
        Binding(
            get: { settings.secondaryLanguageIdentifier ?? "" },
            set: { settings.secondaryLanguageIdentifier = $0.isEmpty ? nil : $0 }
        )
    }

    private var fileTranscriptionLanguageSelection: Binding<String> {
        Binding(
            get: { settings.fileTranscriptionLanguageIdentifier ?? "" },
            set: { settings.fileTranscriptionLanguageIdentifier = $0.isEmpty ? nil : $0 }
        )
    }

    var body: some View {
        Form {
            Section {
                Toggle("Enable Talkify", isOn: Binding(
                    get: { settings.isEnabled },
                    set: { enabled in
                        Task { await coordinator.setEnabled(enabled) }
                    }
                ))
                .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)

                if !TalkifyAvailability.isSupported {
                    Label(TalkifyAvailability.requirementMessage, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if !TalkifyRuntime.isReady {
                    Label(TalkifyAvailability.buildRequirementMessage, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let progress = coordinator.modelDownloadProgress {
                    ProgressView(
                        "Downloading \(coordinator.modelDownloadLanguage ?? "speech model")…",
                        value: progress
                    )
                } else if coordinator.isPreparing {
                    ProgressView("Preparing speech recognition…")
                }
                if let status = coordinator.statusMessage {
                    Text(status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("General")
            } footer: {
                Text("Talkify provides on-device dictation. Hold the \(settings.triggerKey.title) key to dictate and release it to insert the recognized text.")
            }

            Section("Shortcuts") {
                Picker("Hold-to-dictate trigger", selection: $settings.triggerKey) {
                    ForEach(TalkifyTriggerKey.allCases) { key in
                        Text(key.title).tag(key)
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)
                Picker("Mouse trigger", selection: $settings.mouseTrigger) {
                    ForEach(TalkifyMouseTrigger.allCases) { trigger in
                        Text(trigger.title).tag(trigger)
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)
                Picker("Second-language trigger", selection: $settings.secondaryTriggerKey) {
                    ForEach(TalkifyTriggerKey.allCases) { key in Text(key.title).tag(key) }
                }
                .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing || settings.secondaryLanguageIdentifier == nil)
                Picker("Dictate and translate trigger", selection: $settings.translateTriggerKey) {
                    ForEach(TalkifyTriggerKey.allCases) { key in Text(key.title).tag(key) }
                }
                .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing || settings.translationTargetLanguageIdentifier == nil)
                HStack {
                    Text("Read Aloud shortcut")
                    Spacer()
                    TalkifyShortcutRecorder(shortcut: $settings.readAloudShortcutKey)
                        .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)
                }
                HStack {
                    Text("Translate selection shortcut")
                    Spacer()
                    TalkifyShortcutRecorder(shortcut: $settings.translateShortcutKey)
                        .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)
                }
                Text("Hold the selected keyboard or mouse trigger to dictate. The primary, second-language, and translate triggers can be configured independently. A selected mouse button is reserved by Talkify and takes priority over SADOYO mouse-button shortcuts for that button. The recorded action shortcuts run Read Aloud and translate selected text.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Appearance") {
                GroupBox("Live preview") {
                    TalkifyHUDView(snapshot: previewSnapshot, liveState: previewLiveState, housingHeight: 52, usesLiveEffects: false)
                        .frame(height: 92)
                        .background(Color.black, in: RoundedRectangle(cornerRadius: 14))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                Picker("While listening", selection: $settings.voiceVisual) {
                    ForEach(TalkifyVoiceVisualStyle.allCases) { visual in
                        Text(visual.rawValue).tag(visual)
                    }
                }
                Text("The visual shown during Direct Dictation")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if settings.voiceVisual.usesEdgeGlow {
                    Picker("Glow palette", selection: $settings.hudPalette) {
                        ForEach(TalkifyHUDPalette.allCases) { palette in
                            Text(palette.title).tag(palette)
                        }
                    }
                    Text("The colors used by the edge beam")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Toggle("Show live draft", isOn: $settings.flyingGhostShowsDraft)
                Text("Show your words as you speak. Turn this off to keep the HUD compact.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Toggle("Show live transcript below the Notch", isOn: $settings.hudShowsTranscript)
                    .disabled(!TalkifyRuntime.canEnable)
                HStack {
                    Text("HUD size")
                    Slider(value: $settings.hudScale, in: 0.2...1.0, step: 0.05)
                        .disabled(!TalkifyRuntime.canEnable)
                    Text("\(Int(settings.hudScale * 100))%")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 42, alignment: .trailing)
                }
                Toggle("Clear the menu bar on other displays", isOn: $settings.hudClearsMenuBar)
                    .disabled(!TalkifyRuntime.canEnable)
                Text("A display with no notch has nothing to hug, so the shape sits where a notch would be. Turn this on if it covers your menu bar icons.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Picker("Reveal style", selection: $settings.revealStyle) {
                    ForEach(TalkifyRevealStyle.allCases) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                Text("How the HUD appears when Direct Dictation starts")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Sounds") {
                Toggle("Lower other audio while dictating", isOn: $settings.duckOtherAudioWhileDictating)
                    .disabled(!TalkifyRuntime.canEnable)
                Text("This lowers the default output device's system-wide volume to 20% while listening. Talkify restores the original level only if you have not changed it yourself. Some audio devices do not support volume control.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Toggle("Play dictation sounds", isOn: $settings.soundsEnabled)
                    .disabled(!TalkifyRuntime.canEnable)
                Picker("Sound set", selection: $settings.soundSet) {
                    ForEach(TalkifySoundSet.allCases) { sound in
                        Text(sound.rawValue).tag(sound)
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || !settings.soundsEnabled)
                HStack {
                    Text("Volume")
                    Slider(value: $settings.soundVolume, in: 0...1)
                        .disabled(!TalkifyRuntime.canEnable || !settings.soundsEnabled)
                    Text("\(Int(settings.soundVolume * 100))%")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 42, alignment: .trailing)
                }
                Button("Preview sounds") {
                    soundPreviewTask?.cancel()
                    let selectedSet = settings.soundSet
                    let volume = settings.soundVolume
                    let enabled = settings.soundsEnabled
                    let duration = soundPreview.play(.begin, enabled: enabled, volume: volume, soundSet: selectedSet)
                    soundPreviewTask = Task { @MainActor in
                        try? await Task.sleep(for: .seconds(max(duration, 0.05)))
                        guard !Task.isCancelled else { return }
                        soundPreview.play(.finish, enabled: enabled, volume: volume, soundSet: selectedSet)
                        soundPreviewTask = nil
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || !settings.soundsEnabled)
                .onChange(of: settings.soundSet) { soundPreviewTask?.cancel(); soundPreview.stop() }
                .onChange(of: settings.soundVolume) { soundPreviewTask?.cancel(); soundPreview.stop() }
                .onChange(of: settings.soundsEnabled) { soundPreviewTask?.cancel(); soundPreview.stop() }
            }

            Section("Dictation") {
                if languages.isEmpty {
                    Button(isLoadingLanguages ? "Loading available languages…" : "Load available languages") {
                        guard !isLoadingLanguages else { return }
                        isLoadingLanguages = true
                        Task { @MainActor in
                            defer { isLoadingLanguages = false }
                            if #available(macOS 26.0, *) {
                                languages = await TalkifySpeechLanguageCatalog.available()
                            }
                        }
                    }
                    .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing || isLoadingLanguages)
                    Text("The Apple Speech language catalog is loaded only when requested. Opening Talkify Settings will not initialize the speech runtime or its large model cache.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Language", selection: languageSelection) {
                        Text("System Default").tag("")
                        ForEach(languages) { language in
                            Text(language.isInstalled ? language.name : "\(language.name) · Download required").tag(language.locale.identifier)
                        }
                    }
                    .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)
                }

                Picker("Second language", selection: secondaryLanguageSelection) {
                    Text("Off").tag("")
                    ForEach(languages.filter { $0.locale.identifier != (settings.languageIdentifier ?? "") }) { language in
                        Text(language.isInstalled ? language.name : "\(language.name) · Download required")
                            .tag(language.locale.identifier)
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)
                Picker("After dictation", selection: $settings.insertionDestination) {
                    ForEach(TalkifyInsertionDestination.allCases, id: \.self) { destination in
                        Text(destination.title).tag(destination)
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)
            }

            Section("Translation") {
                Picker("Live Transcript Translation", selection: liveTranscriptTranslationSelection) {
                    Text("Off").tag("")
                    ForEach(coordinator.translationTargets) { target in
                        Text(target.label).tag(target.id)
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || !settings.isEnabled || coordinator.isPreparing)

                switch coordinator.liveTranslationState {
                case .none, .ready:
                    EmptyView()
                case .needsDownload:
                    Button("Download Live Translation Model") {
                        Task { await coordinator.installLiveTranscriptTranslationModel() }
                    }
                case .downloading:
                    ProgressView("Downloading live translation model…")
                case .failed:
                    Text("Live transcript translation is unavailable for this language.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Picker("Translate selected text to", selection: translationTargetSelection) {
                    Text("Choose a language").tag("")
                    ForEach(coordinator.translationTargets) { target in
                        Text(target.label).tag(target.id)
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || !settings.isEnabled || coordinator.isPreparing)

                switch coordinator.translationState {
                case .none:
                    Text("Choose a target language to discover available translation models.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                case .ready:
                    Label("Translation model ready", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.secondary)
                case .needsDownload:
                    Button("Download Translation Model") {
                        Task { await coordinator.installTranslationModel() }
                    }
                    .disabled(coordinator.isTranslating)
                case .downloading:
                    ProgressView("Downloading translation model…")
                case .failed:
                    Text("The translation model is unavailable.")
                        .foregroundStyle(.secondary)
                }

                Button(coordinator.isTranslating ? "Translating…" : "Translate Selected Text") {
                    Task { await coordinator.translateSelection() }
                }
                .disabled(!TalkifyRuntime.canEnable || !settings.isEnabled
                    || coordinator.translationState != .ready || coordinator.isTranslating)
            }

            Section("Drop Transcription") {
                Toggle("Enable audio and video transcription", isOn: $settings.dropTranscriptionEnabled)
                    .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)

                Picker("File transcription language", selection: fileTranscriptionLanguageSelection) {
                    Text("Follow primary dictation language").tag("")
                    ForEach(languages) { language in
                        Text(language.isInstalled ? language.name : "\(language.name) · Download required")
                            .tag(language.locale.identifier)
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || !settings.dropTranscriptionEnabled || coordinator.isTranscribingFile)

                Picker("Save transcripts to", selection: $settings.transcriptDestination) {
                    ForEach(TalkifyTranscriptDestination.Preference.allCases, id: \.self) { preference in
                        Text(preference.title).tag(preference)
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || !settings.dropTranscriptionEnabled || coordinator.isTranscribingFile)

                if settings.transcriptDestination == .chosenFolder {
                    HStack {
                        Text(settings.transcriptFolderPath ?? "No folder chosen; Desktop will be used.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        Spacer()
                        Button("Choose Folder…") { chooseTranscriptFolder() }
                            .disabled(!TalkifyRuntime.canEnable || !settings.dropTranscriptionEnabled)
                    }
                }

                Button("Choose Audio or Video…") { chooseTranscriptionFile() }
                    .disabled(!TalkifyRuntime.canEnable || !settings.isEnabled
                        || !settings.dropTranscriptionEnabled || coordinator.isTranscribingFile)

                if coordinator.isTranscribingFile {
                    HStack {
                        ProgressView(value: coordinator.fileTranscriptionProgress ?? 0)
                        Button("Cancel") { coordinator.cancelFileTranscription() }
                            .disabled(!TalkifyRuntime.canEnable)
                    }
                }

                Text("Drop one audio or video file on the Notch while dragging: drop on the left half for the primary language or the right half for the optional second language. You can also choose a file here. The Notch then offers copy, drag-out, or automatic saving.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(isDropTargeted ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.08),
                                in: RoundedRectangle(cornerRadius: 8))
                    .onDrop(of: [UTType.fileURL], isTargeted: $isDropTargeted) { providers in
                        guard settings.dropTranscriptionEnabled, settings.isEnabled,
                              let provider = providers.first else { return false }
                        _ = provider.loadObject(ofClass: URL.self) { url, _ in
                            guard let url else { return }
                            Task { @MainActor in coordinator.transcribeFile(url) }
                        }
                        return true
                    }
                    .disabled(!TalkifyRuntime.canEnable || !settings.isEnabled || !settings.dropTranscriptionEnabled)

                if let status = coordinator.fileTranscriptionStatus {
                    Text(status)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }

            Section("History") {
                Toggle("Save dictation history", isOn: $settings.saveDictationHistory)
                    .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)
                HStack {
                    Text(settings.historyFolderPath ?? "Documents/Talkify")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer()
                    Button("Choose Folder…") { chooseHistoryFolder() }
                }
                Button("Open History Folder") {
                    let folder = settings.resolvedHistoryFolderURL
                    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(folder)
                }
                .disabled(!TalkifyRuntime.canEnable)
                Button("Clear History…", role: .destructive) {
                    isConfirmingHistoryClear = true
                }
                .disabled(!TalkifyRuntime.canEnable)
                if let historyActionError {
                    Text("Couldn't clear history: \(historyActionError)")
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                }
                Text("When enabled, original spoken transcripts are saved as daily text files in Documents/Talkify. If Prompt Shaping changes the inserted text, both versions are preserved.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Prompt Shaping") {
                Toggle("Enable Prompt Shaping", isOn: $settings.promptShapingEnabled)
                    .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)
                if let shapingUnavailabilityReason {
                    Text(shapingUnavailabilityReason)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Picker("Prompt", selection: $settings.selectedShapingPromptID) {
                    ForEach(settings.shapingPrompts) { prompt in
                        Text(prompt.name).tag(prompt.id)
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing || !settings.promptShapingEnabled)
                HStack {
                    Button("Edit Selected Prompt…") {
                        editingPromptID = settings.selectedShapingPromptID
                        isPromptEditorPresented = true
                    }
                    .disabled(!TalkifyRuntime.canEnable
                        || settings.shapingPrompts.first { $0.id == settings.selectedShapingPromptID } == nil)
                    Button("Add Prompt") {
                        let prompt = TalkifyShapingPrompt(
                            id: UUID().uuidString,
                            name: "New Prompt",
                            preInstruction: "",
                            postInstruction: "",
                            exampleInput: "",
                            exampleOutput: ""
                        )
                        settings.shapingPrompts.append(prompt)
                        settings.selectedShapingPromptID = prompt.id
                        editingPromptID = prompt.id
                        isPromptEditorPresented = true
                    }
                    .disabled(!TalkifyRuntime.canEnable)
                    Button("Restore Defaults") {
                        settings.shapingPrompts = TalkifyShapingPrompt.defaults
                        settings.selectedShapingPromptID = TalkifyShapingPrompt.defaults.first?.id ?? ""
                    }
                    .disabled(!TalkifyRuntime.canEnable)
                }
                Text("Shaping runs on the AI provider chosen in Settings under General, AI. With a remote provider, the finished transcript is sent to that server for the rewrite; the on-device model keeps every word on this Mac.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("During dictation, press the Left or Right Arrow key to cycle through saved prompts. The arrow keys are reserved only for the active Prompt Shaping session. If the AI provider is unavailable, a rewrite fails, or a request times out, Talkify inserts the original transcript unchanged.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Insights") {
                TalkifyInsightsSettingsView()
            }

            Section("Read Aloud") {
                if voiceCatalog == nil {
                    Button("Load available voices") {
                        voiceCatalog = TalkifyVoiceCatalog()
                    }
                }
                Picker("Voice", selection: $settings.readAloudVoiceID) {
                    Text("System Default").tag("")
                    if let voiceCatalog {
                        ForEach(voiceCatalog.voices, id: \.identifier) { voice in
                            Text(TalkifyVoiceCatalog.label(for: voice)).tag(voice.identifier)
                        }
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)

                HStack {
                    Button("Manage Voices…") {
                        TalkifyVoiceCatalog.openVoiceDownloadSettings()
                    }
                    Button("Create Personal Voice…") {
                        TalkifyVoiceCatalog.openPersonalVoiceSettings()
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)

                Button("Request Personal Voice Access") {
                    Task {
                        let status = await TalkifyVoiceCatalog.requestPersonalVoiceAccess()
                        personalVoiceStatus = String(describing: status)
                        voiceCatalog?.refresh()
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)
                if let personalVoiceStatus {
                    Text("Personal Voice authorization: \(personalVoiceStatus)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Toggle("Translate selected text to the voice language", isOn: $settings.readAloudTranslates)
                    .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)

                Button(coordinator.isReadAloudSpeaking ? "Stop Read Aloud" : "Read Selected Text") {
                    coordinator.toggleReadAloud()
                }
                .disabled(!TalkifyRuntime.canEnable || !settings.isEnabled || coordinator.isPreparing)
            }

            if !TalkifyAvailability.isSupported || !TalkifyRuntime.isReady {
                Section("System Requirements") {
                    Label {
                        Text(TalkifyAvailability.unavailableMessage)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding(20)
        .background {
            if #available(macOS 26.0, *) {
                VStack(spacing: 0) {
                    TalkifyTranslationDownloadTask(pair: coordinator.translationDownloadPair)
                    TalkifyTranslationDownloadTask(pair: coordinator.liveTranslationDownloadPair)
                }
            }
        }
        .onDisappear {
            soundPreviewTask?.cancel()
            soundPreview.stop()
        }
        .confirmationDialog(
            "Clear dictation history?",
            isPresented: $isConfirmingHistoryClear,
            titleVisibility: .visible
        ) {
            Button("Clear History", role: .destructive) {
                Task {
                    do {
                        try await historyStore.clear(folder: settings.resolvedHistoryFolderURL)
                        historyActionError = nil
                    } catch {
                        historyActionError = error.localizedDescription
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only daily text files created by Talkify in the selected history folder will be deleted. Other files will be left untouched.")
        }
        .sheet(isPresented: $isPromptEditorPresented) {
            if let id = editingPromptID,
               let index = settings.shapingPrompts.firstIndex(where: { $0.id == id }) {
                TalkifyShapingPromptEditorView(
                    prompt: $settings.shapingPrompts[index],
                    onDelete: {
                        settings.shapingPrompts.removeAll { $0.id == id }
                        if settings.selectedShapingPromptID == id {
                            settings.selectedShapingPromptID = settings.shapingPrompts.first?.id ?? ""
                        }
                    }
                )
            }
        }
        .task {
            guard TalkifyRuntime.canEnable else {
                settings.setEnabled(false)
                return
            }
            // Voice enumeration is cheap enough to defer until this page is
            // opened; SpeechTranscriber.supportedLocales is not. Loading the
            // full system speech catalog here initialized the speech runtime
            // and caused a 500+ MB transient footprint even with Talkify off.
        }
        .onChange(of: settings.hudClearsMenuBar) { _, _ in
            NotchService.shared.refreshTalkifyMenuBarAppearance()
        }
        .onChange(of: settings.triggerKey) { _, _ in
            coordinator.updateShortcuts()
        }
        .onChange(of: settings.secondaryTriggerKey) { _, _ in
            coordinator.updateShortcuts()
        }
        .onChange(of: settings.translateTriggerKey) { _, _ in
            coordinator.updateShortcuts()
        }
        .onChange(of: settings.translationTargetLanguageIdentifier) { _, _ in
            coordinator.updateShortcuts()
        }
        .onChange(of: settings.readAloudShortcutKey) { _, _ in
            coordinator.updateShortcuts()
        }
        .onChange(of: settings.translateShortcutKey) { _, _ in
            coordinator.updateShortcuts()
        }
        .onChange(of: settings.dropTranscriptionEnabled) { _, enabled in
            coordinator.updateDropTranscriptionEnabled(enabled)
        }
        .onChange(of: settings.languageIdentifier) { _, _ in
            if settings.isEnabled {
                Task { await coordinator.reloadLanguage() }
            }
        }
        .onChange(of: settings.secondaryLanguageIdentifier) { _, _ in
            if settings.isEnabled {
                Task { await coordinator.reloadLanguage() }
            }
        }

    }

    private var previewSnapshot: TalkifyHUDSnapshot {
        let snapshot = TalkifyHUDSnapshot(
            sessionID: previewSessionID,
            phase: .listening,
            committedText: "Your words appear here as you speak.",
            voiceVisual: settings.voiceVisual,
            waveformStyle: settings.waveformStyle,
            longDraftStyle: settings.longDraftStyle,
            hudPalette: settings.hudPalette,
            hudShowsTranscript: settings.hudShowsTranscript,
            hudScale: settings.hudScale,
            flyingGhostShowsDraft: settings.flyingGhostShowsDraft,
            hudClearsMenuBar: settings.hudClearsMenuBar,
            revealStyle: settings.revealStyle
        )
        return snapshot
    }

    private func chooseHistoryFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        settings.historyFolderPath = url.path(percentEncoded: false)
    }

    private func chooseTranscriptFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        settings.transcriptFolderPath = url.path(percentEncoded: false)
    }

    private func chooseTranscriptionFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = TalkifyMediaFileTypes.openPanelTypes
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Transcribe"
        panel.message = "Choose an audio or video file."
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        coordinator.transcribeFile(url)
    }
}
