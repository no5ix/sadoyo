// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import SwiftUI
import OpenClip

/// Sadoyo's OpenClip feature: it runs the vendored OpenClip engine (the
/// Core, OpenClip, OpenSelection, and KeyboardShortcuts modules under
/// ThirdParty/OpenClip) inside this app, so the selection action bar, the
/// popup, the capture, the actions, and the extensions all work the way the
/// standalone OpenClip app works, under Sadoyo's menu bar, settings, and
/// permission flow.
///
/// It follows the repository's one-binding-per-feature rule: FeatureRuntime
/// calls `syncWithPreferences()` at launch and whenever the feature's
/// availability, its switch, or a permission it needs changes. The feature
/// lives in the Features hub (`.openClip`); installing it and turning its
/// switch on boots the engine immediately and on every later launch. Nothing
/// about the engine runs before the feature is installed, because the binding
/// is the only thing that instantiates this singleton.
///
/// The engine's own `OpenClipEmbeddedEngine` (ThirdParty/OpenClip/Bridge)
/// replaces OpenClip's app delegate: Sadoyo owns the app, so the engine boots
/// the popup, monitors, hotkeys, actions, and extensions, and this service
/// starts and stops that runtime as the switch and permissions move.
@MainActor
final class OpenClipService: ObservableObject {
    static let shared = OpenClipService()

    /// True while the selection monitors and hotkeys are running.
    @Published private(set) var isRunning = false
    /// Live permission states the settings page shows. The engine posts its
    /// own accessibility-changed notifications, so polling refreshes the page.
    @Published private(set) var accessibilityGranted = false
    @Published private(set) var screenRecordingGranted = false

    private var permissionPoll: Timer?

    private init() {}

    /// Whether the engine should be running: the feature is installed in the
    /// hub AND its switch is on. Injectable so the rule is testable without
    /// real UserDefaults. Pure (no main-actor state), so it is nonisolated.
    nonisolated static func shouldRun(
        featureInstalled: Bool = AppFeature.openClip.isAvailable,
        enabled: Bool = UserDefaults.standard.bool(forKey: DefaultsKey.openClipEnabled)) -> Bool {
        featureInstalled && enabled
    }

    /// The single start/stop decision the runtime and the settings page share.
    func syncWithPreferences() {
        let wanted = Self.shouldRun()
        refreshPermissionState()
        guard wanted != isRunning || (wanted && permissionPoll == nil) else { return }
        if wanted {
            OpenClipEmbeddedEngine.shared.startup()
            isRunning = OpenClipEmbeddedEngine.shared.isRunning
            startPermissionPoll()
        } else {
            OpenClipEmbeddedEngine.shared.shutdown()
            isRunning = false
            stopPermissionPoll()
        }
    }

    /// ⌥⌘C's path from Sadoyo's menu: show the popup for the frontmost app.
    func triggerPopup() {
        OpenClipEmbeddedEngine.shared.triggerPopup()
    }

    /// OpenClip's own configuration surface (preferences window content) for
    /// embedding in the settings page.
    var preferencesRootView: AnyView {
        OpenClipEmbeddedEngine.shared.preferencesRootView
    }

    func refreshPermissionState() {
        accessibilityGranted = OpenClipEmbeddedEngine.shared.accessibilityGranted
        screenRecordingGranted = OpenClipEmbeddedEngine.shared.screenRecordingGranted
    }

    private func startPermissionPoll() {
        guard permissionPoll == nil else { return }
        permissionPoll = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isRunning else { return }
                let before = self.accessibilityGranted
                self.refreshPermissionState()
                // The engine's own observer starts the monitors when
                // Accessibility arrives; keep the published state in step.
                if before != self.accessibilityGranted {
                    self.isRunning = OpenClipEmbeddedEngine.shared.isRunning
                }
            }
        }
    }

    private func stopPermissionPoll() {
        permissionPoll?.invalidate()
        permissionPoll = nil
    }
}
