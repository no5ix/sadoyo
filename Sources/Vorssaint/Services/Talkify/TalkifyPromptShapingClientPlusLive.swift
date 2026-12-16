// Adapted from Talkify by Tornike Gomareli.
// Copyright (c) 2026 Tornike Gomareli. Licensed under the MIT License.
// See ThirdPartyNotices/Talkify-MIT-LICENSE.

#if canImport(FoundationModels)
import FoundationModels

/// The live boundary: Apple's on-device model through FoundationModels.
/// The framework's only other importer is
/// Sources/Vorssaint/Services/AI/AIOnDeviceModel.swift, and every session is
/// fresh — a rewrite is single-turn, so no transcript should accumulate.
@available(macOS 26.0, *)
extension TalkifyPromptShapingService.Client {
  /// The one sentence Settings shows beside the beta toggle, nil while the
  /// model can answer. Split out of `.live` so a test can drive every
  /// availability reason; `.live` only asks the system for its current one.
  ///
  /// `.deviceNotEligible` names the Apple Intelligence setup, not the Mac:
  /// eligible hardware in a configuration without the on-device model was
  /// being reported as "not available on this Mac", a false diagnosis.
  static func unavailabilityReason(for availability: SystemLanguageModel.Availability) -> String? {
    switch availability {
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

  static var live: Self {
    Self(
      unavailabilityReason: {
        unavailabilityReason(for: SystemLanguageModel.default.availability)
      },
      respond: { instructions, prompt in
        // The framing lives in instructions and the transcript arrives inside
        // the prompt's markers: the model weighs instructions over prompt
        // content, which is what keeps a question-shaped transcript from
        // being answered instead of rewritten.
        let session = LanguageModelSession(instructions: instructions)
        let response = try await session.respond(to: prompt)
        return response.content
      }
    )
  }
}

#endif
