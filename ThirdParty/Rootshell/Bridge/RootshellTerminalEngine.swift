// SPDX-License-Identifier: MIT
// Copyright (c) 2024 Mitchell Hashimoto, Ghostty contributors
// SADOYO PATCH: new file (not vendored). Sadoyo's composition root: it boots
// the vendored Ghostty app layer (rootshell's terminal engine) inside Sadoyo's
// process. See ThirdPartyNotices/Rootshell-NOTICE.txt.

import AppKit
import Combine
import GhosttyKit

/// Boots and tears down the vendored Ghostty runtime (the engine rootshell
/// ships) inside Sadoyo, and owns the terminal windows it shows. The whole
/// library's app-global calls land on `NSApplication.shared.delegate`, which
/// Sadoyo conforms to `RootshellAppHooking` on and forwards here.
///
/// The lifecycle mirrors rootshell/Ghostty's own app entry:
/// `ghostty_init` → `Ghostty.App` (config + runtime callbacks) → the C layer
/// wakes the main queue and posts `ghosttyNewWindow`, which the same
/// `TerminalController.newWindow` factory rootshell's AppDelegate uses.
@MainActor
public final class RootshellTerminalEngine: NSObject, GhosttyAppDelegate {
    public static let shared = RootshellTerminalEngine()

    /// True while the Ghostty app instance exists (feature switch on).
    public private(set) var isRunning = false

    /// Ghostty's app instance. Created lazily so reading the hook surface
    /// never bootstraps the engine by itself.
    private(set) var app: Ghostty.App?

    /// App-global undo, e.g. "Close All Windows" undo.
    public let undoManager = ExpiringUndoManager()

    /// The pill overlay's center (update/agent prompts); rootshell's app
    /// layer expects one per app.
    public let pillCenter = PillCenter()

    /// Ghostty only checks this for nil-ness (are we hidden?).
    public var hiddenState: Any? { nil }

    /// The config file this engine loads (written by Sadoyo's settings page).
    private var configPath: String?

    private var newWindowObserver: NSObjectProtocol?
    private var newTabObserver: NSObjectProtocol?
    public private(set) var appearanceOverride: RootshellAppAppearance?
    private var didInitGhostty = false

    private override init() {
        super.init()
    }

    // MARK: - Lifecycle

    /// Boots the Ghostty app. `configPath` is Sadoyo's managed ghostty config
    /// file (created on demand). Idempotent.
    public func start(configPath: String?) {
        guard !isRunning else { return }
        self.configPath = configPath

        // Ghostty's global state must exist before any app/surface call.
        if !didInitGhostty {
            var argc: Int32 = 1
            var argv: [UnsafeMutablePointer<CChar>?] =
                [strdup("sadoyo"), nil]
            defer { argv.forEach { free($0) } }
            let initStatus = argv.withUnsafeMutableBufferPointer {
                ghostty_init(UInt(argc), $0.baseAddress!)
            }
            guard initStatus == GHOSTTY_SUCCESS else {
                Ghostty.logger.critical("ghostty_init failed; rootshell terminal unavailable")
                self.configPath = nil
                return
            }
            didInitGhostty = true
        }

        let app = Ghostty.App(configPath: configPath)
        app.delegate = self
        self.app = app

        // Mirror rootshell/Ghostty's AppDelegate: the C layer posts these
        // notifications for every new window/tab request (including the
        // first window the app asks for at startup).
        let center = NotificationCenter.default
        newWindowObserver = center.addObserver(
            forName: Ghostty.Notification.ghosttyNewWindow,
            object: nil,
            queue: .main
        ) { note in
            MainActor.assumeIsolated {
                let config = note.userInfo?[Ghostty.Notification.NewSurfaceConfigKey]
                    as? Ghostty.SurfaceConfiguration
                _ = TerminalController.newWindow(app, withBaseConfig: config)
            }
        }
        newTabObserver = center.addObserver(
            forName: Ghostty.Notification.ghosttyNewTab,
            object: nil,
            queue: .main
        ) { note in
            MainActor.assumeIsolated {
                guard let surfaceView = note.object as? Ghostty.SurfaceView,
                      let window = surfaceView.window,
                      window.windowController is TerminalController else { return }
                let config = note.userInfo?[Ghostty.Notification.NewSurfaceConfigKey]
                    as? Ghostty.SurfaceConfiguration
                _ = TerminalController.newTab(app, from: window, withBaseConfig: config)
            }
        }

        isRunning = app.app != nil
        if !isRunning {
            teardown()
        }
    }

