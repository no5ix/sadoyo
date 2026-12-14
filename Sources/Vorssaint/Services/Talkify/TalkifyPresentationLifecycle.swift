// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Where one Talkify presentation stands on the shared island's shape.
///
/// The island's presentation system animates the shape: a hover opens it, a
/// hover leaving closes it, and dictation asks for the same two ends. This is
/// the bookkeeping of those requests - which session holds the surface,
/// whether the island is opening for it, open, or closing with it, and which
/// completion callbacks still describe a live session. It is a value, free of
/// AppKit, so the lifecycle rules (rapid start/stop, a stop during expansion,
/// a session replacing a departing one) are testable on their own.
enum TalkifyPresentationPhase: Equatable {
    case idle
    /// The island was asked to open; its reveal spring - the hover's own -
    /// is running. Dictation services have not started.
    case expanding(sessionID: UUID)
    /// The reveal settled. Dictation services may start now.
    case expanded(sessionID: UUID)
    /// Dictation stopped; the island's collapse runs with the HUD mounted.
    case collapsing(sessionID: UUID)
}

extension TalkifyPresentationPhase {
    /// The session the phase names, if any.
    var sessionID: UUID? {
        switch self {
        case .idle: return nil
        case let .expanding(id): return id
        case let .expanded(id): return id
        case let .collapsing(id): return id
        }
    }
}

/// The Talkify half of the island's presentation lifecycle. Every transition
/// is keyed by the session's identifier, so a completion of an older session
/// can neither start dictation nor tear down a newer session's HUD.
struct TalkifyPresentationLifecycle {
    private(set) var phase = TalkifyPresentationPhase.idle

    /// The session holding the surface, if any.
    var sessionID: UUID? { phase.sessionID }

    func holds(_ sessionID: UUID) -> Bool { phase.sessionID == sessionID }
    func isExpanding(_ sessionID: UUID) -> Bool { phase == .expanding(sessionID: sessionID) }
    func isExpanded(_ sessionID: UUID) -> Bool { phase == .expanded(sessionID: sessionID) }
    func isCollapsing(_ sessionID: UUID) -> Bool { phase == .collapsing(sessionID: sessionID) }

    /// Asks the island to open for `sessionID`.
    ///
    /// Returns whether a reveal must be requested. A session that is already
    /// opening or open keeps the animation it has: a second request for the
    /// same session never restarts the spring. A session taking the surface
    /// from a departing one replaces it, which makes the departing session's
    /// completion stale from this moment. A request for a session the island
    /// is already presenting under another identifier is refused; the surface
    /// belongs to one session at a time.
    @discardableResult
    mutating func requestExpansion(sessionID: UUID) -> Bool {
        switch phase {
        case .idle, .collapsing:
            phase = .expanding(sessionID: sessionID)
            return true
        case .expanding, .expanded:
            return false
        }
    }

    /// The island's reveal spring settled for `sessionID`. Only the session
    /// whose expansion is running learns of it; any other completion is stale.
    /// Returns whether dictation services may start now.
    mutating func expansionSettled(sessionID: UUID) -> Bool {
        guard isExpanding(sessionID) else { return false }
        phase = .expanded(sessionID: sessionID)
        return true
    }

    /// Asks the island to close for `sessionID`, keeping the HUD mounted while
    /// the shape closes around it. A session whose expansion is still running
    /// stops here: its pending completion then reports stale and starts no
    /// dictation. A repeated stop, and a stop of a session the island no longer
    /// presents, ask for no second collapse.
    @discardableResult
    mutating func requestCollapse(sessionID: UUID) -> Bool {
        guard isExpanded(sessionID) || isExpanding(sessionID) else { return false }
        phase = .collapsing(sessionID: sessionID)
        return true
    }

    /// The island's collapse spring settled for `sessionID`. The HUD leaves
    /// now; a completion of an older session cleans up nothing.
    mutating func collapseSettled(sessionID: UUID) -> Bool {
        guard isCollapsing(sessionID) else { return false }
        phase = .idle
        return true
    }

    /// Leaves the surface without an animation: the feature is disabled, the
    /// application is terminating, or the island has no window to animate. No
    /// completion is owed afterwards.
    mutating func release(sessionID: UUID) -> Bool {
        guard holds(sessionID) else { return false }
        phase = .idle
        return true
    }
}
