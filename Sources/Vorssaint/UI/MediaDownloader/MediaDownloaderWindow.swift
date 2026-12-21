// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Routes key-down events of the download window to its focused content.
/// The standalone app kept this as a process-wide singleton; Sadoyo scopes
/// one router to the feature's service, shared by its two windows.
final class MediaDownloaderKeyboardRouter {
    var handler: ((NSEvent) -> Bool)?

    func handle(_ event: NSEvent) -> Bool {
        handler?(event) ?? false
    }
}

/// The borderless, spotlight-style window of the ported download window.
/// Key-down events first offer themselves to the feature's keyboard router,
/// exactly as the standalone app's SpotlightWindow did.
final class MediaDownloaderSpotlightWindow: NSWindow {
    private let keyboardRouter: MediaDownloaderKeyboardRouter

    init(contentRect: NSRect,
         styleMask style: NSWindow.StyleMask,
         backing backingStoreType: NSWindow.BackingStoreType,
         defer flag: Bool,
         keyboardRouter: MediaDownloaderKeyboardRouter) {
        self.keyboardRouter = keyboardRouter
        super.init(contentRect: contentRect,
                   styleMask: style,
                   backing: backingStoreType,
                   defer: flag)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        true
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, keyboardRouter.handle(event) {
            return
        }

        super.sendEvent(event)
    }
}
