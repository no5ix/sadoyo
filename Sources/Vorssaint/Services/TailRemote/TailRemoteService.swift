// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import SwiftUI
import TailRemote

/// Sadoyo's TailRemote feature: it runs the vendored TailRemote Mac client
/// (the host, media engine, Tailscale access, and hub UI under
/// ThirdParty/TailRemote) inside this app, so the tailnet and LAN web viewers,
/// the peer list, and the sharing controls work the way the standalone
/// TailRemote app works, under Sadoyo's menu bar, settings, and permission
/// flow.
///
/// It follows the repository's one-binding-per-feature rule: FeatureRuntime
/// calls `syncWithPreferences()` at launch and whenever the feature's
/// availability, its switch, or a permission it needs changes. The feature
/// lives in the Features hub (`.tailRemote`); installing it and turning its
/// switch on boots the host immediately and on every later launch. Nothing
/// about the host runs before the feature is installed, because the binding
/// is the only thing that instantiates this singleton.
///
/// The host's own `TailRemoteEmbeddedEngine` (ThirdParty/TailRemote/Bridge)
/// replaces TailRemote's app delegate: Sadoyo owns the app, so the engine
/// boots the HTTP server, the media engine, the tailnet observers, and the
/// hub window, and this service starts and stops that runtime as the switch
/// and permissions move.
@MainActor
final class TailRemoteService: ObservableObject {
    static let shared = TailRemoteService()

    /// True while the HTTP host and media engine are running.
    @Published private(set) var isRunning = false
    /// Live permission states the settings page shows, read from TailRemote's
    /// own probes so the page agrees with what the embedded hub reports.
    @Published private(set) var screenRecordingGranted = false
    @Published private(set) var accessibilityGranted = false
    /// Engine state for the settings page and the menu bar submenu.
    @Published private(set) var tailnetConnected = false
    @Published private(set) var sessionCount = 0
    @Published private(set) var statusTitle = ""

    private var permissionPoll: Timer?

    private init() {}

    /// Whether the host should be running: the feature is installed in the
    /// hub AND its switch is on. Injectable so the rule is testable without
    /// real UserDefaults. Pure (no main-actor state), so it is nonisolated.
    nonisolated static func shouldRun(
        featureInstalled: Bool = AppFeature.tailRemote.isAvailable,
        enabled: Bool = UserDefaults.standard.bool(forKey: DefaultsKey.tailRemoteEnabled)) -> Bool {
        featureInstalled && enabled
    }

    /// The single start/stop decision the runtime and the settings page share.
    func syncWithPreferences() {
        let wanted = Self.shouldRun()
        refreshEngineState()
        guard wanted != isRunning || (wanted && permissionPoll == nil) else { return }
        if wanted {
            TailRemoteEmbeddedEngine.shared.startup()
            isRunning = TailRemoteEmbeddedEngine.shared.isRunning
            startPermissionPoll()
        } else {
            TailRemoteEmbeddedEngine.shared.shutdown()
            isRunning = false
            stopPermissionPoll()
        }
        refreshEngineState()
    }

    /// Opens TailRemote's own hub window, the standalone app's configuration
    /// surface, reused unchanged inside Sadoyo.
    func openHubWindow() {
        TailRemoteEmbeddedEngine.shared.openHubWindow()
    }

    /// TailRemote's hub view controller for embedding in the settings page.
    var hubViewController: NSViewController {
        TailRemoteEmbeddedEngine.shared.makeHubViewController()
    }

    /// Releases the embedded hub when the settings page disappears.
    func releaseEmbeddedHub() {
        TailRemoteEmbeddedEngine.shared.stopEmbeddedHub()
    }

    /// Asks the host to re-run its Tailscale discovery and serve setup.
    func syncTailnet() {
        TailRemoteEmbeddedEngine.shared.syncTailnet()
    }

    func refreshPermissionState() {
        let status = TailRemoteEmbeddedEngine.shared.permissionStatus
        screenRecordingGranted = status["screen"] ?? false
        accessibilityGranted = status["control"] ?? false
    }

    private func refreshEngineState() {
        let engine = TailRemoteEmbeddedEngine.shared
        isRunning = engine.isRunning
        tailnetConnected = engine.tailnetConnected
        sessionCount = engine.sessionCount
        statusTitle = engine.isRunning ? engine.statusTitle : ""
        refreshPermissionState()
    }

    private func startPermissionPoll() {
        guard permissionPoll == nil else { return }
        permissionPoll = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isRunning else { return }
                self.refreshEngineState()
            }
        }
    }

    private func stopPermissionPoll() {
        permissionPoll?.invalidate()
        permissionPoll = nil
    }
}
