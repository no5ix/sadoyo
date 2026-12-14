// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Talkify's full open-silhouette Edge Glow, composited over the existing
/// SADOYO Notch surface. It owns no panel, window, or screen geometry.
struct TalkifyNotchEdgeGlowOverlay: View {
    let palette: TalkifyHUDPalette
    let level: Double
    let sessionID: UUID
    /// The island is closing with this HUD mounted. The glow keeps the layer
    /// it compiled - no Metal teardown mid-animation, no second shader pass
    /// for the closing spring's frames - and its timeline pauses, so the shape
    /// animation owns the frame budget while the last frame rides out with it.
    var isDeparting = false

    @State private var sessionStartedAt = Date.now

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: isDeparting)) { timeline in
                let size = proxy.size
                let elapsed = max(0, timeline.date.timeIntervalSince(sessionStartedAt))
                let progress = min(elapsed / 0.4, 1)
                let voice = min(max(level, 0), 1)
                let lineWidth = 6 * (1 + voice)
                let blurRadius = 12 * (1 + 0.5 * voice)
                let origin = TalkifyNotchGlowSilhouette.point(
                    at: Self.sweepFraction(elapsed),
                    in: size
                )
                let silhouette = TalkifyNotchGlowSilhouette(cornerRadius: min(14, size.height / 2))
                let stroke = AngularGradient(
                    colors: palette.glowColors,
                    center: .center
                )
                ZStack {
                    silhouette
                        .stroke(stroke, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        .overlay {
                            silhouette
                                .stroke(stroke, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                                .blur(radius: blurRadius)
                        }
                        .overlay {
                            silhouette
                                .stroke(stroke, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                                .blur(radius: blurRadius / 2)
                        }
                        .colorEffect(
                            ShaderLibrary.edgeGlow(
                                .float2(origin),
                                .float2(size),
                                .float(Float(1.8 + 1.2 * voice)),
                                .float(Float(progress))
                            ),
                            isEnabled: progress > 0
                        )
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
        }
        .onAppear {
            TalkifyMetalShaderWarmUp.start()
        }
        .onChange(of: sessionID) { _, _ in
            sessionStartedAt = .now
        }
        // The collapse re-lays this overlay out at the strip's resting size -
        // far narrower than the HUD it measured while open - and the shader's
        // voice-brightened sweep point, compressed into that narrow silhouette,
        // lands on the closing shape as one bright streak. The glow rides out
        // faded, not spiked, so the closing spring is the only thing moving.
        .opacity(isDeparting ? 0 : 1)
        .animation(isDeparting ? .easeOut(duration: Self.departureFadeDuration) : nil,
                   value: isDeparting)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The glow's ride-out with the island's closing spring.
    private static let departureFadeDuration = 0.3

    private static func sweepFraction(_ elapsed: TimeInterval) -> Double {
        let phase = ((elapsed / 4.0) + 0.5).truncatingRemainder(dividingBy: 2.0)
        let linear = phase < 1 ? phase : 2 - phase
        let eased = linear * linear * (3 - 2 * linear)
        return linear + (eased - linear) * 0.3
    }
}

private struct TalkifyNotchGlowSilhouette: Shape {
    let cornerRadius: CGFloat

    nonisolated func path(in rect: CGRect) -> Path {
        let radius = min(cornerRadius, min(rect.height / 2, rect.width / 2))
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - radius))
        path.addArc(
            tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
            tangent2End: CGPoint(x: rect.minX + radius, y: rect.maxY),
            radius: radius
        )
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.maxY))
        path.addArc(
            tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
            tangent2End: CGPoint(x: rect.maxX, y: rect.maxY - radius),
            radius: radius
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }

    static func point(at fraction: Double, in size: CGSize) -> CGPoint {
        let radius = min(14, min(size.height / 2, size.width / 2))
        let left = 0.0
        let right = Double(size.width)
        let bottom = Double(size.height)
        let r = Double(radius)
        let flank = max(0, bottom - r)
        let corner = Double.pi * r / 2
        let run = max(0, right - left - 2 * r)
        let total = 2 * flank + 2 * corner + run
        var distance = min(max(fraction, 0), 1) * total

        if distance < flank { return CGPoint(x: left, y: distance) }
        distance -= flank
        if distance < corner {
            let angle = Double.pi + distance / max(r, 0.001)
            return CGPoint(x: left + r + r * cos(angle), y: bottom - r + r * sin(angle))
        }
        distance -= corner
        if distance < run { return CGPoint(x: left + r + distance, y: bottom) }
        distance -= run
        if distance < corner {
            let angle = Double.pi * 1.5 + distance / max(r, 0.001)
            return CGPoint(x: right - r + r * cos(angle), y: bottom - r + r * sin(angle))
        }
        distance -= corner
        return CGPoint(x: right, y: max(0, bottom - r - distance))
    }
}
