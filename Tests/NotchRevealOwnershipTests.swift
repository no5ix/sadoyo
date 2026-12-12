// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Who owns the island's shape while a reveal's spring is running.
///
/// The rule protects the first dictation on a display the island has just
/// moved to. That display's menu-bar room is measured a beat after the move,
/// and the neutral, unanimated refresh carrying it used to settle the island at
/// its expanded size in the middle of the reveal's spring: the expanded island
/// flashed once while the expansion animation ran, and the second dictation on
/// that display - whose room was already measured - was clean.
struct NotchRevealOwnershipTests {
    static func run(_ suite: TestSuite) {
        measuredRoomYieldsToTheSpring(suite)
        refreshesTheSpringOwns(suite)
        exitsAreNeverSwallowed(suite)
        ruleOnlyAppliesWhileARevealRuns(suite)
    }

    /// A refresh is a neutral, unanimated refresh: the shape the reveal is
    /// drawing is left to the spring, which settles on the measured size.
    private static func measuredRoomYieldsToTheSpring(_ suite: TestSuite) {
        suite.expect(NotchRevealOwnership.yieldsToReveal(isRevealing: true, animated: false,
                                                        forceReveal: false, hideWhenSettled: false,
                                                        transitionContent: .none),
                     "a measured room that arrives mid-reveal does not settle the expanded island")
    }

    /// A request that brings its own animation, a fresh reveal, and a reveal
    /// asked for after a relocation all own the shape, and run.
    private static func refreshesTheSpringOwns(_ suite: TestSuite) {
        suite.expect(!NotchRevealOwnership.yieldsToReveal(isRevealing: true, animated: true,
                                                          forceReveal: false, hideWhenSettled: false,
                                                          transitionContent: .none),
                     "an animated refresh keeps its own spring")
        suite.expect(!NotchRevealOwnership.yieldsToReveal(isRevealing: true, animated: true,
                                                          forceReveal: true, hideWhenSettled: false,
                                                          transitionContent: .reveal),
                     "the reveal of a relocated island runs, and is not swallowed by an earlier one")
        suite.expect(!NotchRevealOwnership.yieldsToReveal(isRevealing: true, animated: false,
                                                          forceReveal: true, hideWhenSettled: false,
                                                          transitionContent: .none),
                     "a reveal asked for by name is never swallowed")
    }

    /// Leaving the island outranks the reveal: a swallowed dismiss or depart
    /// would leave an island open that the user has already closed.
    private static func exitsAreNeverSwallowed(_ suite: TestSuite) {
        for content: NotchContentTransition in [.dismiss, .depart, .replace, .reveal] {
            suite.expect(!NotchRevealOwnership.yieldsToReveal(isRevealing: true, animated: false,
                                                              forceReveal: false, hideWhenSettled: false,
                                                              transitionContent: content),
                         "a \(content) content transition is applied, not deferred")
        }
        suite.expect(!NotchRevealOwnership.yieldsToReveal(isRevealing: true, animated: false,
                                                          forceReveal: false, hideWhenSettled: true,
                                                          transitionContent: .none),
                     "a refresh that asks the island to leave leaves, even mid-reveal")
    }

    /// The rule is about the running spring, not about neutral refreshes in
    /// general: a settled island takes the measured room as it always did.
    private static func ruleOnlyAppliesWhileARevealRuns(_ suite: TestSuite) {
        for revealing in [false, true] {
            suite.expect(NotchRevealOwnership.yieldsToReveal(isRevealing: revealing, animated: false,
                                                             forceReveal: false, hideWhenSettled: false,
                                                             transitionContent: .none) == revealing,
                         "a neutral refresh yields only while a reveal is drawing the shape")
        }
    }
}
