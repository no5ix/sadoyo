// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Sadoyo-authored probe added to the vendored TailRemote host. Upstream's
// power path wakes the display on every incoming remote-desktop offer;
// Sadoyo gates that wake while the console is locked (see
// docs/decisions/0035-tailremote-locked-session-and-direct-listener-lifecycle.md).
// The decision is a pure function of the session dictionary so it is testable
// without a real login session.

import CoreGraphics
import Foundation

/// The login session's lock state, read the same way Sadoyo's own
/// lock-aware services read it (`CGSSessionScreenIsLocked`).
public enum SessionGate {
    /// True while the console session's screen is locked (and, implicitly,
    /// while the login window owns the display). A missing dictionary is
    /// treated as unlocked: the probe never blocks a wake on a read failure,
    /// it only suppresses wakes it positively observed to be locked.
    public static func screenIsLocked(session: [String: Any]?) -> Bool {
        session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    /// The current login session dictionary, bridged to a plain dictionary;
    /// nil when the window server cannot be queried.
    public static func currentSession() -> [String: Any]? {
        CGSessionCopyCurrentDictionary() as? [String: Any]
    }

    /// Convenience: the live lock state.
    public static var screenIsLocked: Bool {
        screenIsLocked(session: currentSession())
    }
}
