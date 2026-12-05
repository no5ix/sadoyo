// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// The rules behind the trackpad gestures and the launch-time maximization.
///
/// Both features act on an event stream and on window geometry, so the tests
/// are the whole argument: a circle that fires at 38 degrees, a circle that
/// fires twice, a gesture honoured at a screen edge, a dialog maximized on
/// launch. Each of those is a defect a person can only find by being
/// surprised, and none of them is visible in the source.
enum TrackpadGestureFeatureTests {
    static func run(_ suite: TestSuite) {
        testRotation(suite)
        testZones(suite)
        testEditors(suite)
        testAutoMaximizeRules(suite)
    }

    // MARK: - The circle

    private static func testRotation(_ suite: TestSuite) {
        suite.expect(TrackpadGestureSupport.rotationThresholdDegrees == 38,
                     "the circle is 38 degrees, as configured")
        suite.expect(TrackpadGestureSupport.rotationWindow == 1.0,
                     "the circle is measured over one second")

        // A circle is only a command once it has travelled the whole way, and
        // exactly 38 degrees has not travelled it.
        suite.expect(TrackpadGestureSupport.rotationDecision(summedDegrees: 0) == .accumulating,
                     "no rotation is not a command")
        suite.expect(TrackpadGestureSupport.rotationDecision(summedDegrees: 37) == .accumulating,
                     "37 degrees is still a circle in progress")
        suite.expect(TrackpadGestureSupport.rotationDecision(summedDegrees: 38) == .accumulating,
                     "38 degrees is the threshold, not past it")
        suite.expect(TrackpadGestureSupport.rotationDecision(summedDegrees: 39) == .quitApplication,
                     "counterclockwise quits")
        suite.expect(TrackpadGestureSupport.rotationDecision(summedDegrees: -39) == .closeWindow,
                     "clockwise closes")
        suite.expect(TrackpadGestureSupport.rotationDecision(summedDegrees: -38) == .accumulating,
                     "clockwise needs the whole circle too")

        var accumulator = TrackpadGestureSupport.RotationAccumulator()
        suite.expect(accumulator.consume(degrees: 20, at: 0) == .accumulating,
                     "20 of 38 degrees is nothing yet")
        suite.expect(accumulator.consume(degrees: 20, at: 0.2) == .quitApplication,
                     "40 degrees inside the window fires once")
        // One firing per gesture: the next circle has to travel the threshold
        // from zero, so a continued circle cannot quit twice.
        suite.expect(accumulator.consume(degrees: 20, at: 0.3) == .accumulating,
                     "the buffer is cleared after a firing")
        suite.expect(accumulator.consume(degrees: 20, at: 0.4) == .quitApplication,
                     "a fresh circle fires on its own")

        // Samples older than the window are gone: a slow half-circle over ten
        // seconds is a scroll, not a command.
        accumulator.reset()
        suite.expect(accumulator.consume(degrees: 30, at: 0) == .accumulating,
                     "30 degrees at the start")
        suite.expect(accumulator.consume(degrees: 20, at: 1.5) == .accumulating,
                     "the expired sample does not count towards the next circle")

        // A hand that wobbles back and forth over the pad is not a command.
        accumulator.reset()
        suite.expect(accumulator.consume(degrees: 25, at: 0) == .accumulating, "first wobble")
        suite.expect(accumulator.consume(degrees: -25, at: 0.2) == .accumulating,
                     "a cancelled circle stays cancelled")

        // Garbage in the stream must not fire anything, and must not poison
        // the buffer for the gesture that follows.
        accumulator.reset()
        suite.expect(accumulator.consume(degrees: .nan, at: 0) == .accumulating,
                     "a non-finite rotation is not a command")
        suite.expect(accumulator.consume(degrees: 39, at: 0.1) == .quitApplication,
                     "the buffer still works after a non-finite sample")

        // The two directions are not symmetric in what they do, so a swapped
        // sign is the most dangerous single change to this file.
        suite.expect(TrackpadGestureSupport.RotationAccumulator.decision(for: 100) == .quitApplication,
                     "a big positive sum is the quit direction")
        suite.expect(TrackpadGestureSupport.RotationAccumulator.decision(for: -100) == .closeWindow,
                     "a big negative sum is the close direction")
    }

    // MARK: - Where the pointer was

