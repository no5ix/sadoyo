// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Sadoyo: the vendored OpenClip About tab shows Sparkle's update controls.
// Sparkle is not vendored (a host app owns its own updates), so the real
// Platform/AppUpdateManager.swift is excluded from the build and this stub
// keeps the About tab compiling: updates report as unavailable and disabled.
// Only the members AboutTabView.swift touches are provided.
import Foundation
import Combine

@MainActor
public final class AppUpdateManager: NSObject, ObservableObject {
    public static let shared = AppUpdateManager()

    @Published public var automaticallyChecksForUpdates = false
    @Published public var automaticallyDownloadsUpdates = false
    @Published public private(set) var availableUpdateVersion: String?
    @Published public private(set) var availableUpdateReleaseNotes: String?
    @Published public private(set) var availableUpdateReleaseNotesFormat: String?
    @Published public private(set) var hasUpdateReminder = false
    @Published public private(set) var isUpdateStagedForQuitInstall = false
    @Published public private(set) var canCheckForUpdates = false
    @Published public private(set) var lastUpdateCheckDate: Date?

    public override init() {
        super.init()
    }

    /// Sparkle is not present in the host app.
    public var updatesEnabled: Bool { false }
    public var canPresentUpdate: Bool { false }

    public func checkForUpdates() {}
    public func acknowledgeUpdateReminder() {}

    public static func supportsUpdates(bundleIdentifier: String?) -> Bool { false }
}
