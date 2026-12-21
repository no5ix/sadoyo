// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The OpenGestures settings page: the switch that boots the vendored
/// OpenGestures engine inside Sadoyo, the permission it needs, and the
/// engine's own configuration (OpenGestures' full settings window content:
/// gesture categories, editor, general, permissions, about) embedded below.
/// The engine keeps its storage in OpenGestures' own config file
/// (`$XDG_CONFIG_HOME/opengestures/config.json`), so changes apply on write,
/// exactly as they do in the standalone OpenGestures app.
struct OpenGesturesSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = OpenGesturesService.shared
    @ObservedObject private var permissions = Permissions.shared

    @AppStorage(DefaultsKey.openGesturesEnabled) private var enabled = false

    var body: some View {
        Form {
            masterSection
            if enabled {
                configurationSection
            }
        }
        .formStyle(.grouped)
        .navigationTitle(text.title)
    }

    private var text: OpenGesturesFeatureStrings { FeatureStrings.openGestures(l10n.language) }

    private var accessibilityReady: Bool {
        permissions.accessibility
    }

    // MARK: - Master + permissions

    @ViewBuilder private var masterSection: some View {
        Section(text.title) {
            Toggle(text.toggleName, isOn: $enabled)
                .onChange(of: enabled) { _, _ in OpenGesturesService.shared.syncWithPreferences() }
            Text(text.caption).font(.caption).foregroundStyle(.secondary)
            statusLine
        }
        if enabled {
            Section(text.permissionsHeading) {
                if !accessibilityReady {
                    Text(text.needsPermissions).font(.caption).foregroundStyle(.secondary)
                }
                PermissionRow(kind: .accessibility)
            }
        }
    }

    @ViewBuilder private var statusLine: some View {
        if enabled, service.isRunning, accessibilityReady {
            Label(text.runningNow, systemImage: "hand.draw")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else if enabled {
            Label(text.notRunning, systemImage: "pause.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Embedded OpenGestures configuration

    @ViewBuilder private var configurationSection: some View {
        Section(text.configurationHeading) {
            Text(text.embeddedNote).font(.caption).foregroundStyle(.secondary)
            OpenGesturesSettingsHost()
        }
    }
}

/// Hosts OpenGestures' own `SettingsRoot` (the full window content of the
/// standalone app: its sidebar of gesture categories and panes, the gesture
/// lists with the editor sheets, general, permissions, about) inside Sadoyo's
/// settings page. The view asks for 820×640 points (minimum 640×440), so the
/// host gives it a floor and lets the page scroll around it.
private struct OpenGesturesSettingsHost: View {
    var body: some View {
        OpenGesturesService.shared.settingsRootView
            .frame(minWidth: 800, minHeight: 560)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