    /// Closes every terminal window and frees the Ghostty app.
    public func stop() {
        guard isRunning else { return }
        terminalControllers.forEach { $0.closeWindowImmediately() }
        teardown()
    }

    private func teardown() {
        if let observer = newWindowObserver {
            NotificationCenter.default.removeObserver(observer)
            newWindowObserver = nil
        }
        if let observer = newTabObserver {
            NotificationCenter.default.removeObserver(observer)
            newTabObserver = nil
        }
        app?.app = nil
        app = nil
        configPath = nil
        isRunning = false
    }

    // MARK: - Windows

    /// Opens (or fronts) a terminal window. This is the feature's "open"
    /// entry point from settings, the menu, and the hub.
    public func openTerminalWindow() {
        // Boot on demand: enabling the feature starts the engine, but the
        // open entry point must also work right after a cold hub install.
        if !isRunning { start(configPath: configPath) }
        guard let app = app else { return }
        if let window = terminalControllers.first?.window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        _ = TerminalController.newWindow(app)
        NSApp.activate(ignoringOtherApps: true)
    }

    var terminalControllers: [TerminalController] {
        NSApp.windows.compactMap { $0.windowController as? TerminalController }
    }

    public func closeAllTerminalWindows() {
        terminalControllers.forEach { $0.closeWindowImmediately() }
    }

    public func toggleTerminalVisibility() {
        let controllers = terminalControllers
        if let first = controllers.first, first.window?.isVisible == true {
            controllers.forEach { $0.window?.orderOut(nil) }
        } else if !controllers.isEmpty {
            controllers.forEach { $0.window?.orderFront(nil) }
            NSApp.activate(ignoringOtherApps: true)
        } else {
            openTerminalWindow()
        }
    }

    // MARK: - RootshellAppHooking forwards

    public func setSecureInput(_ mode: Ghostty.SetSecureInput) {
        let input = SecureInput.shared
        switch mode {
        case .on: input.global = true
        case .off: input.global = false
        case .toggle: input.global.toggle()
        }
    }

    /// Ghostty applies theme appearance app-wide; Sadoyo scopes it to its
    /// terminal windows so the rest of the menu bar app keeps system style.
    public func setAppearance(_ appearance: RootshellAppAppearance?) {
        appearanceOverride = appearance
        let target: NSAppearance?
        if let appearance {
            target = appearance.nsAppearance
        } else {
            target = app.flatMap { NSAppearance(ghosttyConfig: $0.config) }
        }
        terminalControllers.forEach { $0.window?.appearance = target }
    }

    public func syncFloatOnTopMenu(_ window: NSWindow?) {
        // Sadoyo has no "float on top" menu to sync.
    }

    public func checkForUpdates(_ sender: Any?) {
        // Sadoyo owns application updates.
    }

    /// Sadoyo owns the app menu; Ghostty keybinds reach the terminal through
    /// the surface view's own key handling, so menu-equivalent routing is off.
    public func performGhosttyBindingMenuKeyEquivalent(with event: NSEvent) -> Bool {
        false
    }

    /// Re-reads Sadoyo's config file into the live engine (settings page
    /// writes, then calls this; new windows pick up the new values).
    public func reloadConfig() {
        app?.reloadConfig(soft: false)
    }

    // MARK: - GhosttyAppDelegate

    /// Look up a surface by UUID across every terminal window (rootshell's
    /// own AppDelegate does the same over its windows).
    func findSurface(forUUID uuid: UUID) -> Ghostty.SurfaceView? {
        for window in NSApp.windows {
            guard let controller = window.windowController as? BaseTerminalController else {
                continue
            }
            for surface in controller.surfaceTree where surface.id == uuid {
                return surface
            }
        }
        return nil
    }

    public var ghostty: Ghostty.App {
        guard let app = app else {
            // The hook surface is only consulted while the engine runs; if a
            // late callback races a stop, hand back a throwaway app so the
            // vendored code keeps functioning.
            let app = Ghostty.App(configPath: nil)
            self.app = app
            return app
        }
        return app
    }
}
