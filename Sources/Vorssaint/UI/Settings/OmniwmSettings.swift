// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The OmniWM settings page: the switch that boots the vendored OmniWM
/// tiling-window-manager engine inside Sadoyo, the permissions it needs, and
/// the button that opens OmniWM's own settings window (upstream's full
/// window: hotkeys, layout, app rules, workspace bar, diagnostics). OmniWM
/// keeps its configuration in ~/.config/omniwm, exactly as in the standalone
/// app, so every option stays editable there.
struct OmniwmSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = OmniwmFeatureService.shared
    @ObservedObject private var permissions = Permissions.shared

    @AppStorage(DefaultsKey.omniwmEnabled) private var enabled = false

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

    private var text: OmniwmFeatureStrings { FeatureStrings.omniwm(l10n.language) }

    private var permissionsReady: Bool {
        permissions.accessibility
    }

    // MARK: - Master + permissions

    @ViewBuilder private var masterSection: some View {
        Section(text.title) {
            Toggle(text.toggleName, isOn: $enabled)
                .onChange(of: enabled) { _, _ in OmniwmFeatureService.shared.syncWithPreferences() }
            Text(text.caption).font(.caption).foregroundStyle(.secondary)
            statusLine
        }
        if enabled {
            Section(text.permissionsHeading) {
                if !permissionsReady {
                    Text(text.needsPermissions).font(.caption).foregroundStyle(.secondary)
                }
                PermissionRow(kind: .accessibility)
                PermissionRow(kind: .screenRecording)
            }
        }
    }

    @ViewBuilder private var statusLine: some View {
        if !OmniwmFeatureService.osSupportsEngine {
            Label(text.systemRequired, systemImage: "exclamationmark.triangle")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else if enabled, service.isRunning {
            Label(text.runningNow, systemImage: "rectangle.3.group")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else if enabled {
            Label(text.notRunning, systemImage: "pause.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - OmniWM's own settings window

    @ViewBuilder private var configurationSection: some View {
        Section(text.title) {
            Text(text.configurationNote).font(.caption).foregroundStyle(.secondary)
            Button(text.openSettings) { service.openSettings() }
                .controlSize(.small)
        }
    }
}
