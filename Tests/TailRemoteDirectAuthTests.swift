// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import TailRemote

/// Regression tests for Sadoyo's fixes to the vendored TailRemote host's
/// Direct Network (the LAN link) and its locked-console power gate
/// (docs/decisions/0035-tailremote-locked-session-and-direct-listener-lifecycle.md).
/// The user-visible behaviors under test:
///
///  - A valid link token authenticates first: other devices' failures
///    (the shared 60 s / 5-failure windows, upstream's rate limiter fed
///    by stale cookies and retries on the LAN) must never force a peer
///    holding the right token to re-enter the access token.
///  - A mismatch with no recorded failures is a plain denial, not a
///    rate-limit lockout.
///  - The failure windows gate mismatches only, per peer and globally,
///    and expire after 60 s.
///  - The wake-for-view display gate reads the lock state the same way
///    Sadoyo's own lock-aware services do, and a probe failure is treated
///    as unlocked (the gate never blocks a legitimate wake).
///
/// These are pure decisions; they boot no host, bind no port, and touch no
/// window, matching the TailRemoteFeatureTests rule.
enum TailRemoteDirectAuthTests {
    static func run(_ suite: TestSuite) {
        tokenFirstChecks(suite)
        failureWindowChecks(suite)
        sessionGateChecks(suite)
    }

    private static func tokenFirstChecks(_ suite: TestSuite) {
        let now = Date()
        let expected = "ABC123"
        // The exact regression: the whole 60 s window saturated by other
        // devices' failures must not defeat a valid saved LAN link.
        let saturatedPeer = (0..<10).map { now.addingTimeInterval(-Double($0) - 1) }
        suite.expect(
            DirectAuthFlow.evaluate(token: expected, expected: expected,
                                    peerFailures: saturatedPeer, globalFailures: saturatedPeer,
                                    now: now) == .authenticated,
            "a valid token authenticates no matter how saturated the failure windows are"
        )
        // The link's short token is normalized the same way typing it is.
        suite.expect(
            DirectAuthFlow.evaluate(token: "abc-123", expected: expected,
                                    peerFailures: [], globalFailures: [], now: now) == .authenticated,
            "the short token accepts the typed/normalized spelling"
        )
        suite.expect(
            DirectAuthFlow.evaluate(token: "WRONG1", expected: expected,
                                    peerFailures: [], globalFailures: [], now: now) == .denied,
            "a mismatch with a clean window is a plain denial, not a lockout"
        )
        suite.expect(
            DirectAuthFlow.evaluate(token: nil, expected: expected,
                                    peerFailures: [], globalFailures: [], now: now) == .denied,
            "no token at all is a plain denial"
        )
    }

    private static func failureWindowChecks(_ suite: TestSuite) {
        let now = Date()
        let expected = "ABC123"
        // Four recorded failures + this mismatch = five: the window trips,
        // and Retry-After counts down from the oldest recent failure.
        let peerFour = (0..<4).map { now.addingTimeInterval(-55 + Double($0) * 10) }
        let outcome = DirectAuthFlow.evaluate(token: "WRONG1", expected: expected,
                                              peerFailures: peerFour, globalFailures: [],
                                              now: now)
        if case .rateLimited(let retryAfter) = outcome {
            suite.expect(retryAfter >= 1 && retryAfter <= 60,
                   "a tripped peer window yields a sane Retry-After (got \(retryAfter))")
        } else {
            suite.expect(false, "five failures inside the window rate-limit: got \(outcome)")
        }
        // Failures of other peers (the global bucket) gate mismatches too.
        let globalFive = (0..<5).map { now.addingTimeInterval(-10 - Double($0)) }
        suite.expect(
            DirectAuthFlow.evaluate(token: "WRONG1", expected: expected,
                                    peerFailures: [], globalFailures: globalFive,
                                    now: now).isRateLimited,
            "a saturated global window rate-limits a mismatch"
        )
        // The window is sixty seconds: stale failures do not count.
        let stale = (0..<10).map { now.addingTimeInterval(-61 - Double($0)) }
        suite.expect(
            DirectAuthFlow.evaluate(token: "WRONG1", expected: expected,
                                    peerFailures: stale, globalFailures: stale,
                                    now: now) == .denied,
            "failures older than the window are forgotten"
        )
    }

    private static func sessionGateChecks(_ suite: TestSuite) {
        suite.expect(SessionGate.screenIsLocked(session: ["CGSSessionScreenIsLocked": true]),
               "a locked session dictionary reads as locked")
        suite.expect(!SessionGate.screenIsLocked(session: ["CGSSessionScreenIsLocked": false]),
               "an unlocked session dictionary reads as unlocked")
        suite.expect(!SessionGate.screenIsLocked(session: [:]),
               "a dictionary without the key reads as unlocked")
        suite.expect(!SessionGate.screenIsLocked(session: nil),
               "a probe failure is treated as unlocked: the gate never blocks a legitimate wake")
    }
}

private extension DirectAuthFlow.Outcome {
    var isRateLimited: Bool {
        if case .rateLimited = self { return true }
        return false
    }
}
