// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

enum AppAutoMaximizeSupport {
    /// How long after the launch notification the window is placed. The
    /// original waits 0.4 s, and says why in a comment: run any sooner and the
    /// app's window has often not been created yet.
    static let launchDelay: TimeInterval = 0.4

    /// The original fires exactly once, 0.4 s after launch, and gives up if the
    /// window has not appeared. Heavy apps (the IDEs on this very list, Docker
    /// Desktop) usually have no window that early, so the same window is looked
    /// for a few more times before the feature stops trying. Each attempt is
    /// cheap: it asks one application for its windows.
    static let retryDelays: [TimeInterval] = [0.4, 1.0, 1.8, 3.0]

    /// The applications the original configuration maximizes, by bundle
    /// identifier.
    ///
    /// The original keyed on the localized display name and had to list every
    /// name twice (`Safari` and `Safari浏览器`) to work in both system
    /// languages. A bundle identifier names one application in every language,
    /// so this list carries the same applications by their real identity, and an
    /// app the user installs is added by picking it, not by guessing its name.
    static let defaultBundleIDs: [String] = [
        "com.apple.Terminal",
        "com.microsoft.VSCode",
        "com.jetbrains.WebStorm",
        "com.jetbrains.pycharm",
        "com.jetbrains.CLion",
        "com.jetbrains.intellij",
        "com.jetbrains.intellij.ce",
        "com.jetbrains.rider",
        "com.apple.Safari",
        "com.microsoft.edgemac",
        "com.openai.chat",
        "com.apple.mail",
        "com.apple.Maps",
        "com.apple.Notes",
        "com.apple.Preview",
        "com.apple.ActivityMonitor",
        "com.apple.finder",
        "com.docker.docker",
        "com.spotify.client",
        "com.kingsoft.wpsoffice.mac",
    ]

    /// Applications that keep their own window size on launch no matter what
    /// the list says: the window the user is looking at is not a document, and
    /// making it full screen is the one thing it must not do.
    static let alwaysExcludedBundleIDs: Set<String> = [
        // Login, update, licensing and permission sheets are the windows that
        // launch first in many apps, and none of them is meant to fill a screen.
        "com.apple.CoreAuthAgent",
        "com.apple.LoginWindow",
    ]

    static func sanitizedBundleIDs(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        return raw.compactMap { candidate in
            let id = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty, !id.contains(" "), id.count <= 256, !seen.contains(id) else { return nil }
            seen.insert(id)
            return id
        }
    }

    /// Whether an application's launch should maximize a window.
    static func shouldMaximize(bundleID: String?,
                               enabled: Bool,
                               enabledBundleIDs: [String]) -> Bool {
        guard enabled, let bundleID, !bundleID.isEmpty else { return false }
        if alwaysExcludedBundleIDs.contains(bundleID) { return false }
        return enabledBundleIDs.contains(bundleID)
    }

    /// One window of the launching application, as Accessibility reports it:
    /// its WindowServer id (the identity the placement path addresses) and its
    /// current frame (used only for the "already maximized" test).
    ///
    /// The window-choice policy itself lives in ``AppAutoMaximizeService``,
    /// next to the placement it feeds; the original took "the focused window at
    /// launch + 0.4 s" without asking which application that window belonged to.
    struct CandidateWindow {
        let identifier: CGWindowID
        let frame: CGRect
    }

    /// Whether an Accessibility subrole marks a standard document window.
    ///
    /// A standard window reports `AXStandardWindow` or no subrole at all, and
    /// everything else a window can report (a dialog, a sheet, a help window,
    /// a floating panel, a system dialog) is not the application's window. The
    /// original had no window guard at all, which is exactly why its author had
    /// to drop WeChat from the list: the small video-call window was maximized
    /// too. Requiring `nil` here would have been the opposite mistake: it
    /// rejects every standard window on the Mac and the feature never fires.
    static func isStandardSubrole(_ subrole: String?) -> Bool {
        guard let subrole else { return true }
        return subrole == "AXStandardWindow"
    }

    /// Whether this window may be maximized at all: a minimized window, a
    /// full-screen tile, a dialog, a panel, a sheet, a help window or a
    /// splash-sized window is not "the app's window", and filling a screen with
    /// it is a defect. The title is not consulted: the original maximized
    /// whatever window the application had, and a guard on window titles only
    /// ever rejects the windows it was meant to place.
    static func isMaximizableWindow(frame: CGRect,
                                    isMinimized: Bool,
                                    isFullscreen: Bool,
                                    isStandard: Bool) -> Bool {
        guard !isMinimized, !isFullscreen, isStandard else { return false }
        // A window that already fills its screen needs nothing.
        guard frame.width >= Self.minimumWindowWidth, frame.height >= Self.minimumWindowHeight
        else { return false }
        return true
    }

    /// Below this a window is a panel, a HUD, a mini player, or a splash
    /// screen. No document window of the listed applications starts this small.
    static let minimumWindowWidth: CGFloat = 320
    static let minimumWindowHeight: CGFloat = 200

    /// Whether the window is already at (or within a point of) the frame the
    /// maximization would give it. Repeating the placement on an app that
    /// launches with a full-screen window is a wasted Accessibility write, and
    /// on some apps a visible flicker.
    static func isAlreadyMaximized(window: CGRect, target: CGRect) -> Bool {
        window.width > 0 && window.height > 0
            && abs(window.width - target.width) <= 2
            && abs(window.height - target.height) <= 2
            && abs(window.minX - target.minX) <= 2
            && abs(window.minY - target.minY) <= 2
    }
}
