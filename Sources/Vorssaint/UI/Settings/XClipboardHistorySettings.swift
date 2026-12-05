// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The page for X Clipboard History: the switch, what it keeps, and the shortcut
/// that opens its window.
///
/// It is a page of its own, not a section beside the clipboard history this app
/// already ships, because the two are deliberately separate: this one keeps its
/// own week of text and images, in its own store, and never reads or writes the
/// other one's.
struct XClipboardHistorySettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var service = XClipboardHistoryService.shared
    @AppStorage(DefaultsKey.xClipboardHistoryEnabled) private var enabled = false

    private var text: XClipboardHistoryStrings { FeatureStrings.xClipboardHistory(l10n.language) }

    var body: some View {
        Form {
            Section(text.section) {
                Toggle(text.enable, isOn: $enabled)
                    .onChange(of: enabled) { _, value in
                        XClipboardHistoryService.shared.syncWithPreferences()
                        if value, !permissions.accessibility {
                            permissions.requestAccessibility()
                        }
                    }
                Text(text.footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(text.hotkeyCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .accessibilityElement(children: .contain)
    }
}
