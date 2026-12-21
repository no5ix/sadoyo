// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Sadoyo: RaptoApp.swift (the @main entry, the MenuBarExtra scene,
// MenuBarView, and RaptoAppDelegate) is excluded from the vendored build —
// Sadoyo owns the app, the menu bar, and the `rapto://` URL handling stays
// with it. AppState.swift's init ends with `RaptoAppDelegate.shared?.attach(
// appState: self)`, so this minimal delegate keeps that compiling: the
// standalone-only queueing of `rapto://` deep links is not part of the
// embedded feature (Sadoyo registers no `rapto://` scheme), so attach is a
// no-op.
import AppKit

@MainActor
final class RaptoAppDelegate: NSObject, NSApplicationDelegate {
    static weak var shared: RaptoAppDelegate?

    private weak var appState: AppState?

    override init() {
        super.init()
        Self.shared = self
    }

    func attach(appState: AppState) {
        self.appState = appState
    }
}
