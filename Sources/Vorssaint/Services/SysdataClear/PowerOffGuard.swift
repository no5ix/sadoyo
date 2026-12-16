// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Adapted from "System Data Unpacked" v0.3.7 (MIT License,
// Copyright (c) 2026 Yigit Can Polat); see ThirdPartyNotices.
//
// Upstream was its own app and delayed its own termination until the
// shutdown finished. Sadoyo owns this process's lifecycle, so only the
// power-off side of the guard is kept: the simctl call on willPowerOff.

import AppKit

/// Shuts booted simulators down when the Mac starts to power off.
///
/// A booted simulator's `launchd_sim` ignores SIGTERM, so launchd waits its
/// full 33 second exit timeout before killing it and the whole shutdown
/// stalls for that long. Sadoyo is a login item, so it is around to run
/// `simctl shutdown all` the moment loginwindow announces the power off.
@MainActor
final class SysdataClearPowerOffGuard {
    static let shared = SysdataClearPowerOffGuard()

    static let preferenceKey = "sysdataClearShutsDownSimulatorsAtPowerOff"

    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: preferenceKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: preferenceKey) }
    }

    private var shutdownTask: Task<Void, Never>?
    private var started = false

    private init() {}

    /// Registers the power-off observer once, the first time Sysdata Clear
    /// is opened and the feature's switch is on.
    func start() {
        guard !started else { return }
        started = true
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(workspaceWillPowerOff),
            name: NSWorkspace.willPowerOffNotification,
            object: nil
        )
    }

    @objc private func workspaceWillPowerOff(_ notification: Notification) {
        guard Self.isEnabled, shutdownTask == nil else { return }
        shutdownTask = Task {
            _ = try? await SysdataClearShell.run("/usr/bin/xcrun", ["simctl", "shutdown", "all"])
        }
    }
}
