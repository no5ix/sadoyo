// SPDX-License-Identifier: MIT
// Copyright (c) 2024 Mitchell Hashimoto, Ghostty contributors
// SADOYO PATCH: new file (not vendored). Sadoyo's composition root for the
// vendored Ghostty app layer. See ThirdPartyNotices/Rootshell-NOTICE.txt.

import AppKit
import GhosttyKit

/// The appearance override Ghostty's theme handling asks the host to apply.
/// Ghostty's own AppDelegate nests this in its `Appearance` enum; the vendored
/// call sites use only `.system` and `nil`.
public enum RootshellAppAppearance {
    case system
    case light
    case dark

    public var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// The host-app surface the vendored Ghostty layer needs. Ghostty's macOS
/// app routes ~30 call sites through `NSApplication.shared.delegate as?
/// AppDelegate`; Sadoyo patches those casts to `as? RootshellAppHooking` and
/// its own AppDelegate implements this protocol by forwarding to
/// `RootshellTerminalEngine` (the file next to this one).
/// The protocol is deliberately nonisolated: the vendored layer reaches it
/// from C callbacks and AppKit delegate paths whose Swift isolation story
/// predates this build (upstream modeled it as a plain protocol). Every
/// callback happens on the main thread, so the Sadoyo forwarding layer
/// bridges with `MainActor.assumeIsolated`.
public protocol RootshellAppHooking: AnyObject {
    var ghostty: Ghostty.App { get }
    var undoManager: ExpiringUndoManager? { get }
    var pillCenter: PillCenter { get }
    /// Ghostty's theme override set via `setAppearance`; nil means "use the
    /// configured appearance" (the app delegate's private appearanceOverride).
    var appearanceOverride: RootshellAppAppearance? { get }
    /// Ghostty uses this only as a nil-check (the app is hidden?).
    var hiddenState: Any? { get }
    func closeAllWindows(_ sender: Any?)
    func toggleVisibility(_ sender: Any)
    func toggleQuickTerminal(_ sender: Any)
    func setSecureInput(_ mode: Ghostty.SetSecureInput)
    func setAppearance(_ appearance: RootshellAppAppearance?)
    func checkForUpdates(_ sender: Any?)
    func performGhosttyBindingMenuKeyEquivalent(with event: NSEvent) -> Bool
    func syncFloatOnTopMenu(_ window: NSWindow?)
}
