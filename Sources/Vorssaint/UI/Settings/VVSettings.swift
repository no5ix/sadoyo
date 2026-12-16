// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The VV settings page: the full control surface of the vendored Sill macOS
/// host, laid out the way Sill's own menu bar settings are — a switch that
/// starts the host and the pairing notice, then tabs for General, Devices,
/// Streaming, Displays, Permissions, and Remote Access.
///
/// It drives `VVService`. The master switch installs/starts the server (and
/// starts it on every launch while on); the other controls reach the same
/// `HostConfig` the host reads. `VVService.applyConfigChange()` hands the new
/// config to the coordinator's live path, which rebinds the Direct-Wireless
/// listener and the remote door in place, so a change takes effect without a
/// full restart. Direct Wireless is the peer-to-peer (AWDL) home door: it lets
/// an iPhone connect near the Mac with no shared Wi-Fi, the way AirDrop does.
struct VVSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = VVService.shared
    @ObservedObject private var permissions = Permissions.shared

    @AppStorage(DefaultsKey.vvEnabled) private var enabled = false

    // Every knob below mirrors its stored key; the toggles and pickers bind to
    // these projected values, and a change pushes the whole config to the host.
    @AppStorage(DefaultsKey.vvDirectWireless) private var directWireless = false
    @AppStorage(DefaultsKey.vvShareClipboard) private var shareClipboard = true
    @AppStorage(DefaultsKey.vvShareClipboardImages) private var shareClipboardImages = true
    @AppStorage(DefaultsKey.vvShareFiles) private var shareFiles = true
    @AppStorage(DefaultsKey.vvFilesFolder) private var filesFolder = ""
    @AppStorage(DefaultsKey.vvRequirePairing) private var requirePairing = true
    @AppStorage(DefaultsKey.vvOffConsoleView) private var offConsoleView = false
    @AppStorage(DefaultsKey.vvDarkenScreen) private var darkenValue = 0
    @AppStorage(DefaultsKey.vvDarkenKeysLock) private var darkenKeysLock = true
    @AppStorage(DefaultsKey.vvDarkenVoiceOverLocks) private var darkenVoiceOverLocks = true
    @AppStorage(DefaultsKey.vvDarkenSilencesSpeakers) private var darkenSilencesSpeakers = false
    @AppStorage(DefaultsKey.vvDarkenHidesPointer) private var darkenHidesPointer = true
    @AppStorage(DefaultsKey.vvDarkenCoversDrops) private var darkenCoversDrops = true
    @AppStorage(DefaultsKey.vvDarkenWait) private var darkenWait = 5
    @AppStorage(DefaultsKey.vvLockAfterSession) private var lockAfterSession = false
    @AppStorage(DefaultsKey.vvLockSleepsDisplay) private var lockSleepsDisplay = true
    @AppStorage(DefaultsKey.vvLockOnlyAfterAway) private var lockOnlyAfterAway = false
    @AppStorage(DefaultsKey.vvLockNotAfterUnlockHere) private var lockNotAfterUnlockHere = true
    @AppStorage(DefaultsKey.vvLockWait) private var lockWait = 30
    @AppStorage(DefaultsKey.vvMaxFPS) private var maxFPS = 120
    @AppStorage(DefaultsKey.vvBitrateMbps) private var bitrateMbps = 15
    @AppStorage(DefaultsKey.vvCaptureScale) private var captureScale = 2
    @AppStorage(DefaultsKey.vvAwayBitrateMbps) private var awayBitrateMbps = 4
    @AppStorage(DefaultsKey.vvAwayCaptureScale) private var awayCaptureScale = 1
    @AppStorage(DefaultsKey.vvPrioritizeSpeed) private var prioritizeSpeed = false
    @AppStorage(DefaultsKey.vvSendAudio) private var sendAudio = true
    @AppStorage(DefaultsKey.vvVirtualDisplay) private var virtualDisplay = true
    @AppStorage(DefaultsKey.vvHeadlessDisplay) private var headlessDisplay = true
    @AppStorage(DefaultsKey.vvVirtualDesktop) private var virtualDesktop = false
    @AppStorage(DefaultsKey.vvVirtualDesktopApps) private var virtualDesktopApps = true
    @AppStorage(DefaultsKey.vvVirtualDesktopWait) private var virtualDesktopWait = 5
    @AppStorage(DefaultsKey.vvVirtualDesktopSize) private var virtualDesktopSize = "device"
    @AppStorage(DefaultsKey.vvVirtualDesktopHz) private var virtualDesktopHz = 0
    @AppStorage(DefaultsKey.vvRemoteAccess) private var remoteAccess = false
    @AppStorage(DefaultsKey.vvInternetAccess) private var internetAccess = false
    @AppStorage(DefaultsKey.vvRemotePort) private var remotePort = 7455

    var body: some View {
        Form {
            masterSection
            if enabled {
                permissionsSectionIfNeeded
                TabView {
                    generalTab.tabItem { Label(text.generalHeading, systemImage: "gearshape") }
                    devicesTab.tabItem { Label(text.devicesHeading, systemImage: "iphone") }
                    streamingTab.tabItem { Label(text.streamingHeading, systemImage: "play.tv") }
                    displaysTab.tabItem { Label(text.displaysHeading, systemImage: "display") }
                    permissionsTab.tabItem { Label(text.permissionsHeading, systemImage: "lock.shield") }
                    remoteAccessTab.tabItem { Label(text.remoteAccessHeading, systemImage: "globe") }
                }
                .padding(.top, 4)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(text.title)
    }

    private var text: VVFeatureStrings { FeatureStrings.vv(l10n.language) }

    /// A change to any non-switch knob: hand the new config to the host's live
    /// path. The master switch uses `syncWithPreferences` (start/stop) instead.
    private func apply() { VVService.shared.applyConfigChange() }

    private var permissionsReady: Bool {
        permissions.screenRecording && permissions.accessibility && permissions.microphone == .granted
    }

    // MARK: - Master + pairing + permissions banner

    @ViewBuilder private var masterSection: some View {
        Section(text.title) {
            Toggle(text.toggleName, isOn: $enabled)
                .onChange(of: enabled) { _, _ in VVService.shared.syncWithPreferences() }
            Text(text.caption).font(.caption).foregroundStyle(.secondary)
            statusLine
        }
        if enabled {
            Section(text.pairingHeading) {
                if service.isRunning, let code = service.pairingCode {
                    Text(text.pairingCaption).font(.caption).foregroundStyle(.secondary)
                    LabeledContent(text.codeLabel) {
                        Text(code).font(.body.monospaced()).textSelection(.enabled)
                    }
                    if let url = service.pairingURL {
                        LabeledContent(text.linkLabel) {
                            Text(url).font(.caption).textSelection(.enabled)
                        }
                    }
                } else {
                    Text(text.startToPair).font(.caption).foregroundStyle(.secondary)
                }
            }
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

    @ViewBuilder private var permissionsSectionIfNeeded: some View {
        if !permissionsReady {
            Section(l10n.s.permissionRequired) {
                Text(text.needsPermissions).font(.caption).foregroundStyle(.secondary)
                PermissionRow(kind: .screenRecording)
                PermissionRow(kind: .accessibility)
                PermissionRow(kind: .microphone)
            }
        }
    }

    // MARK: - General

    private var generalTab: some View {
        Form {
            Section {
                LabeledContent(text.visibleAsLabel) {
                    Text(addressName).foregroundStyle(.secondary)
                }
                Toggle(text.directWirelessLabel, isOn: $directWireless).onChange(of: directWireless) { _, _ in apply() }
                Text(text.directWirelessCaption).font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle(text.clipboardLabel, isOn: $shareClipboard).onChange(of: shareClipboard) { _, _ in apply() }
                Toggle(text.clipboardImagesLabel, isOn: $shareClipboardImages).onChange(of: shareClipboardImages) { _, _ in apply() }
                Text(text.clipboardImagesCaption).font(.caption).foregroundStyle(.secondary)
                Text(text.clipboardCaption).font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle(text.filesLabel, isOn: $shareFiles).onChange(of: shareFiles) { _, _ in apply() }
                LabeledContent(text.filesFolderLabel) {
                    HStack {
                        Text(filesFolderLabel).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        Button(text.showInFinder) { showInFinder() }
                        Button(text.otherFolder) { chooseFolder() }
                    }
                }
                Text(text.filesCaption).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var addressName: String {
        service.hostStatus?.snapshot.remote?.addressName ?? Host.current().localizedName ?? ""
    }

    private var filesFolderLabel: String {
        filesFolder.isEmpty ? "~/Downloads/Sill" : (filesFolder as NSString).abbreviatingWithTildeInPath
    }

    // MARK: - Devices

    private var devicesTab: some View {
        Form {
            Section {
                Toggle(text.requirePairingLabel, isOn: $requirePairing).onChange(of: requirePairing) { _, _ in apply() }
                Text(text.requirePairingCaption).font(.caption).foregroundStyle(.secondary)
                Toggle(text.offConsoleLabel, isOn: $offConsoleView).onChange(of: offConsoleView) { _, _ in apply() }
                Text(text.offConsoleCaption).font(.caption).foregroundStyle(.secondary)
            }
            Section(text.darkenLabel) {
                Toggle(text.darkenLabel, isOn: darkenOnBinding)
                Toggle(text.darkenOnlyAwayLabel, isOn: darkenOnlyAwayBinding).disabled(darkenValue == 0)
                Toggle(text.darkenKeysLabel, isOn: $darkenKeysLock).onChange(of: darkenKeysLock) { _, _ in apply() }
                Toggle(text.darkenVoiceOverLabel, isOn: $darkenVoiceOverLocks).onChange(of: darkenVoiceOverLocks) { _, _ in apply() }
                Toggle(text.darkenSilenceLabel, isOn: $darkenSilencesSpeakers).onChange(of: darkenSilencesSpeakers) { _, _ in apply() }
                Toggle(text.darkenHidePointerLabel, isOn: $darkenHidesPointer).onChange(of: darkenHidesPointer) { _, _ in apply() }
                Picker(text.darkenStayDarkLabel, selection: $darkenWait) {
                    Text(text.opt5s).tag(5); Text(text.opt30s).tag(30)
                }.onChange(of: darkenWait) { _, _ in apply() }
                Toggle(text.darkenStayDarkDropsLabel, isOn: $darkenCoversDrops).onChange(of: darkenCoversDrops) { _, _ in apply() }
                Text(text.darkenCaption).font(.caption).foregroundStyle(.secondary)
            }
            Section(text.lockLabel) {
                Toggle(text.lockLabel, isOn: $lockAfterSession).onChange(of: lockAfterSession) { _, _ in apply() }
                Toggle(text.lockDisplayLabel, isOn: $lockSleepsDisplay).onChange(of: lockSleepsDisplay) { _, _ in apply() }
                Toggle(text.lockOnlyAwayLabel, isOn: $lockOnlyAfterAway).onChange(of: lockOnlyAfterAway) { _, _ in apply() }
                Toggle(text.lockNotUnlockLabel, isOn: $lockNotAfterUnlockHere).onChange(of: lockNotAfterUnlockHere) { _, _ in apply() }
                Picker(text.lockWaitLabel, selection: $lockWait) {
                    Text(text.opt5s).tag(5); Text(text.opt30s).tag(30)
                }.onChange(of: lockWait) { _, _ in apply() }
                Text(text.lockCaption).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    /// The darken policy is one stored int (0 off / 1 away / 2 any) shown as
    /// two switches; the pair resolves to the stored value and back.
    private var darkenOnBinding: Binding<Bool> {
        Binding(get: { darkenValue != 0 }, set: { on in
            darkenValue = on ? (darkenValue == 1 ? 1 : 2) : 0
            apply()
        })
    }
    private var darkenOnlyAwayBinding: Binding<Bool> {
        Binding(get: { darkenValue == 1 }, set: { onlyAway in
            if darkenValue != 0 { darkenValue = onlyAway ? 1 : 2 }
            apply()
        })
    }

    // MARK: - Streaming

    private var streamingTab: some View {
        Form {
            Section {
                Picker(text.frameRateLabel, selection: $maxFPS) {
                    Text(text.opt60fps).tag(60); Text(text.opt120fps).tag(120)
                }.onChange(of: maxFPS) { _, _ in apply() }
                Picker(text.qualityLabel, selection: $bitrateMbps) { qualityOptions }
                    .onChange(of: bitrateMbps) { _, _ in apply() }
                Picker(text.resolutionLabel, selection: $captureScale) {
                    Text(text.optStandard).tag(1); Text(text.optRetina).tag(2)
                }.onChange(of: captureScale) { _, _ in apply() }
                Text(text.streamingCaption).font(.caption).foregroundStyle(.secondary)
            }
            Section(text.awayHeading) {
                Picker(text.awayQualityLabel, selection: $awayBitrateMbps) { qualityOptions }
                    .onChange(of: awayBitrateMbps) { _, _ in apply() }
                Picker(text.awayResolutionLabel, selection: $awayCaptureScale) {
                    Text(text.optStandard).tag(1); Text(text.optRetina).tag(2)
                }.onChange(of: awayCaptureScale) { _, _ in apply() }
                Text(text.awayCaption).font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle(text.prioritizeLabel, isOn: $prioritizeSpeed).onChange(of: prioritizeSpeed) { _, _ in apply() }
                Text(text.prioritizeCaption).font(.caption).foregroundStyle(.secondary)
                Toggle(text.audioLabel, isOn: $sendAudio).onChange(of: sendAudio) { _, _ in apply() }
                Text(text.audioCaption).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var qualityOptions: some View {
        Text(text.qLow).tag(4)
        Text(text.qEfficient).tag(8)
        Text(text.qBalanced).tag(15)
        Text(text.qHigh).tag(25)
        Text(text.qPro).tag(40)
        Text(text.qUltra).tag(80)
        Text(text.qExtreme).tag(150)
    }

    // MARK: - Displays

    private var displaysTab: some View {
        Form {
            Section {
                Toggle(text.streamVirtualLabel, isOn: $virtualDisplay).onChange(of: virtualDisplay) { _, _ in apply() }
                Text(text.streamVirtualCaption).font(.caption).foregroundStyle(.secondary)
                LabeledContent(text.statusLabel) { Text(vdProblemText).foregroundStyle(.secondary) }
            }
            Section(text.vdHeading) {
                Toggle(text.vdAddLabel, isOn: $virtualDesktop).onChange(of: virtualDesktop) { _, _ in apply() }
                Toggle(text.vdAppsLabel, isOn: $virtualDesktopApps).onChange(of: virtualDesktopApps) { _, _ in apply() }
                Picker(text.vdKeepLabel, selection: $virtualDesktopWait) {
                    Text(text.opt5s).tag(5); Text(text.opt30s).tag(30)
                }.onChange(of: virtualDesktopWait) { _, _ in apply() }
                Picker(text.vdResolutionLabel, selection: $virtualDesktopSize) {
                    Text(text.optMatchDevice).tag("device"); Text(text.optMain).tag("main")
                }.onChange(of: virtualDesktopSize) { _, _ in apply() }
                Picker(text.vdRefreshLabel, selection: $virtualDesktopHz) {
                    Text(text.optMatchDevice).tag(0); Text(text.opt60Hz).tag(60); Text(text.opt120Hz).tag(120)
                }.onChange(of: virtualDesktopHz) { _, _ in apply() }
                LabeledContent(text.statusLabel) { Text(vdStatusText).foregroundStyle(.secondary) }
            }
            Section(text.headlessHeading) {
                Toggle(text.headlessLabel, isOn: $headlessDisplay).onChange(of: headlessDisplay) { _, _ in apply() }
                Text(text.headlessCaption).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var vdProblemText: String {
        let s = service.hostStatus?.snapshot
        if let p = s?.virtualDisplayProblem, !p.isEmpty { return p }
        return (s?.virtualDisplayOn ?? false) ? text.statusOn : text.statusAvailable
    }
    private var vdStatusText: String {
        let vd = service.hostStatus?.snapshot.virtualDesktop
        if let n = vd?.note, !n.isEmpty { return n }
        return (vd?.available ?? false) ? text.statusAvailable : text.statusUnavailable
    }

    // MARK: - Permissions

    private var permissionsTab: some View {
        Form {
            Section {
                PermissionRow(kind: .screenRecording)
                PermissionRow(kind: .accessibility)
                PermissionRow(kind: .microphone)
            }
            Section {
                Text(text.systemAudioCaption).font(.caption).foregroundStyle(.secondary)
                Text(text.removableVolumesCaption).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Remote Access

    private var remoteAccessTab: some View {
        Form {
            Section {
                Toggle(text.remoteAccessLabel, isOn: $remoteAccess).onChange(of: remoteAccess) { _, _ in apply() }
                Text(text.remoteAccessCaption).font(.caption).foregroundStyle(.secondary)
            }
            Section(text.addressesHeading) {
                if portInUse {
                    Label(text.portInUseCaption, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange).font(.caption)
                }
                addressRows
                LabeledContent(text.portLabel) {
                    Stepper("\(remotePort)", value: $remotePort, in: 1024...65535, step: 1)
                        .onChange(of: remotePort) { _, _ in apply() }
                }
            }
            Section {
                LabeledContent(text.pairedLabel) {
                    Text("\(service.hostStatus?.snapshot.remote?.paired.count ?? 0)")
                        .foregroundStyle(.secondary)
                }
                Toggle(text.internetLabel, isOn: $internetAccess).onChange(of: internetAccess) { _, _ in apply() }
                Text(text.internetCaption).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var addressRows: some View {
        if let remote = service.hostStatus?.snapshot.remote {
            ForEach(remote.addresses, id: \.self) { addr in
                LabeledContent(addr.via) {
                    HStack {
                        Text(addr.host).textSelection(.enabled).lineLimit(1).truncationMode(.middle)
                        Button(text.copyLabel) { copy(addr.host) }
                    }
                }
            }
        }
    }

    private var portInUse: Bool {
        guard let listener = service.hostStatus?.snapshot.remote?.listener else { return false }
        // The host's listener enum carries a portInUse case; match its mirrored
        // name so the UI does not depend on the enum's exact shape.
        return String(reflecting: listener).contains("portInUse")
    }

    private func copy(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
    }
    private func showInFinder() { NSWorkspace.shared.open(VVService.filesFolderURL()) }
    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            filesFolder = url.path
            apply()
        }
    }
}
