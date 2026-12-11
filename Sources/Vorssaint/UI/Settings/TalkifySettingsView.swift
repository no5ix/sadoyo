// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Talkify remains discoverable on every supported SADOYO system. On older
/// systems its master switch is disabled and no persisted preference can start
/// a service.
struct TalkifySettingsView: View {
    @ObservedObject private var settings = TalkifySettings.shared
    @ObservedObject private var coordinator = TalkifyCoordinator.shared
    @State private var languages: [TalkifySpeechLanguage] = []
    @State private var voiceCatalog: TalkifyVoiceCatalog?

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

                if coordinator.isPreparing {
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
                Text("Talkify provides on-device dictation. Hold the Fn key to dictate and release it to insert the recognized text.")
            }

            Section("Dictation") {
                Picker("Language", selection: languageSelection) {
                    Text("System Default").tag("")
                    ForEach(languages) { language in
                        Text(language.isInstalled ? language.name : "\(language.name) · Download required").tag(language.locale.identifier)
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

            Section("History") {
                Toggle("Save dictation history", isOn: $settings.saveDictationHistory)
                    .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)
                Button("Open History Folder") {
                    let folder = TalkifyDictationHistoryStore.defaultFolderURL
                    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(folder)
                }
                .disabled(!TalkifyRuntime.canEnable)
                Text("When enabled, original spoken transcripts are saved as daily text files in Documents/Talkify. If Prompt Shaping changes the inserted text, both versions are preserved.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Prompt Shaping") {
                Toggle("Enable Prompt Shaping", isOn: $settings.promptShapingEnabled)
                    .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)
                Picker("Prompt", selection: $settings.selectedShapingPromptID) {
                    ForEach(settings.shapingPrompts) { prompt in
                        Text(prompt.name).tag(prompt.id)
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing || !settings.promptShapingEnabled)
                Text("Prompt Shaping uses Apple's on-device model. If the model is unavailable or a request times out, Talkify inserts the original transcript unchanged.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Read Aloud") {
                Picker("Voice", selection: $settings.readAloudVoiceID) {
                    Text("System Default").tag("")
                    if let voiceCatalog {
                        ForEach(voiceCatalog.voices, id: \.identifier) { voice in
                            Text("\(voice.name) — \(voice.language)").tag(voice.identifier)
                        }
                    }
                }
                .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)

                Button("Manage Voices in System Settings") {
                    TalkifyVoiceCatalog.openVoiceDownloadSettings()
                }
                .disabled(!TalkifyRuntime.canEnable || coordinator.isPreparing)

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
        .task {
            guard TalkifyRuntime.canEnable else {
                settings.setEnabled(false)
                return
            }
            voiceCatalog = TalkifyVoiceCatalog()
            if #available(macOS 26.0, *) {
                languages = await TalkifySpeechLanguageCatalog.available()
            }
        }
        .onChange(of: settings.languageIdentifier) { _, _ in
            if settings.isEnabled {
                Task { await coordinator.reloadLanguage() }
            }
        }
    }
}
