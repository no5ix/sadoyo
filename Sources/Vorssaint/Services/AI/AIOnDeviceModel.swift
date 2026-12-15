// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import Foundation

/// The Apple on-device model behind the shared AI engine's `.onDevice`
/// provider. FoundationModels exists only on macOS 26 Apple Silicon builds;
/// everything below the availability gate reports the model as unavailable
/// and answers nothing, so the engine's callers degrade exactly as they do
/// for any unavailable provider.
enum AIOnDeviceModel {
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) { return true }
        #endif
        return false
    }

    /// Nil when the model can answer; otherwise one sentence for Settings
    /// and the toolbar, the same wording Talkify shaping shows beside its
    /// beta toggle.
    static func availabilityReason() -> String? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            return liveAvailabilityReason()
        }
        #endif
        return "Apple's on-device model is not available on this Mac"
    }

    /// A single-turn rewrite. Fresh session every call: no transcript from a
    /// previous request may accumulate.
    static func complete(system: String, prompt: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            return try await liveComplete(system: system, prompt: prompt)
        }
        #endif
        throw AIEngineError.onDeviceUnavailable
    }
}

#if canImport(FoundationModels)
import FoundationModels

@available(macOS 26.0, *)
private func liveAvailabilityReason() -> String? {
    switch SystemLanguageModel.default.availability {
    case .available:
        nil
    case .unavailable(.appleIntelligenceNotEnabled):
        "Turn on Apple Intelligence in System Settings to use prompt shaping"
    case .unavailable(.modelNotReady):
        "Apple Intelligence is still preparing its model"
    case .unavailable(.deviceNotEligible):
        "Apple's on-device model is not available in this Apple Intelligence setup"
    case .unavailable:
        "Apple Intelligence is not available on this Mac"
    }
}

@available(macOS 26.0, *)
private func liveComplete(system: String, prompt: String) async throws -> String {
    // The framing lives in instructions and the payload arrives inside the
    // prompt: the model weighs instructions over prompt content, which is
    // what keeps a question-shaped selection from being answered instead of
    // rewritten.
    let session = LanguageModelSession(instructions: system)
    let response = try await session.respond(to: prompt)
    return response.content
}
#endif
