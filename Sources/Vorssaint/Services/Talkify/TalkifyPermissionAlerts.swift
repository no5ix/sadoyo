// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.

import AppKit
import SwiftUI

/// The setup conversation the dictation key has to have with the user.
///
/// Ported from Talkify's `PermissionAlert`. Accessibility is granted in
/// System Settings, and macOS hands a running process a stale answer
/// afterwards: the event tap keeps being refused until the app is launched
/// again. A notice in the island is the wrong place to say that, because it
/// closes while the user is still in System Settings. This is a dialog that
/// waits, names the pane to open, and can relaunch Sadoyo. The words name
/// Sadoyo, because Sadoyo is the application the system grants.
@MainActor
enum TalkifyPermissionAlert {
    /// True while a dialog is on screen, so a second trigger press cannot
    /// stack another one behind it.
    private(set) static var isPresenting = false

    /// Explains how to grant Accessibility after the system prompt was dismissed.
    static func requestAccessibilitySetup() {
        guard !isPresenting else { return }
        let words = TalkifyPermissionStrings.text(L10n.shared.language)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = words.accessibilityTitle
        alert.informativeText = words.accessibilityBody
        alert.addButton(withTitle: words.openSettings)
        alert.addButton(withTitle: words.relaunch)
        alert.addButton(withTitle: words.later)
        switch run(alert) {
        case .alertFirstButtonReturn: openAccessibilitySettings()
        case .alertSecondButtonReturn: relaunch()
        default: break
        }
    }

    /// Shown once the permission reads as granted but the key still cannot be
    /// watched, which only a fresh launch clears.
    static func requestRelaunch() {
        guard !isPresenting else { return }
        let words = TalkifyPermissionStrings.text(L10n.shared.language)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = words.relaunchTitle
        alert.informativeText = words.relaunchBody
        alert.addButton(withTitle: words.relaunch)
        alert.addButton(withTitle: words.later)
        if run(alert) == .alertFirstButtonReturn { relaunch() }
    }

    static func openAccessibilitySettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else { return }
        NSWorkspace.shared.open(url)
    }

    /// Quits and comes back. `createsNewApplicationInstance` is required:
    /// without it macOS activates the copy that is still running instead of
    /// starting the replacement, and terminating only after the new instance
    /// is on its way keeps a gap from swallowing the relaunch.
    static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }

    /// Sadoyo runs as an accessory (no Dock icon), and an accessory app's
    /// alert opens behind whatever the user is looking at. The activation
    /// policy switches for as long as the dialog is up.
    private static func run(_ alert: NSAlert) -> NSApplication.ModalResponse {
        let previous = NSApp.activationPolicy()
        if previous == .accessory { NSApp.setActivationPolicy(.regular) }
        NSApp.activate(ignoringOtherApps: true)
        isPresenting = true
        defer {
            isPresenting = false
            if previous == .accessory { NSApp.setActivationPolicy(.accessory) }
        }
        return alert.runModal()
    }
}
