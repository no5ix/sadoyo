// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// A continuously swept, voice-reactive edge beam for the Notch indicator.
struct TalkifyEdgeGlowIndicator: View {
    let color: Color
    let level: Double

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let intensity = min(max(level, 0), 1)
                let rect = CGRect(x: 3, y: 5, width: size.width - 6, height: size.height - 10)
                let path = Path(roundedRect: rect, cornerSize: CGSize(width: rect.height / 2, height: rect.height / 2))
                let phase = (sin(time * 1.7) + 1) / 2
                let gradient = Gradient(colors: [
                    color.opacity(0.15),
                    color.opacity(0.55 + intensity * 0.35),
                    .white.opacity(0.75 + intensity * 0.2),
                    color.opacity(0.55 + intensity * 0.35),
                    color.opacity(0.15)
                ])
                let start = CGPoint(x: rect.minX + rect.width * phase, y: rect.midY)
                let end = CGPoint(x: rect.maxX - rect.width * phase, y: rect.midY)
                var glow = context
                glow.addFilter(.blur(radius: 3 + intensity * 5))
                glow.stroke(path, with: .linearGradient(gradient, startPoint: start, endPoint: end), lineWidth: 2.5 + intensity * 1.5)
                context.stroke(path, with: .linearGradient(gradient, startPoint: start, endPoint: end), lineWidth: 1.4 + intensity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A small animated ghost that floats beside the live draft in Flying Ghost mode.
struct TalkifyGhostIndicator: View {
    let color: Color
    let level: Double

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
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
                glow.addFilter(.blur(radius: 3 + min(max(level, 0), 1) * 5))
                glow.fill(ghost, with: .color(color.opacity(0.65)))
                context.fill(ghost, with: .color(.white.opacity(0.95)))
                let eyeRadius: CGFloat = 1.15
                for x in [rect.minX + width * 0.35, rect.minX + width * 0.67] {
                    let eye = CGRect(x: x - eyeRadius, y: rect.minY + height * 0.48, width: eyeRadius * 2, height: eyeRadius * 2)
                    context.fill(Path(ellipseIn: eye), with: .color(Color.black.opacity(0.8)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
