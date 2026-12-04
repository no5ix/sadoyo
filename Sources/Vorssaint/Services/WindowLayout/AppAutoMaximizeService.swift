// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// Maximizing an application's first window as it launches, for the
/// applications the user picks on the Window Management page.
///
/// The original was a global application watcher, a 0.4 s timer, and
/// "maximize the focused window", with no idea which application that window
/// belonged to. That is preserved in shape (one launch, one placement, a delay
/// so the window exists) and fixed in substance: the window must belong to the
/// application that launched, that application must own the front, and the
/// window must be a document window rather than a sheet, a panel, a mini
/// player, or a window that is already full screen.
///
/// The placement is not a second maximizer. It runs
/// ``WindowLayoutService/apply(_:)`` with `.maximize`, the same placement, the
/// same gaps, margins and Stage Manager rules, the same settle-and-verify path
/// and the same restore history a shortcut uses, so this feature cannot
/// disagree with the Window Management shortcuts about what "maximized" means
/// on this Mac. Requires Accessibility, and does nothing without it.
final class AppAutoMaximizeService: ObservableObject {
    static let shared = AppAutoMaximizeService()

    @Published private(set) var isRunning = false
    /// The applications this feature was asked to maximize, for Settings.
    @Published private(set) var watchedBundleIDs: [String] = []

    private var observer: Any?
    /// Pids with a launch placement in flight, so a repeated launch
    /// notification (relaunch, a second instance, a login-item bounce) replaces
    /// the schedule instead of stacking a second placement on the same app.
    private var pending: [pid_t: PendingPlacement] = [:]

    private struct PendingPlacement {
        let token: Int
        let bundleID: String
        var attempt: Int
    }

    private var nextToken = 0
    private var work: [pid_t: DispatchWorkItem] = [:]

    private init() {}

    func syncWithPreferences() {
        let enabled = AppFeature.windowLayout.isAvailable
            && UserDefaults.standard.bool(forKey: DefaultsKey.appAutoMaximizeEnabled)
        let bundleIDs = AppAutoMaximizeApps.current()
        watchedBundleIDs = bundleIDs
        if enabled {
            start(bundleIDs: bundleIDs)
        } else {
            stop()
        }
    }

    /// Force-stops everything regardless of preference: Cleaning Mode and the
    /// permission reset must not leave a placement about to land on a window.
    func suspend() { stop() }

    // MARK: - Lifecycle

