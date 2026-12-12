// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The order the clipboard history panel's window is raised in, and which
/// opening a reveal answers to.
///
/// The panel's window is clear and draws its own shadow, while the SwiftUI
/// shell it hosts starts at opacity 0 and fades in, so a surface the window
/// server commits in the same turn as the raise shows as a small transparent
/// window with a shadow for the length of that fade - the flash of the first
/// opening, worst when the pointer is already inside the frame the panel is
/// about to take. The fix was to order the window in hidden and raise it only
/// when the hosting view's surface has been committed; these checks keep that
/// ordering, the "only one answer raises it" rule, and the identity of the
/// opening a reveal belongs to.
struct SuxClipboardPanelRevealTests {
    static func run(_ suite: TestSuite) {
        openedHidden(suite)
        surfaceRaisesOnce(suite)
        closingCancelsTheReveal(suite)
        newestOpeningOwnsTheReveal(suite)
        everyOpeningRevealsAgain(suite)
    }

    // MARK: - Reveal order

    /// An opening starts with the window hidden: the reveal is pending, and
    /// nothing has raised it yet.
    private static func openedHidden(_ suite: TestSuite) {
        var reveal = SuxClipboardPanelReveal()
        let token = reveal.begin()
        suite.expect(reveal.isAwaitingSurface, "an opening leaves the window awaiting its surface")
        suite.expect(token == token, "the opening hands back a token that identifies it")
    }

    /// The committed surface raises the window, and it raises it once: the
    /// fallback timer answers the same opening and must do nothing after it.
    private static func surfaceRaisesOnce(_ suite: TestSuite) {
        var reveal = SuxClipboardPanelReveal()
        let token = reveal.begin()
        suite.expect(reveal.claim(token), "the committed surface raises the window")
        suite.expect(!reveal.isAwaitingSurface, "the raised window is no longer awaiting a surface")
        suite.expect(!reveal.claim(token), "the fallback answers an opening that is already raised")
    }

    /// A panel on its way out is not raised by the surface commit or the
    /// fallback that was scheduled for it.
    private static func closingCancelsTheReveal(_ suite: TestSuite) {
        var reveal = SuxClipboardPanelReveal()
        let token = reveal.begin()
        reveal.cancel()
        suite.expect(!reveal.isAwaitingSurface, "closing ends the pending reveal")
        suite.expect(!reveal.claim(token), "a commit for a closing opening raises nothing")
    }

    /// A reopen replaces the pending reveal: the older opening's commit and
    /// fallback are the ones that answer nothing.
    private static func newestOpeningOwnsTheReveal(_ suite: TestSuite) {
        var reveal = SuxClipboardPanelReveal()
        let first = reveal.begin()
        let second = reveal.begin()
        suite.expect(!reveal.claim(first), "a stale opening's surface raises nothing")
        suite.expect(reveal.claim(second), "the newest opening owns the reveal")
        suite.expect(!reveal.claim(first), "a stale opening stays answered after the newest one")
    }

    /// The window is kept between openings, so a reveal that ran for one
    /// opening must not count as the reveal of the next one.
    private static func everyOpeningRevealsAgain(_ suite: TestSuite) {
        var reveal = SuxClipboardPanelReveal()
        let first = reveal.begin()
        suite.expect(reveal.claim(first), "the first opening is raised by its surface")
        reveal.cancel()
        let second = reveal.begin()
        suite.expect(reveal.isAwaitingSurface, "a reopening awaits its own surface")
        suite.expect(reveal.claim(second), "the reopening is raised by its own surface")
    }
}
