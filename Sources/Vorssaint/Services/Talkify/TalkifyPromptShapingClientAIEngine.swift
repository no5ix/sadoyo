// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import Foundation

/// Prompt shaping through the shared AI engine, so shaping follows the
/// provider chosen in Settings under General, AI: the server endpoint, the
/// on-device model, and - while a web site is the toolbar's provider - the
/// last provider that can answer. The `.live` client in
/// `TalkifyPromptShapingClientPlusLive` stays for tests that pin the
/// FoundationModels boundary directly.
///
/// Passthrough is unchanged: `TalkifyPromptShapingService.shape` still races
/// the client on its own deadline and inserts the transcript as spoken on any
/// unavailability, failure, refusal, empty answer, or timeout.
@available(macOS 26.0, *)
extension TalkifyPromptShapingService.Client {
  static func aiEngine(_ engine: AIEngine = .shared) -> Self {
    Self(
      unavailabilityReason: {
        // The engine's answering provider, in the words Settings shows:
        // "Add a server URL in Settings under General, AI." reads correctly
        // for a server provider, where the on-device wording did not.
        engine.answeringUnavailabilityReason()
      },
      respond: { instructions, prompt in
        // The framing lives in instructions and the transcript arrives
        // inside the prompt's markers, so a provider that weighs
        // instructions over prompt content keeps a question-shaped
        // transcript rewritten rather than answered.
        try await engine.complete(
          system: instructions, user: prompt,
          kind: engine.answeringKind, timeout: 10)
      }
    )
  }
}
