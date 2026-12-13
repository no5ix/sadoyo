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
/// that shape for the length of its spring. Neutral refreshes land during it:
/// the room of a display the island has just moved to is measured a beat after
/// the move, and a menu-bar appearance change is measured on a timer. A
/// refresh that is allowed to settle the shape mid-spring paints the expanded
/// island for a frame and cancels the spring - the flash that once greeted the
/// first dictation on a display the island had just moved to, and why the
/// second dictation on that display, whose room is already measured, was
/// clean.
enum NotchRevealOwnership {
    /// Whether a presentation request must yield to the shape animation whose
    /// spring is running: keep the request's size and geometry, and let the
    /// spring's own settle apply them.
    static func yieldsToShapeAnimation(isAnimating: Bool, animated: Bool, forceReveal: Bool,
                                       hideWhenSettled: Bool,
                                       transitionContent: NotchContentTransition) -> Bool {
        isAnimating && !animated && !forceReveal && !hideWhenSettled && transitionContent == .none
    }
}
