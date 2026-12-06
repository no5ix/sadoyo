// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The page for the Vim-like global keyboard: the master switch, the modifier
/// remap with its escape hatch, and one recorder per action.
///
/// The original bound its combinations in stone. They are kept as defaults, and
/// every one of them is recorded here, because a global hotkey table that cannot
/// be edited takes keys from other applications and leaves the user reading a
/// manual to find out which.
///
/// The actions are labelled with the keystroke they emit (`⌥←`, `⌘Z`, `&`),
/// not with a translated name: a keycap is the same in every language, and the
/// keystroke is the thing the row is about.
struct VimKeyboardSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var service = VimKeyboardService.shared
    @AppStorage(DefaultsKey.vimKeyboardEnabled) private var enabled = false
    @AppStorage(DefaultsKey.vimKeyboardModifierRemapEnabled) private var remapEnabled = false
    @State private var shortcuts: [VimKeyboardAction: GlobalShortcut] = VimKeyboardSupport.shortcuts()
    @State private var recording: VimKeyboardAction?

    private var text: VimKeyboardStrings { FeatureStrings.vimKeyboard(l10n.language) }
    private var assignments: [VimKeyboardSupport.ShortcutAssignment] {
        VimKeyboardSupport.assignments(shortcuts)
    }

    var body: some View {
        Form {
            Section(text.title) {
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
                    Text(text.accessibility)
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Button(text.openAccessibility) {
                        permissions.requestAccessibility()
                    }
                }
                Text(enabled ? text.runningFooter : text.offFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if service.isPausedForSecureInput {
                    Text(text.secureInputFooter)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            // The remap is the part of the original that changes the keyboard
            // for every application, so it is a switch of its own, beside the
            // keystrokes, with the escape hatch named on screen: a keyboard
            // whose keys moved with no way back is the one support call that
            // cannot be answered by quitting the app.
            Section(text.modifierRemapTitle) {
                Toggle(text.modifierRemapEnable, isOn: $remapEnabled)
                    .onChange(of: remapEnabled) { _, _ in
                        VimKeyboardService.shared.syncWithPreferences()
                    }
                Text(text.modifierRemapFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(text.escapeFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let failure = service.mappingFailure {
                    Text(mappingFailureText(failure))
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            ForEach(VimKeyboardCategory.allCases, id: \.self) { category in
                Section(categoryTitle(category)) {
                    ForEach(VimKeyboardSupport.bindings.filter { $0.category == category }) { binding in
                        row(binding)
                    }
                }
                .disabled(!enabled)
            }

            Section {
                Button(text.resetAllAction) {
                    resetAll()
                }
            }
        }
        .formStyle(.grouped)
        .accessibilityElement(children: .contain)
        .onAppear { shortcuts = VimKeyboardSupport.shortcuts() }
    }

    // MARK: - Rows

    private func categoryTitle(_ category: VimKeyboardCategory) -> String {
        switch category {
        case .navigation: return text.categoryNavigation
        case .selection: return text.categorySelection
        case .deletion: return text.categoryDeletion
        case .lineMotion: return text.categoryLineMotion
        case .characters: return text.categoryCharacters
        case .system: return text.categorySystem
        }
    }

    private func row(_ binding: VimKeyboardBinding) -> some View {
        let shortcut = shortcuts[binding.action] ?? binding.defaultShortcut
        let conflict = assignments.first { $0.action == binding.action }?.reason
        // macOS refused this row's registration: the combination is fine on this
        // page, and another application holds the key. Without this line the row
        // is a key that fires into nothing.
        let refused = !enabled ? false : service.refusedActions.contains(binding.action)

        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                // The keycap notation is the action's name. It reads the same
                // in every language, which is the point of a keycap.
                Text(binding.emits)
                    .font(.system(.body, design: .monospaced))
                if let conflict {
                    Text(conflictText(conflict))
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else if refused {
                    Text(text.refusedFooter)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 12)
            ShortcutRecorderButton(
                shortcut: shortcut,
                isEnabled: enabled,
                waitingTitle: text.shortcutColumn,
                recordingChanged: { recording = $0 ? binding.action : nil },
                invalidAction: { },
                captureAction: { captured in
                    shortcuts[binding.action] = captured
                    UserDefaults.standard.set(captured.storageValue,
                                              forKey: VimKeyboardSupport.storageKey(binding.action))
                    VimKeyboardService.shared.syncWithPreferences()
                })
                .frame(width: 140)
            Button {
                reset(binding.action)
            } label: {
                Image(systemName: "arrow.counterclockwise")
            }
            .buttonStyle(.borderless)
            .help(text.resetAction)
            .accessibilityLabel(text.resetAction)
        }
    }

    private func mappingFailureText(_ failure: VimKeyboardMappingFailure) -> String {
        switch failure {
        case .foreignMapping: return text.mappingForeign
        case .systemRefused: return text.mappingRefused
        }
    }

    private func conflictText(_ conflict: VimKeyboardSupport.VimKeyboardConflict) -> String {
        switch conflict {
        case .needsModifier: return text.unusableFooter
        case .reserved: return text.reservedFooter
        case .action: return text.conflictsFooter
        }
    }

    /// One row back to the combination it ships with.
    private func reset(_ action: VimKeyboardAction) {
        guard let binding = VimKeyboardSupport.binding(for: action) else { return }
        shortcuts[action] = binding.defaultShortcut
        UserDefaults.standard.set(binding.defaultShortcut.storageValue,
                                  forKey: VimKeyboardSupport.storageKey(action))
        VimKeyboardService.shared.syncWithPreferences()
    }

    private func resetAll() {
        for binding in VimKeyboardSupport.bindings {
            shortcuts[binding.action] = binding.defaultShortcut
            UserDefaults.standard.set(binding.defaultShortcut.storageValue,
                                      forKey: VimKeyboardSupport.storageKey(binding.action))
        }
        VimKeyboardService.shared.syncWithPreferences()
    }
}
