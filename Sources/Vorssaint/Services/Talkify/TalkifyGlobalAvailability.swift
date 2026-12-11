// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// The seat Sadoyo's keyboard-driven global features take when a Talkify
/// session is running.
///
/// A dictation session holds a key: the push-to-talk key, the tap-to-latch
/// key, Escape, and the shaping-cycle key, watched in a session event tap
/// that consumes them. Sadoyo's own global shortcuts are registered in the
/// system's hot-key manager, which is outside that tap: if the user binds the
/// clipboard history to the same combination as the dictation key, both
/// features answer one press. So while a session is active Sadoyo lets go of
/// the global hot keys it can, and takes them back when the session ends —
/// the same hand-off the shortcut recorder performs, and the same
/// `syncWithPreferences` that takes the key back.
@MainActor
enum TalkifyGlobalAvailability {
    private(set) static var isSessionActive = false

    static func setSessionActive(_ active: Bool) {
        guard active != isSessionActive else { return }
        isSessionActive = active
        if active {
            ClipboardHistoryService.shared.suspendShortcut()
        } else {
            ClipboardHistoryService.shared.syncWithPreferences()
        }
    }
}
