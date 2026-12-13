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
    /// Whether a measured reading of the room the strip needs waits for the
    /// shape animation running now.
    ///
    /// The reading arrives when its accessibility read finishes, which can be
    /// inside the spring of a presentation leaving the island. That spring owns
    /// the shape: the measured room lands when the shape has settled into it.
    /// An unanimated move started from the size already on screen lands as a
    /// hitch in the middle of the motion. A presentation of a notice, of a file
    /// leaving the island, of a surface the strip is not, is a request and is
    /// never deferred here - it lands under the island's own rules.
    static func measurementWaitsForSpring(isAnimating: Bool) -> Bool { isAnimating }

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
