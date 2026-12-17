// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The OpenClip settings page: the switch that boots the vendored OpenClip
/// engine inside Sadoyo, the permissions it needs, and the engine's own
/// configuration (OpenClip's full preferences view) embedded below. The
/// engine keeps its storage in its own settings store (the `~/.openclip`
/// tree and the app's defaults domain), so changes apply on write, exactly
/// as they do in the standalone OpenClip app.
struct OpenClipSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = OpenClipService.shared
    @ObservedObject private var permissions = Permissions.shared

    @AppStorage(DefaultsKey.openClipEnabled) private var enabled = false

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

    private var text: OpenClipFeatureStrings { FeatureStrings.openClip(l10n.language) }

    private var accessibilityReady: Bool {
        permissions.accessibility
    }

    // MARK: - Master + permissions

    @ViewBuilder private var masterSection: some View {
        Section(text.title) {
            Toggle(text.toggleName, isOn: $enabled)
                .onChange(of: enabled) { _, _ in OpenClipService.shared.syncWithPreferences() }
            Text(text.caption).font(.caption).foregroundStyle(.secondary)
            statusLine
        }
        if enabled {
            Section(text.permissionsHeading) {
                if !accessibilityReady {
                    Text(text.needsPermissions).font(.caption).foregroundStyle(.secondary)
                }
                PermissionRow(kind: .accessibility)
                PermissionRow(kind: .screenRecording)
            }
        }
    }

    @ViewBuilder private var statusLine: some View {
        if enabled, service.isRunning, accessibilityReady {
            Label(text.runningNow, systemImage: "cursorarrow.motionlines")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else if enabled {
            Label(text.notRunning, systemImage: "pause.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Embedded OpenClip configuration

    @ViewBuilder private var configurationSection: some View {
        Section(text.configurationHeading) {
            Text(text.embeddedNote).font(.caption).foregroundStyle(.secondary)
            OpenClipPreferencesHost()
        }
    }
}

/// Hosts OpenClip's own `PreferencesView` (the full window content of the
/// standalone app: sidebar, actions, shortcuts, appearance, AI, store, rules,
/// about) inside Sadoyo's settings page. The view asks for 760×560 points, so
/// the host gives it that floor and lets the page scroll around it.
private struct OpenClipPreferencesHost: View {
    var body: some View {
        OpenClipService.shared.preferencesRootView
            .frame(minWidth: 760, minHeight: 560)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
