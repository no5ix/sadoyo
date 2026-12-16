// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Opens the Sysdata Clear window: the System Data breakdown imported from
/// "System Data Unpacked" v0.3.7. One shared window, like the app's other
/// tool panels; the scan model lives here so closing and reopening reuses
/// the measurements.
@MainActor
final class SysdataClearWindowController: NSWindowController, NSWindowDelegate {
    static let shared = SysdataClearWindowController()

    let model = SysdataClearScanModel()

    private init() {
        let hosting = NSHostingController(
            rootView: SysdataClearMenuView().environment(model)
        )
        let window = NSWindow(contentViewController: hosting)
        // Resizable: the panel opens at the SwiftUI ideal (2× the upstream
        // menu width) and follows the drag.
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.title = SysdataClearL("System Data")
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        window.delegate = self
        SysdataClearPowerOffGuard.shared.start()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Shows the window front and centre, re-running the scan only when the
    /// model has never measured anything (the view's own .task decides). The
    /// categories fold back up: every opening starts collapsed.
    func show() {
        model.expandedCategories.removeAll()
        window?.center()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        // The view's scan task is tied to the hosting view; tearing the view
        // down on close cancels it, so a hidden window never keeps walking
        // the disk.
    }
}