    private static func testZones(_ suite: TestSuite) {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let second = CGRect(x: 1000, y: 100, width: 800, height: 600)
        suite.expect(TrackpadGestureSupport.edgeBandWidth == 8, "the edge band is 8 points wide")
        suite.expect(TrackpadGestureSupport.edgeBandInset == 88, "the edge band stops 88 points in")

        suite.expect(TrackpadGestureSupport.zone(pointer: CGPoint(x: 500, y: 400),
                                                 screens: [screen, second]) == .open,
                     "the middle of the screen is open")
        suite.expect(TrackpadGestureSupport.zone(pointer: CGPoint(x: 2, y: 400),
                                                 screens: [screen, second]) == .edge,
                     "the left edge is an edge")
        suite.expect(TrackpadGestureSupport.zone(pointer: CGPoint(x: 999, y: 400),
                                                 screens: [screen, second]) == .edge,
                     "the right edge is an edge, on the right screen's border")
        suite.expect(TrackpadGestureSupport.zone(pointer: CGPoint(x: 500, y: 2),
                                                 screens: [screen, second]) == .edge,
                     "the top edge is an edge")
        suite.expect(TrackpadGestureSupport.zone(pointer: CGPoint(x: 500, y: 799),
                                                 screens: [screen, second]) == .edge,
                     "the bottom edge is an edge, past the Dock's usual reach")
        // The inset keeps the corners out of the band, which is where the
        // system's own hot corners live.
        suite.expect(TrackpadGestureSupport.zone(pointer: CGPoint(x: 40, y: 2),
                                                 screens: [screen, second]) == .open,
                     "the top corner is not an edge band")
        suite.expect(TrackpadGestureSupport.zone(pointer: CGPoint(x: 1200, y: 400),
                                                 screens: [screen, second]) == .open,
                     "the second screen is measured in its own frame")
        suite.expect(TrackpadGestureSupport.zone(pointer: CGPoint(x: 2000, y: 2000),
                                                 screens: [screen, second]) == .offScreen,
                     "a pointer on no screen is reported, not guessed")

        // A recognized circle acts only in the open middle. Over an edge the
        // gesture is spent: swallowing the rest of the stream is what keeps a
        // half-circle from reaching an application as a rotation.
        suite.expect(TrackpadGestureSupport.rotationDecision(.quitApplication, zone: .open) == .quitApplication,
                     "counterclockwise in the middle quits")
        suite.expect(TrackpadGestureSupport.rotationDecision(.closeWindow, zone: .open) == .closeWindow,
                     "clockwise in the middle closes")
        suite.expect(TrackpadGestureSupport.rotationDecision(.quitApplication, zone: .edge) == .ignored,
                     "counterclockwise at an edge does nothing")
        suite.expect(TrackpadGestureSupport.rotationDecision(.closeWindow, zone: .offScreen) == .ignored,
                     "a circle off screen does nothing")
        // A gesture in progress is swallowed in every zone, so an application
        // never gets a half-circle to rotate a map with.
        suite.expect(TrackpadGestureSupport.rotationDecision(.accumulating, zone: .edge) == .accumulating,
                     "an unfinished circle is swallowed at an edge")
        suite.expect(TrackpadGestureSupport.rotationDecision(.passThrough, zone: .open) == .passThrough,
                     "an untouched circle is handed to the application")

        // Frames are read in the space the events arrive in: NSScreen's
        // bottom-left origin has to be flipped into CoreGraphics' top-left.
        let flipped = CGRect(x: 0, y: 0, width: 100, height: 50)
        suite.expect(TrackpadGestureSupport.zone(pointer: CGPoint(x: 1, y: 1), screens: [flipped]) == .edge,
                     "the band is cut from the frame the events use")
    }

    // MARK: - The double-tap's target

    private static func testEditors(_ suite: TestSuite) {
        // In an editor a middle click pastes at the caret, so the double-tap
        // has to be the editor's own "open this here".
        suite.expect(TrackpadGestureSupport.isEditorApplication(bundleID: "com.microsoft.VSCode",
                                                                displayName: "Code"),
                     "the code editor is recognized")
        suite.expect(TrackpadGestureSupport.isEditorApplication(bundleID: nil, displayName: "PyCharm"),
                     "a display name is accepted, as the original matched")
        suite.expect(TrackpadGestureSupport.isEditorApplication(bundleID: "com.jetbrains.intellij.ce",
                                                                displayName: nil),
                     "the community edition is its own bundle identifier")
        suite.expect(!TrackpadGestureSupport.isEditorApplication(bundleID: "com.apple.Safari",
                                                                 displayName: "Safari"),
                     "a browser gets the middle click, which is the point of it")
        suite.expect(!TrackpadGestureSupport.isEditorApplication(bundleID: nil, displayName: nil),
                     "an unknown frontmost app is not an editor")
        suite.expect(!TrackpadGestureSupport.isEditorApplication(bundleID: "com.jetbrains.python",
                                                                 displayName: "Notes"),
                     "a name is not matched by substring")
    }

    // MARK: - Maximizing a window at launch

