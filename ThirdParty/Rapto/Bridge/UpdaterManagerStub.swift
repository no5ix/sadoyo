// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Sadoyo: the real Services/UpdaterManager.swift is excluded from the
// vendored build (its whole class lives behind `#if canImport(Sparkle)`, and
// Sparkle is not vendored: a host app owns its own updates). General
// settings, the What's New tab, and the Desktops Bar menu still reference
// UpdaterManager, so this stub keeps those views compiling: updates report as
// unavailable and disabled, mirroring ThirdParty/OpenClip/Bridge/
// AppUpdateManagerStub.swift. Only the members the vendored views touch are
// provided.
import Foundation
import Combine

@MainActor
final class UpdaterManager: NSObject, ObservableObject {
    static let shared = UpdaterManager()

    @Published var automaticChecksEnabled = false
    @Published private(set) var availableUpdateVersion: String?
    @Published private(set) var canCheckForUpdates = false

    /// AppState hands itself in at the end of its init; nothing acts on it.
    weak var appState: AppState?

    private override init() {
        super.init()
    }

    /// Sparkle is not present in the host app.
    func checkForUpdates() {}
}
