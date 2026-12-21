// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import RootshellKit

/// Sadoyo's answer to the vendored Ghostty layer's app-global surface. The
/// library routes its `NSApplication.shared.delegate` casts to
/// `RootshellAppHooking`; Sadoyo's AppDelegate is the process delegate, so it
/// conforms here and forwards every member to the rootshell engine. Ghostty
/// only ever calls these from the main thread (AppKit callbacks), so
/// `MainActor.assumeIsolated` is the honest bridge into the engine.
extension AppDelegate: RootshellAppHooking {
    var ghostty: Ghostty.App {
        MainActor.assumeIsolated { RootshellTerminalEngine.shared.ghostty }
    }

    var undoManager: ExpiringUndoManager? {
        MainActor.assumeIsolated { RootshellTerminalEngine.shared.undoManager }
    }

    var pillCenter: PillCenter {
        MainActor.assumeIsolated { RootshellTerminalEngine.shared.pillCenter }
    }

    var hiddenState: Any? {
        nil
    }

    var appearanceOverride: RootshellAppAppearance? {
        MainActor.assumeIsolated { RootshellTerminalEngine.shared.appearanceOverride }
    }

    func closeAllWindows(_ sender: Any?) {
        MainActor.assumeIsolated { RootshellTerminalEngine.shared.closeAllTerminalWindows() }
    }

    func toggleVisibility(_ sender: Any) {
        MainActor.assumeIsolated { RootshellTerminalEngine.shared.toggleTerminalVisibility() }
    }

    /// Sadoyo has no drop-down quick terminal; the keybind opens a window.
    func toggleQuickTerminal(_ sender: Any) {
        MainActor.assumeIsolated { RootshellTerminalEngine.shared.openTerminalWindow() }
    }

    func setSecureInput(_ mode: Ghostty.SetSecureInput) {
        MainActor.assumeIsolated { RootshellTerminalEngine.shared.setSecureInput(mode) }
    }

    func setAppearance(_ appearance: RootshellAppAppearance?) {
        MainActor.assumeIsolated { RootshellTerminalEngine.shared.setAppearance(appearance) }
    }

    /// Sadoyo owns application updates.
    func checkForUpdates(_ sender: Any?) {}

    /// Sadoyo owns the app menu; Ghostty keybinds reach the terminal through
    /// the surface's own key handling.
    func performGhosttyBindingMenuKeyEquivalent(with event: NSEvent) -> Bool {
        false
    }

    func syncFloatOnTopMenu(_ window: NSWindow?) {}
}
