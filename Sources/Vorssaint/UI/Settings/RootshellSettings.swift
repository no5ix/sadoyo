// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI
import RootshellKit

/// The Rootshell Terminal settings page: the switch that boots the vendored
/// Ghostty engine inside Sadoyo, the button that opens a terminal window, and
/// a compact configuration section (font, size, theme, scrollback, shell)
/// whose choices Sadoyo writes into the engine's ghostty-format config file.
/// Everything deeper (450+ themes, keybinds, splits, tabs, inspector) is
/// rootshell's own behavior inside the terminal window itself.
struct RootshellSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = RootshellService.shared

    @AppStorage(DefaultsKey.rootshellEnabled) private var enabled = false
    @AppStorage(DefaultsKey.rootshellFontFamily) private var fontFamily = ""
    @AppStorage(DefaultsKey.rootshellFontSize) private var fontSize = 13
    @AppStorage(DefaultsKey.rootshellTheme) private var theme = ""
    @AppStorage(DefaultsKey.rootshellScrollback) private var scrollback = 10000
    @AppStorage(DefaultsKey.rootshellShell) private var shell = ""

    var body: some View {
        Form {
            masterSection
            if enabled, service.isRunning {
                configurationSection
            }
        }
        .formStyle(.grouped)
        .navigationTitle(text.title)
    }

    private var text: RootshellFeatureStrings { FeatureStrings.rootshell(l10n.language) }

    // MARK: - Master

    @ViewBuilder private var masterSection: some View {
        Section(text.title) {
            Toggle(text.toggleName, isOn: $enabled)
                .onChange(of: enabled) { _, _ in RootshellService.shared.syncWithPreferences() }
            Text(text.caption).font(.caption).foregroundStyle(.secondary)
            statusLine
        }
    }

    @ViewBuilder private var statusLine: some View {
        if enabled, service.isRunning {
            Label(text.runningNow, systemImage: "terminal")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button(text.openTerminal) { service.openTerminal() }
                .controlSize(.small)
        } else if enabled {
            Label(text.notRunning, systemImage: "pause.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Configuration

    @ViewBuilder private var configurationSection: some View {
        Section(text.configurationHeading) {
            TextField(text.fontLabel, text: $fontFamily)
                .onChange(of: fontFamily) { _, _ in service.applyConfigurationChanges() }
                .textFieldStyle(.roundedBorder)
            HStack {
                Text(text.fontSizeLabel)
                Slider(value: Binding(get: { Double(fontSize) }, set: { fontSize = Int($0) }), in: 8...32, step: 1)
                Text("\(fontSize)")
                    .font(.body.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .onChange(of: fontSize) { _, _ in service.applyConfigurationChanges() }
            TextField(text.themeLabel, text: $theme)
                .onChange(of: theme) { _, _ in service.applyConfigurationChanges() }
                .textFieldStyle(.roundedBorder)
            Stepper(text.scrollbackLabel, value: $scrollback, in: 0...1_000_000, step: 1000)
                .onChange(of: scrollback) { _, _ in service.applyConfigurationChanges() }
            TextField(text.shellLabel, text: $shell)
                .onChange(of: shell) { _, _ in service.applyConfigurationChanges() }
                .textFieldStyle(.roundedBorder)
            Text(text.applyNote).font(.caption).foregroundStyle(.secondary)
            Text(text.engineNote).font(.caption).foregroundStyle(.secondary)
        }
    }
}