    private func start(bundleIDs: [String]) {
        if observer == nil {
            observer = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didLaunchApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey]
                        as? NSRunningApplication else { return }
                self?.applicationLaunched(app)
            }
        }
        isRunning = true
    }

    private func stop() {
        if let observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            self.observer = nil
        }
        for item in work.values { item.cancel() }
        work.removeAll()
        pending.removeAll()
        isRunning = false
    }

    // MARK: - Launch

    private func applicationLaunched(_ app: NSRunningApplication) {
        // The service only runs with the feature switched on, Accessibility
        // granted, and the Window Management page installed, so `isRunning`
        // carries the enabled answer here.
        guard isRunning, AXIsProcessTrusted() else { return }
        let bundleIDs = AppAutoMaximizeApps.current()
        guard AppAutoMaximizeSupport.shouldMaximize(bundleID: app.bundleIdentifier,
                                                    enabled: isRunning,
                                                    enabledBundleIDs: bundleIDs) else { return }
        // A launch notification for a process that is already gone, and an app
        // that quit between the notification and here, both stop at once.
        guard !app.isTerminated else { cancel(pid: app.processIdentifier); return }

        // Replace any schedule this pid still owns: the newest launch is the
        // launch the user is looking at.
        let pid = app.processIdentifier
        cancel(pid: pid)
        nextToken += 1
        pending[pid] = PendingPlacement(token: nextToken, bundleID: app.bundleIdentifier ?? "", attempt: 0)
        schedule(pid: pid, attempt: 0)
    }

    private func cancel(pid: pid_t) {
        work[pid]?.cancel()
        work[pid] = nil
        pending[pid] = nil
    }

    private func schedule(pid: pid_t, attempt: Int) {
        let delays = AppAutoMaximizeSupport.retryDelays
        guard attempt < delays.count else { cancel(pid: pid); return }
        let item = DispatchWorkItem { [weak self] in
            self?.attemptPlacement(pid: pid, attempt: attempt)
        }
        work[pid] = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delays[attempt], execute: item)
    }

    private func attemptPlacement(pid: pid_t, attempt: Int) {
        guard let placement = pending[pid], placement.attempt == attempt else { return }
        guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else {
            cancel(pid: pid)
            return
        }
        // A window is only maximized for the application the user is looking
        // at. A launch that has not taken focus yet has no window to place:
        // trying then is how the original ended up resizing the app before it.
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
            schedule(pid: pid, attempt: attempt + 1)
            return
        }
        guard !AppAutoMaximizeSupport.alwaysExcludedBundleIDs.contains(placement.bundleID) else {
            cancel(pid: pid)
            return
        }
        if let window = Self.firstLaunchWindow(of: app),
           !AppAutoMaximizeSupport.isAlreadyMaximized(window: window.frame,
                                                      target: Self.maximizeTarget(for: window.frame)) {
            // The same placement a Window Management shortcut gives, on the
            // window the layout service reports as focused.
            let result = WindowLayoutService.shared.apply(.maximize)
            if case .success = result {
                cancel(pid: pid)
                return
            }
        }
        schedule(pid: pid, attempt: attempt + 1)
    }

    // MARK: - Window choice

    /// The window of a launching application that stands for it, through
    /// Accessibility: the focused window first, else the main window, else the
    /// largest standard window. Only windows of `app` are considered.
    private static func firstLaunchWindow(of app: NSRunningApplication)
        -> AppAutoMaximizeSupport.CandidateWindow? {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.25)
        let ordered = [kAXFocusedWindowAttribute, kAXMainWindowAttribute, kAXWindowsAttribute]
        var seen = Set<CGWindowID>()
        for attribute in ordered {
            var raw: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, attribute as CFString, &raw) == .success,
                  let raw else { continue }
            let candidates: [AXUIElement]
            if CFGetTypeID(raw) == AXUIElementGetTypeID() {
                candidates = [raw as! AXUIElement]
            } else if let array = raw as? [AXUIElement] {
                candidates = array
            } else {
                continue
            }
            for window in candidates {
                // The window's WindowServer id, through the switcher's own
                // resolver: the placement path identifies windows that way, so
                // this feature cannot name a window the layout service will not
                // find.
                guard let windowID = AXWindowResolver.windowID(for: window),
                      !seen.contains(windowID) else { continue }
                seen.insert(windowID)
                guard let frame = Self.frame(of: window) else { continue }
                let title = Self.stringAttribute(window, kAXTitleAttribute) ?? ""
                // A window with no subrole is a standard window in every toolkit
                // that reports one; a dialog, a sheet, a help window and a
                // floating panel all report a subrole.
                let standard = Self.stringAttribute(window, kAXSubroleAttribute) == nil
                guard !AppAutoMaximizeSupport.isExcludedTitle(title),
                      AppAutoMaximizeSupport.isMaximizableWindow(
                          frame: frame,
                          isMinimized: Self.boolAttribute(window, kAXMinimizedAttribute),
                          isFullscreen: Self.boolAttribute(window, "AXFullScreen"),
                          isStandard: standard,
                          title: title
                      ) else { continue }
                return AppAutoMaximizeSupport.CandidateWindow(identifier: windowID, frame: frame)
            }
        }
        return nil
    }

    /// The frame `.maximize` gives this window: its screen's usable frame,
    /// which is what the layout service fills (less the gaps the user set).
    /// Used only for the "already there" test.
    private static func maximizeTarget(for frame: CGRect) -> CGRect {
        let screens = NSScreen.screens
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let screen = screens.first { $0.frame.contains(center) } ?? screens.first
        return screen?.visibleFrame ?? frame
    }

    // MARK: - Accessibility reads

    private static func frame(of element: AXUIElement) -> CGRect? {
        guard let position = attribute(element, kAXPositionAttribute),
              let size = attribute(element, kAXSizeAttribute) else { return nil }
        var point = CGPoint.zero
        var dimension = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
              AXValueGetValue(size as! AXValue, .cgSize, &dimension) else { return nil }
        return CGRect(origin: point, size: dimension)
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func stringAttribute(_ element: AXUIElement, _ name: String) -> String? {
        attribute(element, name) as? String
    }

    private static func boolAttribute(_ element: AXUIElement, _ name: String) -> Bool {
        (attribute(element, name) as? NSNumber)?.boolValue ?? false
    }
}
