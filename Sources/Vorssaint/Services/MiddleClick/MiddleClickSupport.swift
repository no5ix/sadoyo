// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// What to do with an incoming physical trackpad press.
enum MiddleClickClickAction: Equatable {
    case transform
    case passThrough
    /// A second synthesized click right on the heels of a transformed one
    /// (tap-to-click fires an extra click as the fingers release): passing it
    /// through would open in the same tab, transforming it would open a
    /// second tab, so it is dropped.
    case swallow
}

enum MiddleClickSupport {
    /// How recent the last contact frame must be for its finger count to
    /// describe "now". Frames stream continuously while fingers touch the
    /// trackpad, so anything older means the fingers already lifted.
    static let fingerFreshness: TimeInterval = 0.25

    /// The fingers must have been resting this long before the press: a
    /// click that arrives together with the last finger's touchdown is a
    /// synthesized tap-to-click, not a press (a real press needs the fingers
    /// on the pad before the force builds up).
    static let minimumSettle: TimeInterval = 0.04

    /// Window after a transformed click in which another qualifying click is
    /// treated as a synthesizer bounce and dropped.
    static let repeatGuard: TimeInterval = 0.30
    /// Release-generated tap-to-click duplicates arrive immediately after
    /// the transformed physical click; keep this shorter than the general
    /// repeated-click guard so a deliberate follow-up click is not lost.
    static let releaseBounceGuard: TimeInterval = 0.15

    /// Physical presses need a larger movement dead zone than light taps:
    /// tiny centroid shifts while the fingers settle are normal and must not
    /// turn an intended middle click into a native left click.
    static let physicalDragMovementLimit: Float = 0.06

    /// A drag can cross its movement threshold after the physical press has
    /// already been seen. In that case the service rolls the middle down back
    /// into the original primary drag sequence.
    static func shouldRestorePrimaryDrag(maxMovement: Float) -> Bool {
        maxMovement > physicalDragMovementLimit
    }

    /// A trackpad may emit a second primary click as the contacts release.
    /// Suppress that release-generated click even when the fingers have
    /// already lifted and the current contact count is no longer three.
    static func shouldSwallowReleaseBounce(fingerCount: Int,
                                           sinceLastTransformEnd: TimeInterval?) -> Bool {
        guard fingerCount != 3,
              let sinceLastTransformEnd,
              sinceLastTransformEnd >= 0,
              sinceLastTransformEnd < releaseBounceGuard else { return false }
        return true
    }

    /// Decides what an incoming press becomes. Only a settled three-finger
    /// press counts; taps, swipes and resting fingers must never click. The
    /// settle guard keeps the beginning of a three-finger drag with macOS.
    static func actionForClick(fingerCount: Int,
                               frameAge: TimeInterval,
                               settledFor: TimeInterval,
                               maxMovement: Float,
                               maxSpreadChange: Float,
                               positionUnavailable: Bool,
                               sinceLastTransformEnd: TimeInterval?) -> MiddleClickClickAction {
        if shouldSwallowReleaseBounce(fingerCount: fingerCount,
                                      sinceLastTransformEnd: sinceLastTransformEnd) {
            return .swallow
        }
        guard fingerCount == 3, frameAge >= 0, frameAge <= fingerFreshness,
              !positionUnavailable,
              maxMovement <= physicalDragMovementLimit,
              maxSpreadChange <= tapSpreadChangeLimit else {
            return .passThrough
        }
        if let sinceLastTransformEnd, sinceLastTransformEnd >= 0,
           sinceLastTransformEnd < repeatGuard {
            return .swallow
        }
        guard settledFor >= minimumSettle else { return .passThrough }
        return .transform
    }

    // MARK: - Tap to middle click (issue #161, opt-in)

    /// A touch that lasts longer than this is a drag or a rest, not a tap.
    static let tapMaxDuration: TimeInterval = 0.35

    /// How far the fingers' average position may travel (normalized trackpad
    /// units, 0...1 across the pad) before the touch counts as a swipe. Space
    /// switching and Mission Control travel far past this.
    static let tapMovementLimit: Float = 0.03

    /// How much the fingers' spread (mean distance from their centroid) may
    /// change before the touch counts as a pinch. A pinch or spread keeps the
    /// centroid still, so the movement limit alone would let Launchpad and
    /// show-desktop gestures fire a phantom middle click.
    static let tapSpreadChangeLimit: Float = 0.04

    /// Briefly ignore tap candidates after ordinary typing so incidental
    /// trackpad contact cannot move focus while the user is entering text.
    static let tapKeyboardIdle: TimeInterval = 0.5

    /// Decides whether a finished touch was a deliberate tap. A three-finger
    /// tap remains available even when macOS three-finger drag is enabled:
    /// duration, movement and spread distinguish a tap from a drag.
    ///
    /// This checks whether a contact sequence is a clean, stationary tap.
    /// Arbitration with a configured double tap happens after recognition:
    /// MiddleClickService defers the single click through the double-tap gap,
    /// and the second tap cancels it before the shortcut is sent.
    static func tapShouldFire(duration: TimeInterval,
                              maxMovement: Float,
                              maxSpreadChange: Float,
                              exceededFingerCount: Bool,
                              buttonPressedDuring: Bool,
                              positionUnavailable: Bool,
                              tapFingers: Int,
                              secondsSinceLastKeyDown: TimeInterval = .infinity) -> Bool {
        guard tapFingers == 3 || tapFingers == 4 else { return false }
        guard !exceededFingerCount, !buttonPressedDuring, !positionUnavailable else { return false }
        guard secondsSinceLastKeyDown >= tapKeyboardIdle else { return false }
        guard duration > 0, duration <= tapMaxDuration else { return false }
        guard maxMovement <= tapMovementLimit else { return false }
        guard maxSpreadChange <= tapSpreadChangeLimit else { return false }
        return true
    }

    /// The finger count whose tap opens the radial menu, or 0 for none. Only
    /// four fingers: three-finger taps are available to middle click and
    /// double-tap shortcuts, while four fingers remain the radial-menu gesture. A
    /// four-finger trackpad double tap can coexist with it: the service delays
    /// opening the wheel until the double-tap gap has passed.
    static func radialMenuTapFingers(radialMenuWantsTap: Bool,
                                     middleClickTapFingers: Int,
                                     trackpadDoubleTapFingers _: Set<Int> = []) -> Int {
        guard radialMenuWantsTap, middleClickTapFingers != 4 else { return 0 }
        return 4
    }

    /// The middle-click single-tap count that is deferred for a trackpad double
    /// tap. The radial-menu tap is also deferred; its opening waits
    /// while a possible double tap is recognized.
    static func yieldedTapFingers(middleClickTapFingers: Int,
                                  radialMenuTapFingers _: Int,
                                  trackpadDoubleTapFingers: Set<Int>) -> Set<Int> {
        var configured: Set<Int> = []
        if middleClickTapFingers == 3 || middleClickTapFingers == 4 { configured.insert(middleClickTapFingers) }
        return configured.intersection(trackpadDoubleTapFingers)
    }
}
