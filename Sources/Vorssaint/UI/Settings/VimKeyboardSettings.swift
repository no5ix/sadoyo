// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The page for the Vim-like global keyboard: the hotkey layer's switch, and
/// the separate, off-by-default switch for the HID modifier remap.
///
/// The remap is on its own switch because it permutes the left-hand modifiers
/// for every app on the Mac and lasts until it is cleared; it is never implied
/// by turning the hotkeys on.
struct VimKeyboardSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var service = VimKeyboardService.shared
    @AppStorage(DefaultsKey.vimKeyboardEnabled) private var enabled = false
    @AppStorage(DefaultsKey.vimKeyboardModifierRemapEnabled) private var remapEnabled = false

    private var text: VimKeyboardStrings { FeatureStrings.vimKeyboard(l10n.language) }

    var body: some View {
        Form {
            Section(text.section) {
                Toggle(text.enable, isOn: $enabled)
                    .onChange(of: enabled) { _, value in
                        VimKeyboardService.shared.syncWithPreferences()
                        if value, !permissions.accessibility {
                            permissions.requestAccessibility()
                        }
                    }
                Text(text.footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if enabled, !permissions.accessibility {
                    Text(text.accessibilityPrompt)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section {
                Toggle(text.modifierRemap, isOn: $remapEnabled)
                    .disabled(!enabled)
                    .onChange(of: remapEnabled) { _, _ in
                        VimKeyboardService.shared.syncWithPreferences()
                    }
                Text(text.modifierRemapFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if enabled, remapEnabled, let failure = service.remapFailure {
                    Text(failureText(failure))
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Text(text.escape)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(text.escapeFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .accessibilityElement(children: .contain)
    }

    private func failureText(_ failure: VimKeyboardService.VimRemapFailure) -> String {
        switch failure {
        case .conflict: return text.remapConflict
        case .systemRefused: return text.remapConflict
        }
    }
}
