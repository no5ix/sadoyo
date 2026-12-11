// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Metal-shaded edge beam with a voice-reactive origin and particle cloud.
/// This is rendered as a child of the existing Notch content, never as a
/// separate HUD panel.
struct TalkifyEdgeGlowIndicator: View {
    let color: Color
    let level: Double
    let sessionID: UUID
    @State private var sessionStartedAt = Date.now

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let elapsed = timeline.date.timeIntervalSince(sessionStartedAt)
                let phase = (sin(time * 0.42) + 1) / 2
                let size = proxy.size
                let origin = CGPoint(
                    x: size.width * (0.08 + 0.84 * phase),
                    y: size.height / 2
                )
                let intensity = min(max(level, 0), 1)
                ZStack {
                    Capsule()
                        .stroke(
                            LinearGradient(
                                colors: [color.opacity(0.15), color, .white, color, color.opacity(0.15)],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            lineWidth: 2.5 + intensity * 1.5
                        )
                        .overlay {
                            Capsule()
                                .stroke(color.opacity(0.9), lineWidth: 5 + intensity * 2)
                                .blur(radius: 5 + intensity * 4)
                        }
                        .colorEffect(
                            ShaderLibrary.edgeGlow(
                                .float2(origin),
                                .float2(size),
                                .float(Float(1.8 + 1.2 * intensity)),
                                .float(1)
                            )
                        )
                    TalkifyMetalParticleCloud(
                        progress: 1,
                        center: CGPoint(
                            x: origin.x / max(size.width, 1),
                            y: origin.y / max(size.height, 1)
                        )
                    )
                }
                .layerEffect(
                    ShaderLibrary.ripple(
                        .float2(CGPoint(x: size.width * 0.5, y: size.height)),
                        .float(Float(elapsed)),
                        .float(3),
                        .float(6),
                        .float(6),
                        .float(1200)
                    ),
                    maxSampleOffset: CGSize(width: 4, height: 4),
                    isEnabled: elapsed > 0 && elapsed < 1.2
                )
            }
        }
        .onChange(of: sessionID) { _, _ in sessionStartedAt = .now }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Flying Ghost keeps its distinct silhouette, but now receives the same
/// animated shader sheen and voice-reactive glow language as the Edge Glow.
struct TalkifyGhostIndicator: View {
    let color: Color
    let level: Double

    var body: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let intensity = min(max(level, 0), 1)
            Canvas { context, size in
                let bob = sin(time * 2.6) * 1.8
                let drift = sin(time * 1.35) * 3.0
                let width: CGFloat = 17
                let height: CGFloat = 19
                let rect = CGRect(x: size.midX - width / 2 + drift, y: size.midY - height / 2 + bob, width: width, height: height)
                var ghost = Path()
                ghost.move(to: CGPoint(x: rect.minX, y: rect.maxY))
                ghost.addLine(to: CGPoint(x: rect.minX, y: rect.minY + height * 0.42))
                ghost.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + height * 0.42), control1: CGPoint(x: rect.minX, y: rect.minY - height * 0.15), control2: CGPoint(x: rect.maxX, y: rect.minY - height * 0.15))
                ghost.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                ghost.addCurve(to: CGPoint(x: rect.minX, y: rect.maxY), control1: CGPoint(x: rect.maxX - width * 0.25, y: rect.maxY - height * 0.2), control2: CGPoint(x: rect.minX + width * 0.25, y: rect.maxY - height * 0.2))
                ghost.closeSubpath()
                var glow = context
                glow.addFilter(.blur(radius: 3 + intensity * 5))
                glow.fill(ghost, with: .color(color.opacity(0.7)))
                context.fill(ghost, with: .linearGradient(
                    Gradient(colors: [.white, color.opacity(0.9)]),
                    startPoint: CGPoint(x: rect.minX, y: rect.minY),
                    endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
                ))
                for x in [rect.minX + width * 0.35, rect.minX + width * 0.67] {
                    let eye = CGRect(x: x - 1.15, y: rect.minY + height * 0.48, width: 2.3, height: 2.3)
                    context.fill(Path(ellipseIn: eye), with: .color(.black.opacity(0.8)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
