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
        #if arch(arm64)
        if #available(macOS 26.0, *) {
            return true
        }
        #endif
        return false
    }

    static var isBuiltWithRequiredSDK: Bool {
        #if canImport(FoundationModels)
        true
        #else
        false
        #endif
    }

    static let requirementMessage =
        "Talkify requires macOS 26 or later and Apple Silicon."

    static let buildRequirementMessage =
        "This build does not include Talkify's macOS 26 speech runtime. Rebuild SADOYO with the macOS 26 SDK to enable it."

    static var unavailableMessage: String {
        if !isSupported { return requirementMessage }
        return buildRequirementMessage
    }
}

/// Kept false until the complete Talkify controller and its dependencies are
/// connected. The Settings switch must never advertise a working feature while
/// only its presentation and availability foundation exists.
enum TalkifyRuntime {
    static var isReady: Bool {
        TalkifyAvailability.isBuiltWithRequiredSDK
    }

    static var canEnable: Bool {
        TalkifyAvailability.isSupported && isReady
    }
}
