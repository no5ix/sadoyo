// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Flying Ghost's compact silhouette, with a shader-treated rim and the
/// same Metal particle renderer used by Edge Glow.
struct TalkifyGhostIndicator: View {
    let palette: TalkifyHUDPalette
    let level: Double

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation) { timeline in
                TalkifyGhostShape(
                    palette: palette,
                    level: level,
                    time: timeline.date.timeIntervalSinceReferenceDate,
                    proxySize: proxy.size
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The ghost body itself, split out so the TimelineView closure stays a
/// single expression: the deeply nested multi-statement closure exceeded
/// SwiftUI's body-type inference ("generic parameter 'Content' could not be
/// inferred").
private struct TalkifyGhostShape: View {
    let palette: TalkifyHUDPalette
    let level: Double
    let time: Double
    let proxySize: CGSize

    var body: some View {
        let intensity = min(max(level, 0), 1)
        ZStack {
            TalkifyMetalParticleCloud(progress: 0.8, center: CGPoint(x: 0.5, y: 0.5), palette: palette)
            Canvas { context, size in
                let bob = sin(time * 2.6) * 1.8
                let drift = sin(time * 1.35) * 3.0
                let width: CGFloat = 17
                let height: CGFloat = 19
                let rect = CGRect(x: size.width / 2 - width / 2 + drift, y: size.height / 2 - height / 2 + bob, width: width, height: height)
                var ghost = Path()
                ghost.move(to: CGPoint(x: rect.minX, y: rect.maxY))
                ghost.addLine(to: CGPoint(x: rect.minX, y: rect.minY + height * 0.42))
                ghost.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + height * 0.42), control1: CGPoint(x: rect.minX, y: rect.minY - height * 0.15), control2: CGPoint(x: rect.maxX, y: rect.minY - height * 0.15))
                ghost.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                ghost.addCurve(to: CGPoint(x: rect.minX, y: rect.maxY), control1: CGPoint(x: rect.maxX - width * 0.25, y: rect.maxY - height * 0.2), control2: CGPoint(x: rect.minX + width * 0.25, y: rect.maxY - height * 0.2))
                ghost.closeSubpath()
                var glow = context
                glow.addFilter(.blur(radius: 3 + intensity * 5))
                glow.fill(ghost, with: .color(palette.ghostColors[1].opacity(0.7)))
                context.fill(ghost, with: .linearGradient(
                    Gradient(colors: palette.ghostColors),
                    startPoint: CGPoint(x: rect.minX, y: rect.minY),
                    endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
                ))
                for x in [rect.minX + width * 0.35, rect.minX + width * 0.67] {
                    let eye = CGRect(x: x - 1.15, y: rect.minY + height * 0.48, width: 2.3, height: 2.3)
                    context.fill(Path(ellipseIn: eye), with: .color(.black.opacity(0.8)))
                }
            }
            .layerEffect(
                ShaderLibrary.waveformSheen(
                    .float2(proxySize),
                    .float(Float(time)),
                    .float(Float(intensity))
                ),
                maxSampleOffset: CGSize(width: 8, height: 8)
            )
        }
    }
}
