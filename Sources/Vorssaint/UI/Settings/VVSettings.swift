// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The VV settings page: the switch that starts the remote-control host, the
/// pairing notice that tells a person how their iPhone reaches this Mac, the
/// per-device behavior and exposure knobs, and the permissions the host needs.
///
/// It drives `VVService`, which runs the vendored Sill macOS host. Turning the
/// feature's switch on (and installing the feature in the Features hub) starts
/// the server at once and on every launch; the behavior and exposure switches
/// reach the same `HostConfig` the host reads, so a change takes effect live
/// where it can and restarts the server where a door moves.
struct VVSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = VVService.shared
    @ObservedObject private var permissions = Permissions.shared

    @AppStorage(DefaultsKey.vvEnabled) private var enabled = false
    @AppStorage(DefaultsKey.vvSendAudio) private var sendAudio = true
    @AppStorage(DefaultsKey.vvShareClipboard) private var shareClipboard = true
    @AppStorage(DefaultsKey.vvShareFiles) private var shareFiles = true
    @AppStorage(DefaultsKey.vvVirtualDisplay) private var virtualDisplay = true
    @AppStorage(DefaultsKey.vvRemoteAccess) private var remoteAccess = false
    @AppStorage(DefaultsKey.vvInternetAccess) private var internetAccess = false
    @AppStorage(DefaultsKey.vvRequirePairing) private var requirePairing = true

    private var text: VVFeatureStrings {
        FeatureStrings.vv(l10n.language)
    }

    var body: some View {
        Form {
            Section(text.title) {
                Toggle(text.toggleName, isOn: $enabled)
                    .onChange(of: enabled) { _, _ in
                        VVService.shared.syncWithPreferences()
                    }
                Text(text.caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                statusLine
            }

            if enabled {
                if !permissionsReady {
                    Section(l10n.s.permissionRequired) {
                        Text(text.needsPermissions)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        PermissionRow(kind: .screenRecording)
                        PermissionRow(kind: .accessibility)
                        PermissionRow(kind: .microphone)
                    }
                }

                Section(text.pairingHeading) {
                    if service.isRunning, let code = service.pairingCode {
                        Text(text.pairingCaption)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        LabeledContent(text.codeLabel) {
                            Text(code)
                                .font(.body.monospaced())
                                .textSelection(.enabled)
                        }
                        if let url = service.pairingURL {
                            LabeledContent(text.linkLabel) {
                                Text(url)
                                    .font(.caption)
                                    .textSelection(.enabled)
                            }
                        }
                    } else {
                        Text(text.startToPair)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section(text.behaviorHeading) {
                    Toggle(text.audioLabel, isOn: $sendAudio)
                        .onChange(of: sendAudio) { _, _ in VVService.shared.applyConfigChange() }
                    Text(text.audioCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Toggle(text.clipboardLabel, isOn: $shareClipboard)
                        .onChange(of: shareClipboard) { _, _ in VVService.shared.applyConfigChange() }
                    Toggle(text.filesLabel, isOn: $shareFiles)
                        .onChange(of: shareFiles) { _, _ in VVService.shared.applyConfigChange() }
                    Toggle(text.virtualDisplayLabel, isOn: $virtualDisplay)
                        .onChange(of: virtualDisplay) { _, _ in VVService.shared.applyConfigChange() }
                    Text(text.virtualDisplayCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section(text.exposureHeading) {
                    Toggle(text.remoteAccessLabel, isOn: $remoteAccess)
                        .onChange(of: remoteAccess) { _, _ in VVService.shared.applyConfigChange() }
                    Text(text.remoteAccessCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if remoteAccess {
                        Toggle(text.internetLabel, isOn: $internetAccess)
                            .onChange(of: internetAccess) { _, _ in VVService.shared.applyConfigChange() }
                        Text(text.internetCaption)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Toggle(text.requirePairingLabel, isOn: $requirePairing)
                        .onChange(of: requirePairing) { _, _ in VVService.shared.applyConfigChange() }
                    Text(text.requirePairingCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var statusLine: some View {
        if enabled, service.isRunning {
            Label(text.runningNow, systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
        } else if enabled, let problem = service.statusMessage {
            Label(problem, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
        } else if enabled {
            Label(text.needsPermissions, systemImage: "exclamationmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// Screen Recording, Accessibility, and Microphone are all needed before the
    /// host does anything useful; the switch is shown with them while missing.
    private var permissionsReady: Bool {
        permissions.screenRecording && permissions.accessibility && permissions.microphone == .granted
    }
}
