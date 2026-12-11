// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The platform boundary for the optional Talkify feature.
///
/// SADOYO keeps its macOS 14 deployment target. Talkify's Apple Speech
/// implementation is available only on macOS 26+ and Apple Silicon, so every
/// activation path must consult this single policy before touching a service.
enum TalkifyAvailability {
    static var isSupported: Bool {
        #if arch(arm64) && canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            return true
        }
        #endif
        return false
    }

    static let requirementMessage =
        "Talkify requires macOS 26 or later and Apple Silicon."
}

/// Kept false until the complete Talkify controller and its dependencies are
/// connected. The Settings switch must never advertise a working feature while
/// only its presentation and availability foundation exists.
enum TalkifyRuntime {
    #if canImport(FoundationModels)
    static let isReady = true
    #else
    static let isReady = false
    #endif

    static var canEnable: Bool {
        TalkifyAvailability.isSupported && isReady
    }
}
