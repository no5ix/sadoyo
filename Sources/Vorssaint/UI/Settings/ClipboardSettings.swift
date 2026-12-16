// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct ClipboardSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var history = ClipboardHistoryService.shared
    @ObservedObject private var suxHistory = SuxClipboardHistoryService.shared
    @ObservedObject private var pastePlain = PastePlainService.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var aiEngine = AIEngine.shared
    @State private var selectedAIPromptID = ""
    @State private var editingAIPromptID: String?
    @State private var isAIPromptEditorPresented = false
    @AppStorage(DefaultsKey.pastePlainEnabled) private var pastePlainEnabled = false
    @AppStorage(DefaultsKey.clipboardHistoryEnabled) private var enabled = false
    @AppStorage(DefaultsKey.selectionToolbarEnabled) private var selectionToolbarEnabled = true
    @AppStorage(DefaultsKey.clipboardHistoryLimit) private var limit = 50
    @AppStorage(DefaultsKey.clipboardHistoryRetentionDays) private var retentionDays = 0
    @AppStorage(DefaultsKey.clipboardHistoryFilterSensitiveText) private var skipSensitive = false
    @AppStorage(DefaultsKey.clipboardHistoryIncludeImagesFiles) private var includeImagesFiles = true
    @AppStorage(DefaultsKey.clipboardHistoryShortcutEnabled) private var shortcutEnabled = true
    @AppStorage(DefaultsKey.clipboardHistoryMenuBarPreview) private var menuBarPreview = false
    @AppStorage(DefaultsKey.clipboardHistoryMenuBarPreviewLength)
    private var menuBarPreviewLength = Defaults.defaultClipboardMenuBarPreviewLength
    @AppStorage(DefaultsKey.panelUtilityClipboard) private var showInPanel = true
    @AppStorage(DefaultsKey.finderPasteImageAsFile) private var pasteImageAsFile = false
    @AppStorage(DefaultsKey.clipboardAutoClearOnDelay) private var autoClearOnDelay = false
    @AppStorage(DefaultsKey.clipboardAutoClearDelay)
    private var autoClearDelay = Defaults.defaultClipboardAutoClearDelay
    @AppStorage(DefaultsKey.clipboardAutoClearOnSleep) private var autoClearOnSleep = false
    @AppStorage(DefaultsKey.clipboardAutoClearOnDisplaySleep) private var autoClearOnDisplaySleep = false
    @AppStorage(DefaultsKey.clipboardAutoClearOnScreenLock) private var autoClearOnScreenLock = false

    private var text: ClipboardFeatureStrings {
        FeatureStrings.clipboard(l10n.language)
    }

    private var aiText: AISettingsStrings {
        FeatureStrings.aiSettings(l10n.language)
    }

    var body: some View {
        Form {
            if AppFeature.clipboardHistory.isAvailable {
                Section {
                    Toggle(text.enable, isOn: $enabled)
                        .onChange(of: enabled) { _, _ in
                            FeatureRuntime.shared.sync([.clipboardHistory])
                        }
                    Text(text.caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(text.localNote)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    if enabled, history.isRunning {
                        Label(text.active, systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
                .settingsFormSectionAnchor(.clipboardHistory)

                clipboardShortcutSection
                clipboardMenuBarPreviewSection

                Section {
                    Toggle("Floating text-selection toolbar", isOn: $selectionToolbarEnabled)
                        .onChange(of: selectionToolbarEnabled) { _, _ in
                            SelectionToolbarService.shared.syncWithPreferences()
                        }
                    Text("Show the compact selection trigger after a mouse drag. Hover to expand it into copy, cut, AI, and web-search actions.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if selectionToolbarEnabled, !permissions.accessibility {
                        PermissionRow(kind: .accessibility)
                    }
                } header: {
                    Text("Selection Toolbar")
                }

                // The engine's prompt library, editable here because the
                // floating toolbar's AI group and the Ctrl+V replacement
                // picker share it; the provider itself is configured in
                // General's AI card.
                Section {
                    Picker(aiText.promptPickerLabel, selection: Binding(
                        get: { selectedAIPromptID },
                        set: { selectedAIPromptID = $0 }
                    )) {
                        ForEach(aiEngine.selectionPrompts) { prompt in
                            Text("\(prompt.icon) \(prompt.name)").tag(prompt.id)
                        }
                    }
                    .disabled(aiEngine.selectionPrompts.isEmpty)
                    HStack {
                        Button(aiText.promptsEditButton) {
                            editingAIPromptID = selectedAIPromptID
                            isAIPromptEditorPresented = true
                        }
                        .disabled(aiEngine.selectionPrompts.first { $0.id == selectedAIPromptID } == nil)
                        Button(aiText.promptsAddButton) {
                            let prompt = aiEngine.addSelectionPrompt()
                            selectedAIPromptID = prompt.id
                            editingAIPromptID = prompt.id
                            isAIPromptEditorPresented = true
                        }
                        Button(aiText.promptsRestoreButton) {
                            aiEngine.restoreDefaultSelectionPrompts()
                        }
                    }
                    Text(aiText.promptsCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } header: {
                    Text(aiText.promptsTitle)
                }
                .settingsFormSectionAnchor(.aiSelectionPrompts)

                Section {
                    Toggle(text.includeImagesFiles, isOn: $includeImagesFiles)
                        .disabled(!enabled)
                    Text(text.includeImagesFilesCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Toggle(text.skipSensitive, isOn: $skipSensitive)
                        .disabled(!enabled)
                    Text(text.skipSensitiveCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ClipboardIgnoredAppsList()
                        .disabled(!enabled)
                    Text("Sux history keeps the last 7 days of items. Pinned entries are retained until unpinned.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // Its own section because it is the one setting here that keeps
                // working with capture off: the panel entry stays, saying so,
                // and still opens the saved items. Sitting among the disabled
                // rows it read as one that had been missed.
                Section {
                    Toggle(text.showInPanel, isOn: $showInPanel)
                }

                clipboardAutoClearSection
            }

            if AppFeature.finderCutPaste.isAvailable {
                Section {
                    Toggle(text.pasteImageAsFile, isOn: $pasteImageAsFile)
                        .onChange(of: pasteImageAsFile) { _, _ in
                            FinderCutPaste.shared.syncWithPreferences()
                        }
                    Text(text.pasteImageAsFileCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if pasteImageAsFile, !permissions.accessibility {
                        PermissionRow(kind: .accessibility)
                    }
                }
            }

            if AppFeature.pastePlain.isAvailable {
                Section {
                    Toggle(l10n.s.pastePlainName, isOn: $pastePlainEnabled)
                        .onChange(of: pastePlainEnabled) { _, _ in
                            PastePlainService.shared.syncWithPreferences()
                        }
                    Text(l10n.s.pastePlainCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ShortcutPreferenceRow(role: .pastePlain,
                                          isEnabled: pastePlainEnabled) {
                        PastePlainService.shared.syncWithPreferences()
                    }
                    if pastePlainEnabled, pastePlain.shortcutRegistrationFailed {
                        Text(l10n.s.shortcutUnavailable)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    if pastePlainEnabled, !permissions.accessibility {
                        PermissionRow(kind: .accessibility)
                    }
                } header: {
                    Text(l10n.s.pastePlainName)
                }
                .settingsFormSectionAnchor(.pastePlain)
            }

            if AppFeature.clipboardHistory.isAvailable {
                clipboardStatsSection
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $isAIPromptEditorPresented) {
            if let id = editingAIPromptID,
               let index = aiEngine.selectionPrompts.firstIndex(where: { $0.id == id }) {
                AISelectionPromptEditorView(
                    prompt: Binding(
                        get: { aiEngine.selectionPrompts[index] },
                        set: { aiEngine.updateSelectionPrompt($0) }
                    ),
                    onDelete: {
                        aiEngine.removeSelectionPrompt(id: id)
                        if selectedAIPromptID == id {
                            selectedAIPromptID = aiEngine.selectionPrompts.first?.id ?? ""
                        }
                    }
                )
            }
        }
        .onAppear {
            if aiEngine.selectionPrompts.first(where: { $0.id == selectedAIPromptID }) == nil {
                selectedAIPromptID = aiEngine.selectionPrompts.first?.id ?? ""
            }
        }
        .onAppear {
            limit = Defaults.sanitizedClipboardHistoryLimit(limit)
            retentionDays = Defaults.sanitizedClipboardHistoryRetentionDays(retentionDays)
            autoClearDelay = Defaults.sanitizedClipboardAutoClearDelay(autoClearDelay)
            menuBarPreviewLength = Defaults.sanitizedClipboardMenuBarPreviewLength(menuBarPreviewLength)
        }
        .onChange(of: limit) { _, value in
            let sanitized = Defaults.sanitizedClipboardHistoryLimit(value)
            if sanitized != value { limit = sanitized }
            ClipboardHistoryService.shared.trimToLimit()
        }
        .onChange(of: retentionDays) { _, value in
            let sanitized = Defaults.sanitizedClipboardHistoryRetentionDays(value)
            if sanitized != value { retentionDays = sanitized }
            ClipboardHistoryService.shared.trimToLimit()
        }
        // No syncWithPreferences() here, unlike the auto-clear toggles: the
        // running poll reads this value from UserDefaults on every tick, so a
        // new delay takes effect on the next one. Syncing would just tear the
        // timer down and restart the wait.
        .onChange(of: autoClearDelay) { _, value in
            let sanitized = Defaults.sanitizedClipboardAutoClearDelay(value)
            if sanitized != value { autoClearDelay = sanitized }
        }
        .onChange(of: menuBarPreviewLength) { _, value in
            let sanitized = Defaults.sanitizedClipboardMenuBarPreviewLength(value)
            if sanitized != value { menuBarPreviewLength = sanitized }
        }
    }

    @ViewBuilder
    private var clipboardShortcutSection: some View {
        Section(text.shortcut) {
            Toggle(text.shortcut, isOn: $shortcutEnabled)
                .onChange(of: shortcutEnabled) { _, _ in
                    ClipboardHistoryService.shared.syncHotkey()
                }
                .disabled(!enabled)
            ShortcutPreferenceRow(role: .clipboard,
                                  isEnabled: enabled && shortcutEnabled,
                                  additionalConflict: WindowLayoutService.shared.shortcutConflictTitle) {
                ClipboardHistoryService.shared.syncHotkey()
            }
            if enabled, shortcutEnabled, history.shortcutRegistrationFailed {
                Text(l10n.s.shortcutUnavailable)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Text(text.shortcutCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
            Button {
                ClipboardHistoryService.shared.showHistoryWindow()
            } label: {
                Label(text.shortcut, systemImage: "doc.on.clipboard")
            }
        }
    }

    @ViewBuilder
    private var clipboardMenuBarPreviewSection: some View {
        Section {
            Toggle(text.menuBarPreview, isOn: $menuBarPreview)
                .disabled(!enabled)
            HStack {
                Text(text.menuBarPreviewLength)
                Spacer()
                TextField("", value: $menuBarPreviewLength, formatter: Self.menuBarPreviewLengthFormatter)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 50)
                    .multilineTextAlignment(.trailing)
                Text(text.menuBarPreviewLengthSuffix)
                    .foregroundStyle(.secondary)
            }
            .disabled(!enabled || !menuBarPreview)
            Text(text.menuBarPreviewCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private static let menuBarPreviewLengthFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .none
        formatter.minimum = NSNumber(value: Defaults.allowedClipboardMenuBarPreviewLengthRange.lowerBound)
        formatter.maximum = NSNumber(value: Defaults.allowedClipboardMenuBarPreviewLengthRange.upperBound)
        formatter.usesGroupingSeparator = false
        return formatter
    }()

    // Never disabled by the capture toggle, unlike the sections above it:
    // emptying the pasteboard is a security setting in its own right, and
    // someone who keeps no history is exactly who reaches for it.
    @ViewBuilder
    private var clipboardAutoClearSection: some View {
        Section {
            HStack {
                Toggle(text.autoClearEnable, isOn: $autoClearOnDelay)
                    .onChange(of: autoClearOnDelay) { _, _ in
                        ClipboardAutoClearService.shared.syncWithPreferences()
                    }
                TextField("", value: $autoClearDelay, formatter: Self.delayFieldFormatter)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 60)
                    .disabled(!autoClearOnDelay)
                Text(text.autoClearSecondsSuffix)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Toggle(text.autoClearOnSleep, isOn: $autoClearOnSleep)
                .onChange(of: autoClearOnSleep) { _, _ in
                    ClipboardAutoClearService.shared.syncWithPreferences()
                }
            Toggle(text.autoClearOnDisplaySleep, isOn: $autoClearOnDisplaySleep)
                .onChange(of: autoClearOnDisplaySleep) { _, _ in
                    ClipboardAutoClearService.shared.syncWithPreferences()
                }
            Toggle(text.autoClearOnScreenLock, isOn: $autoClearOnScreenLock)
                .onChange(of: autoClearOnScreenLock) { _, _ in
                    ClipboardAutoClearService.shared.syncWithPreferences()
                }
            Text(text.autoClearCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private static let delayFieldFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .none
        formatter.minimum = NSNumber(value: Defaults.allowedClipboardAutoClearDelayRange.lowerBound)
        formatter.maximum = NSNumber(value: Defaults.allowedClipboardAutoClearDelayRange.upperBound)
        formatter.usesGroupingSeparator = false
        return formatter
    }()

    private var clipboardStatsSection: some View {
        Section {
            HStack {
                Text("\(suxHistory.pinnedCount)")
                Text(text.pinned).foregroundStyle(.secondary)
                Text("·").foregroundStyle(.tertiary)
                Text("\(suxHistory.itemCount)")
                Text(text.recent).foregroundStyle(.secondary)
                Spacer()
            }
        }
    }
}
