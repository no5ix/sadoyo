// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import SwiftUI
import Rapto

/// Sadoyo's Rapto feature: it runs the vendored Rapto tiling window manager
/// (the module under ThirdParty/Rapto) inside this app, so layouts, automatic
/// tiling, drag-to-snap, window groups, the Desktops Bar, Window Flow, and
/// Rapto's keyboard shortcuts all work the way the standalone Rapto app
/// works, under Sadoyo's menu bar, settings, and permission flow.
///
/// It follows the repository's one-binding-per-feature rule: FeatureRuntime
/// calls `syncWithPreferences()` at launch and whenever the feature's
/// availability, its switch, or a permission it needs changes. The feature
/// lives in the Features hub (`.rapto`); installing it and turning its switch
/// on boots the runtime immediately and on every later launch. Nothing about
/// the runtime runs before the feature is installed, because the binding is
/// the only thing that instantiates this singleton.
///
/// Rapto has no start/stop API of its own: constructing its `AppState` IS the
/// start, and the app's own Pause is the quiesce path (it stops tiling,
/// snapping, watchers, the bar, and the hotkeys, and keeps every saved mode
/// and layout). Sadoyo's switch maps onto that through
/// `RaptoEmbeddedEngine` (ThirdParty/Rapto/Bridge): enabling creates the
/// runtime once and resumes it, disabling pauses it. The runtime stays alive
/// so the switch behaves exactly like Rapto's own Pause/Resume pair.
@MainActor
final class RaptoService: ObservableObject {
    static let shared = RaptoService()

    /// True while the tiling runtime is running (created and not paused).
    @Published private(set) var isRunning = false
    /// Rapto's live pause state. The settings page and the menu offer
    /// pause/resume without touching the feature's enable switch.
    @Published private(set) var isPaused = false

    private init() {}

    /// Whether the runtime should be running: the feature is installed in the
    /// hub AND its switch is on. Injectable so the rule is testable without
    /// real UserDefaults. Pure (no main-actor state), so it is nonisolated.
    nonisolated static func shouldRun(
        featureInstalled: Bool = AppFeature.rapto.isAvailable,
        enabled: Bool = UserDefaults.standard.bool(forKey: DefaultsKey.raptoEnabled)) -> Bool {
        featureInstalled && enabled
    }

    /// The single start/stop decision the runtime and the settings page share.
    func syncWithPreferences() {
        let wanted = Self.shouldRun()
        if wanted, !isRunning {
            RaptoEmbeddedEngine.shared.startup()
        } else if !wanted, isRunning {
            RaptoEmbeddedEngine.shared.shutdown()
        }
        isRunning = RaptoEmbeddedEngine.shared.isRunning
        isPaused = RaptoEmbeddedEngine.shared.isPaused
    }

    /// Rapto's own Pause/Resume, routed from Sadoyo's settings page and menu.
    func setPaused(_ paused: Bool) {
        RaptoEmbeddedEngine.shared.setPaused(paused)
        isRunning = RaptoEmbeddedEngine.shared.isRunning
        isPaused = RaptoEmbeddedEngine.shared.isPaused
    }

    /// Rapto's own configuration surface (its full settings window content)
    /// for embedding in the settings page. Nil before the first startup.
    var settingsRootView: AnyView? {
        RaptoEmbeddedEngine.shared.settingsRootView
    }

    func refreshPermissionState() {
        accessibilityGranted = RaptoEmbeddedEngine.shared.accessibilityGranted
    }

    /// Live accessibility state as Rapto's runtime sees it.
    @Published private(set) var accessibilityGranted = false
}
