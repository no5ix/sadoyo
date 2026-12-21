// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The Rapto settings page: the switch that boots the vendored Rapto tiling
/// window manager inside Sadoyo, the permissions it needs, Rapto's own
/// pause/resume, and Rapto's full configuration (its settings window
/// content) embedded below. The runtime keeps its configuration in Rapto's
/// own stores (this app's defaults domain and ~/Library/Application
/// Support/Rapto), so changes apply on write, exactly as they do in the
/// standalone Rapto app.
struct RaptoSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = RaptoService.shared
    @ObservedObject private var permissions = Permissions.shared

    @AppStorage(DefaultsKey.raptoEnabled) private var enabled = false

    var body: some View {
        Form {
            masterSection
            if enabled {
                permissionsSection
                configurationSection
            }
        }
        .formStyle(.grouped)
        .navigationTitle(text.title)
    }

    private var text: RaptoFeatureStrings { FeatureStrings.rapto(l10n.language) }

    private var accessibilityReady: Bool {
        permissions.accessibility
    }

    // MARK: - Master + pause

    @ViewBuilder private var masterSection: some View {
        Section(text.title) {
            Toggle(text.toggleName, isOn: $enabled)
                .onChange(of: enabled) { _, _ in RaptoService.shared.syncWithPreferences() }
            Text(text.caption).font(.caption).foregroundStyle(.secondary)
            statusLine
            if service.isRunning {
                HStack {
                    if service.isPaused {
                        Button(text.resumeTiling) { RaptoService.shared.setPaused(false) }
                    } else {
                        Button(text.pauseTiling) { RaptoService.shared.setPaused(true) }
                    }
                }
            }
        }
    }

    // MARK: - Permissions

    @ViewBuilder private var permissionsSection: some View {
        Section(text.permissionsHeading) {
            if !accessibilityReady {
                Text(text.needsPermissions).font(.caption).foregroundStyle(.secondary)
            }
            PermissionRow(kind: .accessibility)
            PermissionRow(kind: .screenRecording)
        }
    }

    @ViewBuilder private var statusLine: some View {
        if enabled, service.isRunning, !service.isPaused, accessibilityReady {
            Label(text.runningNow, systemImage: "rectangle.3.group.fill")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else if enabled, service.isRunning {
            Label(text.pausedNow, systemImage: "pause.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else if enabled {
            Label(text.notRunning, systemImage: "stop.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Embedded Rapto configuration

    @ViewBuilder private var configurationSection: some View {
        Section(text.configurationHeading) {
            Text(text.embeddedNote).font(.caption).foregroundStyle(.secondary)
            if let settings = service.settingsRootView {
                RaptoSettingsHost(rootView: settings)
            }
        }
    }
}

/// Hosts Rapto's own `SettingsView` (the full window content of the
/// standalone app: Guide, General, Behavior, Appearance, Apps, Shortcuts,
/// Workspaces, What's New, About) inside Sadoyo's settings page. The view
/// asks for 720×520 points (its own window's minimum), so the host gives it
/// that floor and lets the page scroll around it.
private struct RaptoSettingsHost: View {
    let rootView: AnyView

    var body: some View {
        rootView
            .frame(minWidth: 720, minHeight: 520)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
