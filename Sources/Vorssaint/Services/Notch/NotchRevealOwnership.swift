// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// How the content of a presentation enters or leaves the shape it is drawn
/// in. `depart` keeps the leaving content on screen while the shape closes
/// around it, fading out before the next content takes its place.
enum NotchContentTransition { case none, reveal, dismiss, depart, replace }

/// Who owns the island's shape while a shape animation runs.
///
/// A shape animation - a reveal, or an expansion growing from the settled
/// island, as every presentation including Talkify's dictation opens - owns
/// that shape for the length of its spring. A measurement of the shape's own
/// room lands during it: the room of a display the island has just moved to is
/// measured a beat after the move, and a menu-bar appearance change is measured
/// on a timer. A measurement that settles the shape mid-spring paints the
/// expanded island for a frame and cancels the spring - the flash that once
/// greeted the first dictation on a display the island had just moved to, and
/// why the second dictation on that display, whose room is already measured,
/// was clean. A measurement waits for the spring, and a retarget of a shape
/// already moving carries the motion on at the speed it had.
enum NotchRevealOwnership {
    /// Whether a measurement of the room the strip needs yields to the shape
    /// animation whose spring is running: keep the measurement's size and
    /// geometry, and let the spring's own settle apply them.
    ///
    /// The measurement arrives when its accessibility read finishes, which can
    /// be inside the spring of a presentation leaving the island. That spring
    /// owns the shape and settles at the room just measured; an unanimated move
    /// started from the size on screen lands as a hitch in the middle of the
    /// motion, and a second spring asked for at the settle moves the island
    /// twice. Only a request that measures the strip's room defers: a notice, a
    /// file leaving a drag, a surface the strip is not, and every request that
    /// brings its own animation, a reveal, a hide, or a content transition are
    /// applied as asked.
    static func measurementYieldsToShapeAnimation(isAnimating: Bool, measuring: Bool) -> Bool {
        isAnimating && measuring
    }

    /// Whether a measured reading of the room the strip needs animates the island.
    ///
    /// A measurement arrives when its accessibility read finishes, so it can land
    /// inside a spring already drawing the shape. Asked for on its own the strip's
    /// new room animates, because a strip gaining a menu bar room moves. While a
    /// spring owns the shape the reading is neutral, and that spring settles at
    /// the room just measured.
    static func measurementAnimates(isAnimating: Bool, animates: Bool) -> Bool {
        animates && !isAnimating
    }

    /// When an installed shape animation starts, as Core Animation times it.
    ///
    /// A motion already on screen is timed from the moment it reached the screen,
    /// and a floating control withdrawal begins once the control has left. Every
    /// other motion is stamped with the moment it is installed: an unstamped
    /// animation reports a begin time of 0, which is read as a motion that has not
    /// reached the screen, so a retarget arriving inside it is refused and the
    /// shape starts a second spring from the size already on screen. That is the
    /// stall these springs were built to prevent - a closing dictation restarting
    /// its own collapse because a reading arrived halfway down its spring.
    static func shapeAnimationBeginTime(carriedBegin: CFTimeInterval?, withdrawing: CFTimeInterval?,
                                        at time: CFTimeInterval) -> CFTimeInterval {
        carriedBegin ?? withdrawing ?? time
    }
}
