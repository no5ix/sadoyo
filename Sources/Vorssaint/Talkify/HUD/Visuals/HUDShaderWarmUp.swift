// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.
import SwiftUI

/// Compiles the HUD's Metal shaders before a session needs them.
///
/// SwiftUI compiles a shader the first time it is drawn, and that lands on the
/// first frames of a dictation — exactly when the HUD is descending and the
/// visual is ramping in, so the whole reveal stutters. Doing it at launch moves
/// the cost somewhere nobody is looking.
///
/// The arguments are placeholders: what is compiled is the function, and the
/// values it happens to be handed here never reach a screen.
@available(macOS 26.0, *)
enum TalkifyHUDShaderWarmUp {
  static let shaders: [(Shader, Shader.UsageType)] = [
    (
      ShaderLibrary.edgeGlow(.float2(CGPoint.zero), .float2(CGSize(width: 1, height: 1)), .float(0), .float(0)),
      .colorEffect
    ),
    (
      ShaderLibrary.waveformSheen(.float2(CGSize(width: 1, height: 1)), .float(0), .float(0)),
      .layerEffect
    ),
    (
      ShaderLibrary.shapingSheen(
        .float2(CGSize(width: 1, height: 1)),
        .float(0),
        .float(0),
        .color(.white),
        .color(.white),
        .color(.white)
      ),
      .layerEffect
    ),
    (
      ShaderLibrary.ripple(
        .float2(CGPoint.zero), .float(0), .float(3), .float(6), .float(6), .float(1200)
      ),
      .layerEffect
    ),
  ]

  /// Exposed so a test can prove every name and argument list still matches
  /// the Metal source.
  static var shadersForTesting: [(Shader, Shader.UsageType)] { shaders }

  /// Fire and forget. A failure here costs nothing but the stutter this exists
  /// to avoid, so it is never surfaced.
  @MainActor
  static func start() {
    // The particle cloud is its own Metal pipeline rather than a SwiftUI
    // shader, and its two compute kernels compile the same way.
    TalkifyParticleRenderer.warmUp()

    Task.detached(priority: .utility) {
      for (shader, usage) in shaders {
        try? await shader.compile(as: usage)
      }
    }
  }
}
