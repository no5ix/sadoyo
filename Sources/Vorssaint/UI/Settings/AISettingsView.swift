// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import SwiftUI

/// General's AI card: the one configuration surface of the shared engine.
/// The provider, the endpoint, the Keychain-backed key and the web-site list
/// are set here. The prompt library stays editable in the Clipboard pane,
/// because the floating toolbar and the Ctrl+V replacement share it, and the
/// toolbar's own quick-switch lives in the toolbar itself.
struct AISettingsView: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var engine = AIEngine.shared
    @ObservedObject private var talkify = TalkifySettings.shared
    @State private var typedKey = ""
    @State private var keyIsSet = false
    @State private var editingWebProviderID: String?
    @State private var isWebEditorPresented = false

    private var text: AISettingsStrings { FeatureStrings.aiSettings(l10n.language) }

    var body: some View {
        SettingsCard(title: text.cardTitle) {
            SettingsRow(symbol: "sparkles", title: text.enableTitle, caption: text.enableCaption) {
                // Bound to the engine itself: the kill-switch must stop live
                // toolbar, picker and shaping requests now, not at the next
                // launch. The engine's didSet persists the AppStorage key.
                Toggle(text.enableTitle, isOn: Binding(
                    get: { engine.enabled },
                    set: { engine.enabled = $0 }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
            }
            SettingsMenuRow(symbol: "network", title: text.providerTitle,
                            selection: providerSelection) {
                Text(text.providerOnDevice).tag(ProviderSelection.engine(.onDevice))
                Text(text.providerServer).tag(ProviderSelection.engine(.customEndpoint))
                ForEach(engine.webProviders) { site in
                    Text("\(site.icon) \(site.name)").tag(ProviderSelection.web(site.id))
                }
            }
            providerStatus
            if engine.providerKind != .web {
                serverRows
            }
            Divider()
            webSitesBlock
            Divider()
            consumerRows
        }
        .settingsSectionAnchor(.aiConfiguration, cornerRadius: 16)
        .onAppear { keyIsSet = !engine.apiKey.isEmpty }
        .sheet(isPresented: $isWebEditorPresented) {
            if let id = editingWebProviderID,
               let index = engine.webProviders.firstIndex(where: { $0.id == id }) {
                AIWebProviderEditorView(
                    provider: Binding(
                        get: { engine.webProviders[index] },
                        set: { engine.updateWebProvider($0) }
                    ),
                    onDelete: { engine.removeWebProvider(id: id) }
                )
            }
        }
    }

    /// The provider picker's selection folds the engine's two axes (an
    /// answering kind, or a web site by id) into one menu choice.
    private enum ProviderSelection: Hashable {
        case engine(AIEngineKind)
        case web(String)
    }

    private var providerSelection: Binding<ProviderSelection> {
        Binding(
            get: {
                engine.providerKind == .web
                    ? .web(engine.selectedWebProviderID)
                    : .engine(engine.providerKind)
            },
            set: { choice in
                switch choice {
                case .engine(let kind): engine.selectEngine(kind)
                case .web(let id): engine.selectWebProvider(id: id)
                }
            }
        )
    }

    /// One sentence on why the selected provider cannot answer right now,
    /// in the warning caption style Prompt Shaping uses beside its toggle.
    @ViewBuilder
    private var providerStatus: some View {
        if let reason = engine.providerUnavailabilityReason() {
            Text(reason)
                .font(.footnote)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, settingsRowTextInset)
        }
    }

    @ViewBuilder
    private var serverRows: some View {
        SettingsRow(symbol: "link", title: text.serverURLTitle) {
            TextField(text.serverURLPrompt, text: $engine.baseURL)
                .textFieldStyle(.roundedBorder)
                .frame(width: 220)
                .accessibilityLabel(text.serverURLTitle)
        }
        SettingsRow(symbol: "cpu", title: text.modelTitle) {
            TextField(text.modelPrompt, text: $engine.model)
                .textFieldStyle(.roundedBorder)
                .frame(width: 220)
                .accessibilityLabel(text.modelTitle)
        }
        SettingsRow(symbol: "key", title: text.apiKeyTitle,
                    caption: keyIsSet ? text.apiKeySet : text.apiKeyHint) {
            HStack(spacing: 6) {
                // A typed key is written to the Keychain and the field is
                // emptied: the field's job is to take a key in, not show one.
                SecureField("sk-…", text: $typedKey) { commitKey() }
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 150)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel(text.apiKeyTitle)
                if keyIsSet {
                    Button(text.apiKeyClear) { clearKey() }
                }
            }
        }
        Text(text.serverPrivacyCaption)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func commitKey() {
        let typed = typedKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        engine.apiKey = typed
        typedKey = ""
        keyIsSet = true
    }

    private func clearKey() {
        engine.apiKey = ""
        typedKey = ""
        keyIsSet = false
    }

    @ViewBuilder
    private var webSitesBlock: some View {
        SettingsRow(symbol: "globe", title: text.webTitle, caption: text.webCaption) {
            Menu(text.webAddTitle) {
                Button(text.webAddChatGPT) { addPreset(id: "chatgpt") }
                Button(text.webAddGemini) { addPreset(id: "gemini") }
                Divider()
                Button(text.webAddBlank) {
                    engine.addWebProvider(AIWebProvider(
                        id: "site-\(UUID().uuidString.prefix(8))",
                        name: text.webAddBlank, icon: "🌐", url: ""))
                }
            }
        }
        ForEach(engine.webProviders) { site in
            Button {
                editingWebProviderID = site.id
                isWebEditorPresented = true
            } label: {
                HStack(spacing: 10) {
                    Text(site.icon)
                    Text(site.name)
                    Spacer(minLength: 12)
                    Text(site.url)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(text.webEdit)
                        .font(.caption)
                        .foregroundStyle(Color.accentColor)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, settingsRowTextInset)
        }
    }

    private func addPreset(id: String) {
        guard let preset = AIWebProvider.presets.first(where: { $0.id == id }) else { return }
        engine.addWebProvider(preset)
    }

    @ViewBuilder
    private var consumerRows: some View {
        SettingsRow(symbol: "text.quote", title: text.consumerToolbarTitle) {
            HStack(spacing: 8) {
                Text("\(engine.selectionPrompts.count)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Button(text.consumerOpenButton) {
                    SettingsRouter.shared.request(
                        FeatureSettingsDestination(.clipboard, sectionAnchor: .aiSelectionPrompts))
                }
            }
        }
        SettingsRow(symbol: "mic", title: text.consumerDictationTitle) {
            HStack(spacing: 8) {
                Text(shapingPromptName)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Button(text.consumerOpenButton) {
                    SettingsRouter.shared.request(FeatureSettingsDestination(.talkify))
                }
            }
        }
    }

    /// The shaping prompt Talkify has selected today, read from its own
    /// settings; General shows it, the Talkify page edits it.
    private var shapingPromptName: String {
        talkify.shapingPrompts.first { $0.id == talkify.selectedShapingPromptID }?.name
            ?? talkify.shapingPrompts.first?.name ?? ""
    }
}

/// Editor sheet for one browser AI site: the name, icon, address and fill
/// delay the engine's generic site fill runs with. Delete removes the site
/// from the list; the engine keeps its selection on a live site.
struct AIWebProviderEditorView: View {
    @Binding var provider: AIWebProvider
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var l10n = L10n.shared

    private var text: AISettingsStrings { FeatureStrings.aiSettings(l10n.language) }

    var body: some View {
        Form {
            Section(text.webTitle) {
                TextField(text.nameField, text: $provider.name)
                TextField(text.iconField, text: $provider.icon)
                TextField(text.webURLField, text: $provider.url)
                Stepper(value: $provider.fillDelaySeconds, in: 1...30, step: 1) {
                    HStack {
                        Text(text.webDelayField)
                        Spacer()
                        Text("\(Int(provider.fillDelaySeconds))")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                Text(text.webCaption)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section {
                HStack {
                    Button(text.webDelete, role: .destructive) {
                        onDelete()
                        dismiss()
                    }
                    Spacer()
                    Button(text.done) { dismiss() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 460, minHeight: 340)
        .padding(12)
    }
}
