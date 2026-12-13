// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Who owns the island's shape while a shape animation runs.
///
/// The rules protect the frames of a shape already moving. A dictation's
/// collapse, a strip's menu-bar room measured a beat after the app it pasted
/// into took the menu bar, and the reveal of an island on a display it has just
/// moved to all arrive as requests into a shape that is mid-spring. Each is
/// answered so the shape keeps its frames: a measured room is left to the spring
/// that owns the shape and settles with it, a retarget carries on at the
/// island's speed instead of starting a second spring from the size on screen,
/// and the springs the island installs are stamped so a retarget can read the
/// motion already on screen.
struct NotchRevealOwnershipTests {
    static func run(_ suite: TestSuite) {
        measuredRoomYieldsToTheSpring(suite)
        measuredRoomAtRestLandsAsksed(suite)
        onlyTheMeasuredRoomYields(suite)
        measuredRoomIsNeutralMidSpring(suite)
        measuredRoomAnimatesAtRest(suite)
        everyShapeAnimationIsStampedWithItsStart(suite)
    }

    /// The strip's menu-bar room is answered when its accessibility read
    /// finishes, which can be inside the spring of a dictation leaving the
    /// island. A dictation whose paste made a new app own the menu bar restarted
    /// its own collapse for that reading; the spring settles at the room
    /// instead, and the closing island keeps its frames.
    private static func measuredRoomYieldsToTheSpring(_ suite: TestSuite) {
        suite.expect(NotchRevealOwnership.measurementYieldsToShapeAnimation(isAnimating: true, measuring: true),
                     "a measured room that arrives mid-spring is left to the spring that owns the shape")
    }

    /// With no spring running, the strip owns its own room and takes it as asked.
    private static func measuredRoomAtRestLandsAsksed(_ suite: TestSuite) {
        suite.expect(!NotchRevealOwnership.measurementYieldsToShapeAnimation(isAnimating: false, measuring: true),
                     "a measured room with the shape at rest lands at once")
    }

    /// The yield belongs to the measurement alone. A notice placed while the
    /// island is moving, a file leaving a drag the island was drawing, a surface
    /// the strip is not, and every request that brings its own animation are not
    /// measurements: a swallowed request keeps an animation nobody asked for,
    /// and leaves the island at a size its own state has already moved past.
    private static func onlyTheMeasuredRoomYields(_ suite: TestSuite) {
        suite.expect(!NotchRevealOwnership.measurementYieldsToShapeAnimation(isAnimating: true, measuring: false),
                     "an ordinary request is applied while a shape animation runs, as asked")
    }

    /// A measured reading of the room the strip needs stays neutral while a
    /// spring owns the shape: the spring already running is the one that moves.
    private static func measuredRoomIsNeutralMidSpring(_ suite: TestSuite) {
        suite.expect(!NotchRevealOwnership.measurementAnimates(isAnimating: true, animates: true),
                     "a strip room measured inside a closing spring does not restart it")
        suite.expect(!NotchRevealOwnership.measurementAnimates(isAnimating: true, animates: false),
                     "a shrinking reading stays neutral mid-spring")
    }

    /// With no spring running the strip owns its own room: a strip that gains a
    /// menu bar's worth of room moves to it, and a strip that loses one settles
    /// into it.
    private static func measuredRoomAnimatesAtRest(_ suite: TestSuite) {
        suite.expect(NotchRevealOwnership.measurementAnimates(isAnimating: false, animates: true),
                     "a strip that gains room at rest grows to it")
        suite.expect(!NotchRevealOwnership.measurementAnimates(isAnimating: false, animates: false),
                     "a strip that loses room settles into it")
    }

    /// Only a motion already on screen is timed from the moment it reached the
    /// screen. Every other motion is stamped with the moment it is installed, so
    /// a request arriving inside it carries on at the island's speed instead of
    /// starting a second spring from the size on screen.
    private static func everyShapeAnimationIsStampedWithItsStart(_ suite: TestSuite) {
        suite.expect(NotchRevealOwnership.shapeAnimationBeginTime(carriedBegin: 40, withdrawing: nil, at: 60) == 40,
                     "a motion carried on screen keeps the moment it reached the screen")
        suite.expect(NotchRevealOwnership.shapeAnimationBeginTime(carriedBegin: nil, withdrawing: 75, at: 60) == 75,
                     "a floating control's withdrawal begins once the control has left")
        let stamped = NotchRevealOwnership.shapeAnimationBeginTime(carriedBegin: nil, withdrawing: nil, at: 60)
        suite.expect(stamped == 60, "an ordinary spring is stamped with the moment it is installed")
        suite.expect(stamped > 0, "a stamped spring reports a begin time a retarget can carry on from")
    }
}
