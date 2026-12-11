// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Moves first-use shader compilation out of the first visible dictation
/// frame. A failure only removes decorative effects; dictation remains usable.
enum TalkifyMetalShaderWarmUp {
    private static let shaders: [Shader] = [
        ShaderLibrary.edgeGlow(.float2(CGPoint.zero), .float2(CGSize(width: 1, height: 1)), .float(0), .float(0)),
        ShaderLibrary.waveformSheen(.float2(CGSize(width: 1, height: 1)), .float(0), .float(0)),
        ShaderLibrary.shapingSheen(
            .float2(CGSize(width: 1, height: 1)),
            .float(0),
            .float(0),
            .color(.white),
            .color(.white),
            .color(.white)
        ),
        ShaderLibrary.ripple(.float2(CGPoint.zero), .float(0), .float(3), .float(6), .float(6), .float(1200))
    ]

    @MainActor
    static func start() {
        _ = shaders
        TalkifyMetalParticleCloud.warmUp()
    }
}

/// The moving three-stop metallic sheen used for the prompt-shaping caption.
struct TalkifyShapingSheenText: View {
    let text: String
    let level: Double

    var body: some View {
        TimelineView(.animation) { timeline in
            Text(text)
                .visualEffect { content, geometry in
                    content.layerEffect(
                        ShaderLibrary.shapingSheen(
                            .float2(geometry.size),
                            .float(Float(timeline.date.timeIntervalSinceReferenceDate)),
                            .float(Float(min(max(level, 0), 1))),
                            .color(Color(red: 0.62, green: 0.72, blue: 1.0)),
                            .color(.white),
                            .color(Color(red: 0.72, green: 0.61, blue: 1.0))
                        ),
                        maxSampleOffset: .zero
                    )
                }
        }
    }
}