    private static func testAutoMaximizeRules(_ suite: TestSuite) {
        suite.expect(AppAutoMaximizeSupport.launchDelay == 0.4,
                     "the first attempt waits 0.4 s for the window to exist")
        let delays = AppAutoMaximizeSupport.retryDelays
        suite.expect(delays.first == AppAutoMaximizeSupport.launchDelay,
                     "the first retry is the original delay")
        suite.expect(delays == delays.sorted() && Set(delays).count == delays.count,
                     "the retries get later, once each")

        let list = AppAutoMaximizeSupport.sanitizedBundleIDs([
            " com.apple.Safari ", "com.apple.Safari", "", "Has Space",
            "com.apple.Maps", String(repeating: "a", count: 300),
        ])
        suite.expect(list == ["com.apple.Safari", "com.apple.Maps"],
                     "the list is trimmed, deduped, and free of paths: \(list)")

        suite.expect(AppAutoMaximizeSupport.shouldMaximize(bundleID: "com.apple.Terminal",
                                                           enabled: true,
                                                           enabledBundleIDs: AppAutoMaximizeSupport.defaultBundleIDs),
                     "Terminal is on the list the original configured")
        suite.expect(AppAutoMaximizeSupport.shouldMaximize(bundleID: "com.microsoft.VSCode",
                                                           enabled: true,
                                                           enabledBundleIDs: ["com.microsoft.VSCode"]),
                     "an app the user added is honored")
        suite.expect(!AppAutoMaximizeSupport.shouldMaximize(bundleID: "com.microsoft.VSCode",
                                                            enabled: false,
                                                            enabledBundleIDs: ["com.microsoft.VSCode"]),
                     "the switch off means no window is ever touched")
        suite.expect(!AppAutoMaximizeSupport.shouldMaximize(bundleID: "com.apple.Safari",
                                                            enabled: true,
                                                            enabledBundleIDs: []),
                     "an empty list maximizes nothing")
        suite.expect(!AppAutoMaximizeSupport.shouldMaximize(bundleID: nil,
                                                            enabled: true,
                                                            enabledBundleIDs: AppAutoMaximizeSupport.defaultBundleIDs),
                     "an app without a bundle identifier is not maximized")
        suite.expect(!AppAutoMaximizeSupport.shouldMaximize(bundleID: "com.apple.LoginWindow",
                                                            enabled: true,
                                                            enabledBundleIDs: ["com.apple.LoginWindow"]),
                     "a login window is never maximized, list or no list")

        suite.expect(AppAutoMaximizeSupport.defaultBundleIDs.count == Set(AppAutoMaximizeSupport.defaultBundleIDs).count,
                     "the seeded list has no duplicates")
        suite.expect(!AppAutoMaximizeSupport.defaultBundleIDs.contains { $0.contains(" ") },
                     "the seeded list is bundle identifiers, not display names")

        // The subrole rule is the one that decided whether the feature could
        // ever fire: standard windows report AXStandardWindow, and requiring a
        // missing subrole rejected every window on the Mac.
        suite.expect(AppAutoMaximizeSupport.isStandardSubrole(nil),
                     "a window with no subrole is standard")
        suite.expect(AppAutoMaximizeSupport.isStandardSubrole("AXStandardWindow"),
                     "the subrole every standard window reports is standard")
        suite.expect(!AppAutoMaximizeSupport.isStandardSubrole("AXDialog"),
                     "a dialog is not the app's window")
        suite.expect(!AppAutoMaximizeSupport.isStandardSubrole("AXSystemDialog"),
                     "a system dialog is not the app's window")
        suite.expect(!AppAutoMaximizeSupport.isStandardSubrole("AXFloatingWindow"),
                     "a floating panel is not the app's window")
        suite.expect(!AppAutoMaximizeSupport.isStandardSubrole("AXHelpWindow"),
                     "a help window is not the app's window")

        let good = CGRect(x: 100, y: 100, width: 1200, height: 800)
        suite.expect(AppAutoMaximizeSupport.isMaximizableWindow(frame: good, isMinimized: false,
                                                                isFullscreen: false, isStandard: true),
                     "a real document window is placed")
        suite.expect(!AppAutoMaximizeSupport.isMaximizableWindow(frame: good, isMinimized: true,
                                                                 isFullscreen: false, isStandard: true),
                     "a minimized window is never resized")
        suite.expect(!AppAutoMaximizeSupport.isMaximizableWindow(frame: good, isMinimized: false,
                                                                 isFullscreen: true, isStandard: true),
                     "a full screen window needs nothing")
        suite.expect(!AppAutoMaximizeSupport.isMaximizableWindow(frame: good, isMinimized: false,
                                                                 isFullscreen: false, isStandard: false),
                     "a panel, sheet, help window or HUD is left alone")
        suite.expect(!AppAutoMaximizeSupport.isMaximizableWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 180),
                                                                 isMinimized: false, isFullscreen: false,
                                                                 isStandard: true),
                     "a splash-sized window is not the app's window")
        // The title is not consulted: the original maximized whatever window the
        // application had, and a title guard only ever rejected the windows it
        // was meant to place.
        suite.expect(AppAutoMaximizeSupport.isMaximizableWindow(frame: good, isMinimized: false,
                                                                isFullscreen: false, isStandard: true),
                     "a window is judged by its frame and subrole, not its title")

        suite.expect(AppAutoMaximizeSupport.isAlreadyMaximized(window: good, target: good),
                     "an already full window is left alone")
        suite.expect(AppAutoMaximizeSupport.isAlreadyMaximized(window: good.insetBy(dx: 1, dy: 1),
                                                               target: good),
                     "one point off is close enough")
        suite.expect(!AppAutoMaximizeSupport.isAlreadyMaximized(window: good.insetBy(dx: 200, dy: 200),
                                                                target: good),
                     "a half-width window is not maximized")
        suite.expect(!AppAutoMaximizeSupport.isAlreadyMaximized(window: .zero, target: good),
                     "a window with no size is not maximized")
    }
}
