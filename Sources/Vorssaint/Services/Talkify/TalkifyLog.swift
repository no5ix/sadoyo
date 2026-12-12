// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import os

/// SADOYO-owned logging adapter for the migrated Talkify services.
enum TalkifyLog {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.sadoyo.app"

    static let speech = Logger(subsystem: subsystem, category: "Talkify.Speech")
    static let audio = Logger(subsystem: subsystem, category: "Talkify.Audio")
    static let session = Logger(subsystem: subsystem, category: "Talkify.Session")
    static let delivery = Logger(subsystem: subsystem, category: "Talkify.Delivery")
}
