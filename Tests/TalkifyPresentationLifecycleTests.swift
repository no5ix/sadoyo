// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The lifecycle a Talkify presentation runs on the shared island: the island
/// animates the shape, and dictation asks for its two ends and waits for their
/// completion. These rules are the races the presentation must not lose -
/// a stop before the opening settles, a session replacing a departing one, a
/// repeated stop, a completion of a session the island no longer presents.
enum TalkifyPresentationLifecycleTests {
    static func run(_ suite: TestSuite) {
        openingThenSettle(suite)
        stopDuringOpeningStartsNothing(suite)
        repeatedRequestsRestartNothing(suite)
        sessionReplacingDeparture(suite)
        releaseNeedsNoCompletion(suite)
    }

    private static func openingThenSettle(_ suite: TestSuite) {
        var life = TalkifyPresentationLifecycle()
        let session = UUID()

        suite.expect(life.requestExpansion(sessionID: session),
                     "an idle island accepts a request to open")
        suite.expect(life.isExpanding(session), "the island is opening for that session")
        suite.expect(!life.expansionSettled(sessionID: UUID()),
                     "a completion of another session settles nothing")
        suite.expect(life.expansionSettled(sessionID: session),
                     "the session's own settle is reported once")
        suite.expect(life.isExpanded(session), "the island is open for the session")
        suite.expect(!life.expansionSettled(sessionID: session),
                     "a second settle of the same opening starts no second dictation")
    }

    private static func stopDuringOpeningStartsNothing(_ suite: TestSuite) {
        var life = TalkifyPresentationLifecycle()
        let session = UUID()

        _ = life.requestExpansion(sessionID: session)
        suite.expect(life.requestCollapse(sessionID: session),
                     "a session stopped during the opening asks the island to close")
        suite.expect(!life.expansionSettled(sessionID: session),
                     "the pending completion of a stopped session starts no dictation")
        suite.expect(life.isCollapsing(session), "the island closes with the HUD mounted")
        suite.expect(life.collapseSettled(sessionID: session),
                     "the close completes when the island's spring settles")
        suite.expect(life.phase == .idle, "the surface is idle once the HUD left")
    }

    private static func repeatedRequestsRestartNothing(_ suite: TestSuite) {
        var life = TalkifyPresentationLifecycle()
        let session = UUID()

        _ = life.requestExpansion(sessionID: session)
        suite.expect(!life.requestExpansion(sessionID: session),
                     "asking the island to open again mid-spring starts no second spring")
        _ = life.expansionSettled(sessionID: session)
        suite.expect(!life.requestExpansion(sessionID: session),
                     "asking the island to open for an open session restarts nothing")
        suite.expect(life.requestCollapse(sessionID: session), "the close is asked for once")
        suite.expect(!life.requestCollapse(sessionID: session),
                     "a repeated stop asks for no second collapse")
        suite.expect(!life.requestCollapse(sessionID: session),
                     "and a third stop asks for none either")
        _ = life.collapseSettled(sessionID: session)
        suite.expect(!life.requestCollapse(sessionID: session),
                     "a stop of a session the island no longer presents asks for nothing")
    }

    private static func sessionReplacingDeparture(_ suite: TestSuite) {
        var life = TalkifyPresentationLifecycle()
        let old = UUID()
        let fresh = UUID()

        _ = life.requestExpansion(sessionID: old)
        _ = life.expansionSettled(sessionID: old)
        _ = life.requestCollapse(sessionID: old)
        suite.expect(life.requestExpansion(sessionID: fresh),
                     "a new session takes the surface from a departing one")
        suite.expect(life.isExpanding(fresh), "the island opens for the new session")
        suite.expect(!life.collapseSettled(sessionID: old),
                     "the departing session's cleanup cleans up nothing")
        suite.expect(life.holds(fresh), "the new session holds the surface")
        suite.expect(life.expansionSettled(sessionID: fresh),
                     "the new session's own opening settles")
        suite.expect(life.isExpanded(fresh), "the new session's HUD stands")
    }

    private static func releaseNeedsNoCompletion(_ suite: TestSuite) {
        var life = TalkifyPresentationLifecycle()
        let session = UUID()

        _ = life.requestExpansion(sessionID: session)
        suite.expect(life.release(sessionID: session),
                     "a teardown leaves the surface at once")
        suite.expect(life.phase == .idle, "no completion is owed after a teardown")
        suite.expect(!life.expansionSettled(sessionID: session),
                     "the opening's completion of a torn-down session does nothing")
        suite.expect(!life.release(sessionID: session),
                     "a teardown of a session the island does not present does nothing")
    }
}
