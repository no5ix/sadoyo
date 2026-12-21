// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Sadoyo: Rapto's own app entry (RaptoApp.swift: the @main enum, the
// MenuBarExtra scene, MenuBarView, OverlayCoordinator, and RaptoAppDelegate)
// is excluded from the vendored build — Sadoyo owns the process, the menu
// bar, the updater, and the permission flow. This is the composition root
// that replaces Rapto's app entry: it creates the same AppState (which boots
// the whole tiling runtime in its init) inside Sadoyo and exposes
// start/stop/pause/settings to Sadoyo's RaptoService.
//
// Rapto has no explicit start API: constructing AppState(startServices: true)
// IS the start, and the app's own Pause is the quiesce path — it stops
// tiling, snapping, the window watchers, the Desktops Bar, and the global
// hotkeys without touching any saved mode, exactly the semantics an enable
// switch needs. Sadoyo's switch maps onto that: startup = create (once) +
// resume, shutdown = pause. The AppState stays alive so re-enabling resumes
// the same runtime, the same way the app's own Pause/Resume pair works.
import AppKit
import ApplicationServices
import SwiftUI

@MainActor
public final class RaptoEmbeddedEngine {
    public static let shared = RaptoEmbeddedEngine()

    /// The full Rapto runtime. Created once, on first enable, and kept for
    /// the process so re-enabling resumes the same AppState (saved modes,
    /// layouts, and monitors survive a switch flip).
    private var appState: AppState?

    /// True while the tiling runtime is running (created and not paused).
    public private(set) var isRunning = false

    private init() {}

    /// Boots the runtime (once) and resumes it. Called on the main actor by
    /// Sadoyo's RaptoService when the feature's switch turns on, at launch
    /// included.
    public func startup() {
        if appState == nil {
            // AppState's init defaults startServices to true outside XCTest;
            // it wires the accessibility service, window monitoring, hotkeys,
            // the Desktops Bar, and the mode engine, and it shows Rapto's own
            // onboarding on first run — the same experience as the standalone
            // app, inside Sadoyo.
            appState = AppState()
        }
        appState?.isPaused = false
        isRunning = true
    }

    /// Pauses the runtime: the same path as Rapto's own Pause. Tiling,
    /// snapping, watchers, the bar, and the global hotkeys stop; saved modes
    /// and layouts are untouched.
    public func shutdown() {
        appState?.isPaused = true
        isRunning = false
    }

    /// Rapto's live pause state, for the settings page and the menu.
    public var isPaused: Bool {
        appState?.isPaused ?? true
    }

    /// Routes Rapto's own pause control from Sadoyo's UI.
    public func setPaused(_ paused: Bool) {
        guard let appState else { return }
        appState.isPaused = paused
        isRunning = !paused
    }

    /// Rapto's full settings window content (Guide, General, Behavior,
    /// Appearance, Apps, Shortcuts, Workspaces, What's New, About) for
    /// embedding in Sadoyo's settings page. Nil before the first startup,
    /// so the page shows the switch and permissions first.
    public var settingsRootView: AnyView? {
        guard let appState else { return nil }
        return AnyView(SettingsView().environmentObject(appState))
    }

    /// Opens Rapto's standalone settings window — Rapto's own routing used by
    /// its deep hints and the What's New flow; harmless beside Sadoyo's page,
    /// and it only opens when Rapto's own views ask for it.
    public var accessibilityGranted: Bool {
        appState?.hasAccessibilityPermission ?? AXIsProcessTrusted()
    }
}
