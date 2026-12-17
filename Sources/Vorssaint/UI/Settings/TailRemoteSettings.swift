// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The TailRemote settings page: the switch that boots the vendored TailRemote
/// host inside Sadoyo, the permissions it needs, and the host's own
/// configuration hub (TailRemote's full AppKit hub view: tailnet sharing,
/// direct LAN sharing, peers, and toggles) embedded below. The host keeps its
/// storage in its own settings store (~/Library/Application Support/
/// TailRemote/settings.json), so changes apply on write, exactly as they do
/// in the standalone TailRemote app.
struct TailRemoteSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = TailRemoteService.shared
    @ObservedObject private var permissions = Permissions.shared

    @AppStorage(DefaultsKey.tailRemoteEnabled) private var enabled = false

    var body: some View {
        Form {
            masterSection
            if enabled, service.isRunning {
                configurationSection
            }
        }
        .formStyle(.grouped)
        .navigationTitle(text.title)
        .onDisappear {
            service.releaseEmbeddedHub()
        }
    }

    private var text: TailRemoteFeatureStrings { FeatureStrings.tailRemote(l10n.language) }

    private var permissionsReady: Bool {
        permissions.screenRecording && permissions.accessibility
    }

    // MARK: - Master + permissions

    @ViewBuilder private var masterSection: some View {
        Section(text.title) {
            Toggle(text.toggleName, isOn: $enabled)
                .onChange(of: enabled) { _, _ in TailRemoteService.shared.syncWithPreferences() }
            Text(text.caption).font(.caption).foregroundStyle(.secondary)
            statusLine
        }
        if enabled {
            Section(text.permissionsHeading) {
                if !permissionsReady {
                    Text(text.needsPermissions).font(.caption).foregroundStyle(.secondary)
                }
                PermissionRow(kind: .screenRecording)
                PermissionRow(kind: .accessibility)
            }
        }
    }

    @ViewBuilder private var statusLine: some View {
        if enabled, service.isRunning, permissionsReady {
            Label(service.tailnetConnected ? text.statusConnected : text.statusLocal,
                  systemImage: service.tailnetConnected ? "network" : "exclamationmark.triangle")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button(text.syncTailnet) { service.syncTailnet() }
                .controlSize(.small)
        } else if enabled, service.isRunning {
            Label(text.runningNow, systemImage: "desktopcomputer")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else if enabled {
            Label(text.notRunning, systemImage: "pause.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - TailRemote's own hub, embedded

    @ViewBuilder private var configurationSection: some View {
        Section(text.configurationHeading) {
            Text(text.embeddedNote).font(.caption).foregroundStyle(.secondary)
            TailRemoteHubHost()
            Button(text.openHub) { service.openHubWindow() }
                .controlSize(.small)
        }
    }
}

/// Hosts TailRemote's own `HubViewController` (the full window content of
/// the standalone app: tailnet card, direct-share card, peers, language,
/// toggles) inside Sadoyo's settings page. The hub asks for 500×420 points,
/// so the host gives it that floor and lets the page scroll around it.
private struct TailRemoteHubHost: View {
    @ObservedObject private var service = TailRemoteService.shared

    var body: some View {
        TailRemoteHubRepresentable(controller: service.hubViewController)
            .frame(minWidth: 500, minHeight: 420)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Wraps the vendored AppKit hub view controller for SwiftUI. The controller
/// is cached by the embedded engine, so re-creates of this representable
/// reuse the live hub (its callbacks, observers, and refresh timers were
/// wired once).
private struct TailRemoteHubRepresentable: NSViewControllerRepresentable {
    let controller: NSViewController

    func makeNSViewController(context: Context) -> NSViewController {
        controller
    }

    func updateNSViewController(_ nsViewController: NSViewController, context: Context) {}
}
