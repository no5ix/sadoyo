// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The page for the X clipboard history: the master switch, the one hotkey that
/// opens the panel, the retention the store cuts at, and the count with its
/// destructive Clear All.
///
/// The panel itself has no place here: it is a window of its own, opened by the
/// hotkey, and a page that shows the user their own copied text in Settings
/// would put that text in a second window nobody thought about. What the page
/// reports is the state and the size of the archive, not its contents.
struct XClipboardSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var service = XClipboardService.shared
    @AppStorage(DefaultsKey.xClipboardEnabled) private var enabled = false
    @AppStorage(DefaultsKey.xClipboardOpenShortcut)
    private var openShortcut = XClipboardSupport.defaultOpenShortcut.storageValue
    @AppStorage(DefaultsKey.xClipboardRetentionDays) private var retentionDays = XClipboardSupport.retentionDays
    @State private var isRecordingShortcut = false
    @State private var shortcutError: String?
    @State private var confirmingClearAll = false

    private var text: XClipboardStrings { FeatureStrings.xClipboard(l10n.language) }

    var body: some View {
        Form {
            Section(text.title) {
                Text(text.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle(text.enable, isOn: $enabled)
                    .onChange(of: enabled) { _, value in
                        XClipboardService.shared.syncWithPreferences()
                        // Accessibility is asked for on the way in, because the
                        // first thing the feature is asked to do is paste, and a
                        // refusal after the panel is open explains itself badly.
                        if value, !permissions.accessibility {
                            permissions.requestAccessibility()
                        }
                    }
                Text(text.footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(enabled ? text.runningFooter : text.offFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if enabled, !permissions.accessibility {
                    Text(text.accessibility)
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Button(text.openAccessibility) {
                        permissions.requestAccessibility()
                    }
                }
            }

            Section(text.hotkeyTitle) {
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    ShortcutRecorderButton(shortcut: shortcut,
                                           isEnabled: enabled,
                                           waitingTitle: l10n.s.shortcutPressKeys,
                                           recordingChanged: { recording in
                                               isRecordingShortcut = recording
                                               if recording { shortcutError = nil }
                                           },
                                           invalidAction: {
                                               shortcutError = l10n.s.shortcutInvalid
                                           },
                                           captureAction: { captured in
                                               openShortcut = captured.storageValue
                                               shortcutError = nil
                                               XClipboardService.shared.syncWithPreferences()
                                           })
                        .frame(width: 140)
                        .disabled(!enabled)
                }
                Text(isRecordingShortcut ? l10n.s.shortcutPressKeys : text.hotkeyFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let shortcutError {
                    Text(shortcutError)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                if enabled, service.shortcutRegistrationFailed {
                    Text(String(format: l10n.s.shortcutConflictFormat, "macOS"))
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            .disabled(!enabled)

            Section(text.retentionTitle) {
                Picker(text.retentionTitle, selection: $retentionDays) {
                    ForEach(XClipboardSupport.allowedRetentionDays, id: \.self) { days in
                        Text("\(days)").tag(days)
                    }
                }
                .disabled(!enabled)
                Text(text.retentionFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(text.storageFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !service.isStoreAvailable {
                    Text(text.storeNotice)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section {
                Text(String(format: text.countLabel, service.storedCount))
                    .font(.body.monospacedDigit())
                Button(text.clearAll, role: .destructive) {
                    confirmingClearAll = true
                }
                .disabled(!service.isStoreAvailable || service.storedCount == 0)
                Text(text.clearAllConfirm)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(!enabled)
        }
        .formStyle(.grouped)
        .accessibilityElement(children: .contain)
        .confirmationDialog(text.clearAllConfirm,
                            isPresented: $confirmingClearAll,
                            titleVisibility: .visible) {
            Button(text.clearAll, role: .destructive) {
                XClipboardService.shared.clearStoredHistory()
            }
            Button(l10n.s.uninstallerCancel, role: .cancel) { }
        }
    }

    /// A stored value that is not a shortcut at all falls back to the default,
    /// so the field always shows what the hotkey is.
    private var shortcut: GlobalShortcut {
        GlobalShortcut(storageValue: openShortcut) ?? XClipboardSupport.defaultOpenShortcut
    }
}
