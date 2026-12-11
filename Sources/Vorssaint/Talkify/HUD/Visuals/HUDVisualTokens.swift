// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.
import SwiftUI

/// Tokens shared across the HUD's voice visuals.
@available(macOS 26.0, *)
enum TalkifyHUDVisualTokens {
  /// The dead-microphone state's motionless amber (CONTEXT.md: a dead
  /// microphone must look different from silence). The waveform-family
  /// visuals keep their own dimmer orange variants, tuned per visual
  /// during feel tests.
  static let deadMicAmber = Color(red: 1.0, green: 0.6, blue: 0.16)

  /// The Chart Line treatment's metallic silver: white body cooling into a
  /// faint blue-gray at the ends — the edge glow's palette, no saturated
  /// hues. Shared so every Chart Line is recognisably one treatment.
  static let chartLineSilver = LinearGradient(
    colors: [
      Color(red: 0.68, green: 0.74, blue: 0.88).opacity(0.85),
      .white,
      Color(red: 0.82, green: 0.86, blue: 0.95),
      .white,
      Color(red: 0.68, green: 0.74, blue: 0.88).opacity(0.85),
    ],
    startPoint: .leading,
    endPoint: .trailing
  )
}
