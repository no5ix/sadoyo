// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import SwiftUI
import RootshellKit

/// Sadoyo's rootshell terminal feature: it boots the terminal engine rootshell
/// ships (the vendored Ghostty app layer under ThirdParty/Rootshell) inside
/// this app, so terminal windows, splits, themes, and keybinds work the way
/// they do in rootshell, under Sadoyo's menu bar, settings, and window
/// management.
///
/// It follows the repository's one-binding-per-feature rule: FeatureRuntime
/// calls `syncWithPreferences()` at launch and whenever the feature's
/// availability, its switch, or a permission it needs changes. The feature
/// lives in the Features hub (`.rootshell`); installing it and turning its
/// switch on boots the engine immediately and on every later launch. Nothing
/// about the engine runs before the feature is installed, because the binding
/// is the only thing that instantiates this singleton.
///
/// The engine's own app-global surface (Ghostty's `NSApp.delegate` casts) is
/// served by Sadoyo's AppDelegate through `RootshellAppHooking` (see
/// RootshellAppHooks.swift), which forwards every member here.
@MainActor
final class RootshellService: ObservableObject {
    static let shared = RootshellService()

    /// True while the Ghostty engine is alive (windows can be opened).
    @Published private(set) var isRunning = false

    private init() {}

    /// Whether the engine should be running: the feature is installed in the
    /// hub AND its switch is on. Injectable so the rule is testable without
    /// real UserDefaults. Pure (no main-actor state), so it is nonisolated.
    nonisolated static func shouldRun(
        featureInstalled: Bool = AppFeature.rootshell.isAvailable,
        enabled: Bool = UserDefaults.standard.bool(forKey: DefaultsKey.rootshellEnabled)) -> Bool {
        featureInstalled && enabled
    }

    /// The single start/stop decision the runtime and the settings page share.
    func syncWithPreferences() {
        let wanted = Self.shouldRun()
        guard wanted != isRunning else { return }
        if wanted {
            RootshellConfig.writeIfChanged()
            RootshellTerminalEngine.shared.start(configPath: RootshellConfig.fileURL.path)
            isRunning = RootshellTerminalEngine.shared.isRunning
        } else {
            RootshellTerminalEngine.shared.stop()
            isRunning = false
        }
    }

    /// Opens (or fronts) a terminal window.
    func openTerminal() {
        RootshellTerminalEngine.shared.openTerminalWindow()
    }

    /// Persists the settings page's choices and hands the engine the new
    /// config. New windows pick the values up; the engine reload is soft so
    /// live surfaces refresh where ghostty supports it.
    func applyConfigurationChanges() {
        if RootshellConfig.writeIfChanged() {
            RootshellTerminalEngine.shared.reloadConfig()
        }
    }
}
