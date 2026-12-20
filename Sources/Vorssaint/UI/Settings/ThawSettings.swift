// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The Thaw settings page, mirroring the VV page: a switch that loads the
/// vendored Thaw modules and starts Thaw's surfaces, the permission rows for
/// the grants its window management asks for (Accessibility and Screen
/// Recording), and a Configuration section that is this page — Thaw has no
/// window of its own in this build, so its link re-opens the page and its
/// sidebar row the way the menu bar item does.
///
/// It drives `ThawService`. The master switch is the feature's one control; a
/// change runs `syncWithPreferences()`, the same start/stop decision the
/// runtime uses. The page states plainly that the window-management engine is
/// not enabled in this build: only Thaw's dependency-light spine compiles here,
/// so the page never claims snapping, tiling or Space switching.
struct ThawSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = ThawService.shared
    @ObservedObject private var permissions = Permissions.shared

    @AppStorage(DefaultsKey.thawEnabled) private var enabled = false

    var body: some View {
        Form {
            masterSection
            if enabled {
                engineSection
                permissionsSectionIfNeeded
                configurationSection
            }
        }
        .formStyle(.grouped)
        .navigationTitle(text.title)
    }

    private var text: ThawFeatureStrings { FeatureStrings.thaw(l10n.language) }

    private var permissionsReady: Bool {
        permissions.accessibility && permissions.screenRecording
    }

    // MARK: - Master switch

    @ViewBuilder private var masterSection: some View {
        Section(text.title) {
            Toggle(text.toggleName, isOn: $enabled)
                .onChange(of: enabled) { _, _ in ThawService.shared.syncWithPreferences() }
            Text(text.caption).font(.caption).foregroundStyle(.secondary)
            statusLine
        }
    }

    @ViewBuilder private var statusLine: some View {
        if service.isRunning {
            Label(text.runningNow, systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green).font(.callout)
        } else if let problem = service.statusMessage {
            Label(problem, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange).font(.callout)
        } else if enabled {
            Text(text.notRunning).font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: - Engine notice

    /// The truth about this build. `engineAvailable` is a published value, so a
    /// build that ever links Thaw's engine flips this row by itself.
    @ViewBuilder private var engineSection: some View {
        Section(text.engineHeading) {
            LabeledContent(text.engineStatusLabel) {
                Text(service.engineAvailable ? text.engineStatusLabel : text.engineUnavailable)
                    .foregroundStyle(.secondary)
            }
            Label(text.engineNotice, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange).font(.caption)
        }
    }

    // MARK: - Permissions

    @ViewBuilder private var permissionsSectionIfNeeded: some View {
        if !permissionsReady {
            Section(l10n.s.permissionRequired) {
                Text(text.needsPermissions).font(.caption).foregroundStyle(.secondary)
                PermissionRow(kind: .accessibility)
                PermissionRow(kind: .screenRecording)
            }
        }
    }

    // MARK: - Configuration

    /// Thaw's configuration surface is this page: its own section, its own
    /// sidebar row, and the permission rows. The button asks the router for
    /// Thaw's destination and its sidebar row, the exact path the menu bar item
    /// takes, so a click lands on the same page from either entry point.
    @ViewBuilder private var configurationSection: some View {
        Section(text.configurationHeading) {
            Button(text.openConfiguration) { openConfiguration() }
            Text(text.engineNotice).font(.caption).foregroundStyle(.secondary)
        }
        Section(text.permissionsHeading) {
            PermissionRow(kind: .accessibility)
            PermissionRow(kind: .screenRecording)
        }
    }

    private func openConfiguration() {
        NSApp.activate(ignoringOtherApps: true)
        SettingsRouter.shared.request(FeatureSettingsDestination(.thaw), sidebarFeature: .thaw)
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }
}
