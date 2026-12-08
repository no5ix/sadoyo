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
        testFingerCountDoubleTaps(suite)
        testMiddleClickArbitration(suite)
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

    // MARK: - Middle-click versus three-finger drag

    private static func testMiddleClickArbitration(_ suite: TestSuite) {
        suite.expect(MultitouchBridge.pressureIndicatesPhysicalPress(1.0),
                     "the raw MTTouch pressure threshold recognizes a deliberate physical press")
        suite.expect(!MultitouchBridge.pressureIndicatesPhysicalPress(0.99),
                     "ordinary touch pressure does not become a physical press")
        suite.expect(!MultitouchBridge.pressureIndicatesPhysicalPress(.nan)
                        && !MultitouchBridge.pressureIndicatesPhysicalPress(10.1),
                     "invalid pressure samples fail closed")

        suite.expect(MiddleClickSupport.physicalPressIsFresh(now: 1.05, sampledAt: 1.0),
                     "a pressure sample immediately before HID mouse-down is accepted")
        suite.expect(!MiddleClickSupport.physicalPressIsFresh(now: 1.10, sampledAt: 1.0),
                     "an old pressure spike cannot convert a later three-finger drag")
        suite.expect(!MiddleClickSupport.physicalPressIsFresh(now: 1.0, sampledAt: 1.01),
                     "a future pressure timestamp fails closed")
        suite.expect(MiddleClickSupport.physicalPressArbitrationWait == 0.02,
                     "HID mouse-down waits only a bounded 20 ms for the raw pressure frame")

        // Verify the raw record layout, not only the threshold helper: +48 is
        // total capacitance, while +52 is the pressure field used for clicks.
        let touches = UnsafeMutableRawPointer.allocate(byteCount: 96 * 3,
                                                       alignment: MemoryLayout<Float>.alignment)
        touches.initializeMemory(as: UInt8.self, repeating: 0, count: 96 * 3)
        defer { touches.deallocate() }
        for index in 0..<3 {
            touches.storeBytes(of: Float(2.0),
                               toByteOffset: index * 96 + 48,
                               as: Float.self)
        }
        suite.expect(!MultitouchBridge.hasPhysicalPress(touches: touches, count: 3),
                     "high capacitance alone cannot be mistaken for a physical press")
        touches.storeBytes(of: Float(1.1), toByteOffset: 52, as: Float.self)
        suite.expect(MultitouchBridge.hasPhysicalPress(touches: touches, count: 3),
                     "the actual MTTouch pressure field qualifies the physical press")
        suite.expect(!MultitouchBridge.hasPhysicalPress(touches: touches, count: 2),
                     "pressure from a non-three-finger contact never qualifies")
        suite.expect(MiddleClickSupport.actionForClick(fingerCount: 3,
                                                       frameAge: 0.01,
                                                       settledFor: 0.05,
                                                       physicalPressDetected: true,
                                                       sinceLastTransformEnd: nil) == .transform,
                     "a settled three-finger Force Touch press is converted to middle click")
        suite.expect(MiddleClickSupport.actionForClick(fingerCount: 3,
                                                       frameAge: 0.01,
                                                       settledFor: 0.05,
                                                       physicalPressDetected: false,
                                                       sinceLastTransformEnd: nil) == .passThrough,
                     "three-finger drag events without physical pressure remain native")
        suite.expect(MiddleClickSupport.actionForClick(fingerCount: 2,
                                                       frameAge: 0.01,
                                                       settledFor: 0.05,
                                                       physicalPressDetected: true,
                                                       sinceLastTransformEnd: nil) == .passThrough,
                     "a non-three-finger press remains native")
        suite.expect(MiddleClickSupport.actionForClick(fingerCount: 3,
                                                       frameAge: 0.01,
                                                       settledFor: 0.02,
                                                       physicalPressDetected: true,
                                                       sinceLastTransformEnd: nil) == .passThrough,
                     "a press arriving with finger touchdown is not mistaken for a physical click")
        suite.expect(MiddleClickSupport.actionForClick(fingerCount: 3,
                                                       frameAge: 0.30,
                                                       settledFor: 0.05,
                                                       physicalPressDetected: true,
                                                       sinceLastTransformEnd: nil) == .passThrough,
                     "stale contact data never transforms an unrelated click")

        suite.expect(MiddleClickSupport.shouldSwallowReleaseBounce(fingerCount: 0,
                                                                   sinceLastTransformEnd: 0.05),
                     "a release-generated primary click is swallowed after a middle click")
        suite.expect(MiddleClickSupport.shouldSwallowReleaseBounce(fingerCount: 2,
                                                                   sinceLastTransformEnd: 0.05),
                     "a release bounce is swallowed while contacts are lifting")
        suite.expect(!MiddleClickSupport.shouldSwallowReleaseBounce(fingerCount: 0,
                                                                    sinceLastTransformEnd: 0.16),
                     "a deliberate follow-up click outside the short bounce window is not swallowed")
        suite.expect(!MiddleClickSupport.shouldSwallowReleaseBounce(fingerCount: 3,
                                                                    sinceLastTransformEnd: 0.05),
                     "the active three-finger press still uses normal click arbitration")
        suite.expect(MiddleClickSupport.actionForClick(fingerCount: 0,
                                                       frameAge: 0,
                                                       settledFor: 0,
                                                       physicalPressDetected: false,
                                                       sinceLastTransformEnd: 0.05) == .swallow,
                     "a release-generated primary click is swallowed after the fingers lift")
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

    // MARK: - The finger-count double taps

    private static func testFingerCountDoubleTaps(_ suite: TestSuite) {
        // The counts are the gesture's identity: an accumulator that recognized
        // any count would fire a shortcut for the other gesture's taps.
        suite.expect(TrackpadGesture.threeFingerDoubleTap.doubleTapFingerCount == 3
                        && TrackpadGesture.fourFingerDoubleTap.doubleTapFingerCount == 4
                        && TrackpadGesture.lookUp.doubleTapFingerCount == nil
                        && TrackpadGesture.closeWindow.doubleTapFingerCount == nil
                        && TrackpadGesture.quitApplication.doubleTapFingerCount == nil,
                     "only the double taps carry a finger count")

        let lookupDefaultsName = "com.vorssaint.tests.trackpad-lookup.\(UUID().uuidString)"
        let lookupDefaults = UserDefaults(suiteName: lookupDefaultsName)!
        defer { lookupDefaults.removePersistentDomain(forName: lookupDefaultsName) }
        lookupDefaults.set(true, forKey: DefaultsKey.trackpadGesturesEnabled)
        lookupDefaults.set(true, forKey: DefaultsKey.trackpadGesturesMiddleClickEnabled)
        suite.expect(TrackpadGestureService.enabledGestures(available: true, defaults: lookupDefaults)
                        .contains(.lookUp),
                     "the Look Up toggle arms the two-finger Smart Zoom remapping")
        lookupDefaults.set(false, forKey: DefaultsKey.trackpadGesturesMiddleClickEnabled)
        suite.expect(!TrackpadGestureService.enabledGestures(available: true, defaults: lookupDefaults)
                        .contains(.lookUp),
                     "turning off Look Up leaves the native Smart Zoom gesture alone")

        // The numbers are the middle-click tap mode's: two features that
        // disagree about what a tap is would make the pad feel broken.
        suite.expect(TrackpadGestureSupport.doubleTapMaxTapDuration == 0.35
                        && TrackpadGestureSupport.doubleTapMovementLimit == 0.03
                        && TrackpadGestureSupport.doubleTapSpreadChangeLimit == 0.04
                        && TrackpadGestureSupport.doubleTapMaxGap == 0.30,
                     "the tap and gap limits are the numbers written in the source")

        var taps = TrackpadGestureSupport.DoubleTapAccumulator(fingers: 3)

        // The native contact stream releases fingers in separate frames. Both
        // finger counts must survive that normal staggered release.
        var staggeredThree = TrackpadGestureSupport.DoubleTapAccumulator(fingers: 3)
        suite.expect(staggeredTap(&staggeredThree, fingers: 3, start: 0, duration: 0.16) == .firstTap
                        && staggeredTap(&staggeredThree, fingers: 3, start: 0.25, duration: 0.16) == .fired,
                     "a three-finger double tap survives one-by-one finger release")
        var staggeredFour = TrackpadGestureSupport.DoubleTapAccumulator(fingers: 4)
        suite.expect(staggeredTap(&staggeredFour, fingers: 4, start: 0, duration: 0.16) == .firstTap
                        && staggeredTap(&staggeredFour, fingers: 4, start: 0.25, duration: 0.16) == .fired,
                     "a four-finger double tap survives one-by-one finger release")

        var pendingFour = TrackpadGestureSupport.DoubleTapAccumulator(fingers: 4)
        _ = pendingFour.consume(fingerCount: 4, geometry: (center: (0.5, 0.5), spread: 0.2), at: 0)
        _ = pendingFour.consume(fingerCount: 0, geometry: nil, at: 0.12)
        suite.expect(pendingFour.hasPendingFirstTap(at: 0.20),
                     "the first four-finger tap remains pending during the double-tap gap")
        _ = pendingFour.consume(fingerCount: 4, geometry: (center: (0.5, 0.5), spread: 0.2), at: 0.30)
        suite.expect(pendingFour.hasPendingFirstTap(at: 0.30),
                     "the second four-finger tap can claim the pending first tap")
        suite.expect(!pendingFour.hasPendingFirstTap(at: 0.50),
                     "a tap beginning after the gap cannot claim the previous tap")

        // The pair: the first tap waits, the second one inside the gap fires.
        suite.expect(tap(&taps, fingers: 3, start: 0, duration: 0.12) == .firstTap,
                     "the first tap of a pair is only the first tap")
        suite.expect(tap(&taps, fingers: 3, start: 0.25, duration: 0.12) == .fired,
                     "the second tap inside the gap sends the shortcut")

        // One firing per gesture: the third tap starts a new pair, so three
        // taps in a row send one shortcut and not two.
        suite.expect(tap(&taps, fingers: 3, start: 0.50, duration: 0.12) == .firstTap,
                     "a third tap does not fire the gesture again")

        // The gap is the whole difference between a double tap and two taps.
        taps.reset()
        suite.expect(tap(&taps, fingers: 3, start: 0, duration: 0.12) == .firstTap,
                     "first tap of the slow pair")
        suite.expect(tap(&taps, fingers: 3, start: 0.60, duration: 0.12) == .firstTap,
                     "a tap after the gap starts a new pair, it does not fire")

        // A touch that lasts is a rest or a press, and it must not be kept as
        // the first half of a pair either.
        taps.reset()
        suite.expect(tap(&taps, fingers: 3, start: 0, duration: 0.50) == .notATap,
                     "a long touch is not a tap")
        suite.expect(tap(&taps, fingers: 3, start: 0.60, duration: 0.12) == .firstTap,
                     "the quick tap after a rest starts a new pair")

        // A swipe is macOS's own (four fingers sideways is a Space switch) and a
        // pinch is Launchpad and show-desktop: neither may send a shortcut.
        taps.reset()
        suite.expect(tap(&taps, fingers: 3, start: 0, duration: 0.12, movement: 0.2) == .notATap,
                     "a swipe is not a tap")
        suite.expect(tap(&taps, fingers: 3, start: 0.25, duration: 0.12) == .firstTap,
                     "the swipe did not fire a shortcut with the tap after it")
        taps.reset()
        suite.expect(tap(&taps, fingers: 3, start: 0, duration: 0.12, spreadChange: 0.2) == .notATap,
                     "a pinch is not a tap")

        // An extra finger invalidates the gesture. A partial lift is normal,
        // but a finger that rejoins after the lift begins is not a clean tap.
        taps.reset()
        suite.expect(tap(&taps, fingers: 3, start: 0, duration: 0.12) == .firstTap,
                     "first tap before the extra finger")
        _ = taps.consume(fingerCount: 4, geometry: (center: (x: 0.5, y: 0.5), spread: 0.1), at: 0.2)
        suite.expect(tap(&taps, fingers: 3, start: 0.30, duration: 0.12) == .firstTap,
                     "a finger that joined breaks the pair")
        taps.reset()
        _ = taps.consume(fingerCount: 3, geometry: (center: (x: 0.5, y: 0.5), spread: 0.1), at: 0)
        _ = taps.consume(fingerCount: 2, geometry: (center: (x: 0.5, y: 0.5), spread: 0.1), at: 0.05)
        suite.expect(taps.consume(fingerCount: 0, geometry: nil, at: 0.10) == .firstTap,
                     "a normal one-by-one finger release is still a tap")

        taps.reset()
        _ = taps.consume(fingerCount: 3, geometry: (center: (x: 0.5, y: 0.5), spread: 0.1), at: 0)
        _ = taps.consume(fingerCount: 2, geometry: (center: (x: 0.5, y: 0.5), spread: 0.1), at: 0.03)
        _ = taps.consume(fingerCount: 3, geometry: (center: (x: 0.5, y: 0.5), spread: 0.1), at: 0.06)
        suite.expect(taps.consume(fingerCount: 0, geometry: nil, at: 0.10) == .notATap,
                     "a finger that lifts and rejoins invalidates the tap")

        // Unreadable touch geometry stands down: a shortcut must never be typed
        // on a touch that was guessed at.
        taps.reset()
        _ = taps.consume(fingerCount: 3, geometry: nil, at: 0)
        suite.expect(taps.consume(fingerCount: 0, geometry: nil, at: 0.10) == .notATap,
                     "a touch whose positions could not be read is not a tap")

        // The two counts are judged apart. A four-finger double tap must not be
        // seen by the three-finger accumulator, and the four-finger one sees it.
        var three = TrackpadGestureSupport.DoubleTapAccumulator(fingers: 3)
        var four = TrackpadGestureSupport.DoubleTapAccumulator(fingers: 4)
        suite.expect(tap(&three, fingers: 4, start: 0, duration: 0.12) == .idle
                        && tap(&three, fingers: 4, start: 0.25, duration: 0.12) == .idle,
                     "the three-finger gesture never fires for four fingers")
        suite.expect(tap(&four, fingers: 4, start: 0, duration: 0.12) == .firstTap
                        && tap(&four, fingers: 4, start: 0.25, duration: 0.12) == .fired,
                     "the four-finger gesture fires on its own taps")

        // A middle-click single tap remains eligible alongside a double tap; the
        // service defers it until the double-tap gap has passed. The radial
        // menu follows the same deferred-single-tap arbitration.
        suite.expect(MiddleClickSupport.tapShouldFire(duration: 0.15, maxMovement: 0.01,
                                                       maxSpreadChange: 0.01,
                                                       exceededFingerCount: false,
                                                       buttonPressedDuring: false,
                                                       positionUnavailable: false,
                                                       tapFingers: 3),
                     "a three-finger tap remains eligible even when macOS three-finger drag is enabled")
        suite.expect(MiddleClickSupport.tapShouldFire(duration: 0.15, maxMovement: 0.01,
                                                      maxSpreadChange: 0.01,
                                                      exceededFingerCount: false,
                                                      buttonPressedDuring: false,
                                                      positionUnavailable: false,
                                                      tapFingers: 4),
                     "the other finger count keeps its middle-click tap")
        suite.expect(!MiddleClickSupport.tapShouldFire(duration: 0.15, maxMovement: 0.08,
                                                        maxSpreadChange: 0.01,
                                                        exceededFingerCount: false,
                                                        buttonPressedDuring: false,
                                                        positionUnavailable: false,
                                                        tapFingers: 3),
                     "a moving three-finger contact is a drag, not a middle-click tap")
        suite.expect(MiddleClickSupport.radialMenuTapFingers(radialMenuWantsTap: true,
                                                             middleClickTapFingers: 0,
                                                             trackpadDoubleTapFingers: [4]) == 4,
                     "the four-finger radial-menu tap remains available alongside the double tap")
        suite.expect(MiddleClickSupport.radialMenuTapFingers(radialMenuWantsTap: true,
                                                             middleClickTapFingers: 0,
                                                             trackpadDoubleTapFingers: [3]) == 4,
                     "a three-finger double tap leaves the four-finger wheel alone")
        suite.expect(MiddleClickSupport.yieldedTapFingers(middleClickTapFingers: 3,
                                                          radialMenuTapFingers: 0,
                                                          trackpadDoubleTapFingers: [3]) == [3]
                        && MiddleClickSupport.yieldedTapFingers(middleClickTapFingers: 0,
                                                                radialMenuTapFingers: 4,
                                                                trackpadDoubleTapFingers: [4]) == [],
                     "only middle-click taps yield; the radial menu tap is deferred instead")
        suite.expect(MiddleClickSupport.yieldedTapFingers(middleClickTapFingers: 3,
                                                          radialMenuTapFingers: 4,
                                                          trackpadDoubleTapFingers: [4]) == []
                        && MiddleClickSupport.yieldedTapFingers(middleClickTapFingers: 4,
                                                                radialMenuTapFingers: 0,
                                                                trackpadDoubleTapFingers: [3]) == [],
                     "a radial-menu tap does not claim the double-tap finger count")
    }

    /// A clean tap whose contacts lift over several frames, as they do on a
    /// physical trackpad rather than all disappearing in one callback.
    @discardableResult
    private static func staggeredTap(_ accumulator: inout TrackpadGestureSupport.DoubleTapAccumulator,
                                     fingers: Int,
                                     start: TimeInterval,
                                     duration: TimeInterval) -> TrackpadDoubleTapOutcome {
        let geometry = (center: (x: Float(0.5), y: Float(0.5)), spread: Float(0.1))
        _ = accumulator.consume(fingerCount: fingers, geometry: geometry, at: start)
        _ = accumulator.consume(fingerCount: fingers, geometry: geometry, at: start + duration * 0.4)
        if fingers > 1 {
            for remaining in stride(from: fingers - 1, through: 1, by: -1) {
                let progress = Double(fingers - remaining) / Double(fingers + 1)
                _ = accumulator.consume(fingerCount: remaining, geometry: nil,
                                         at: start + duration * (0.5 + progress * 0.4))
            }
        }
        return accumulator.consume(fingerCount: 0, geometry: nil, at: start + duration)
    }

    /// One tap: the fingers land, the pad is watched while they rest, and the
    /// pad empties. Returns what the accumulator made of it.
    @discardableResult
    private static func tap(_ accumulator: inout TrackpadGestureSupport.DoubleTapAccumulator,
                            fingers: Int,
                            start: TimeInterval,
                            duration: TimeInterval,
                            movement: Float = 0,
                            spreadChange: Float = 0) -> TrackpadDoubleTapOutcome {
        _ = accumulator.consume(fingerCount: fingers,
                                geometry: (center: (x: 0.5, y: 0.5), spread: 0.1),
                                at: start)
        _ = accumulator.consume(fingerCount: fingers,
                                geometry: (center: (x: 0.5 + movement, y: 0.5), spread: 0.1 + spreadChange),
                                at: start + max(duration - 0.01, 0.005))
        return accumulator.consume(fingerCount: 0, geometry: nil, at: start + duration)
    }
}
