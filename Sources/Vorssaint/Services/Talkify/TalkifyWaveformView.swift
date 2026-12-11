// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Animated waveform variants hosted by SADOYO's existing Notch surface.
/// The Metal layer effect adds Talkify's chromatic fringe, bloom and moving
/// metallic specular highlight without introducing another window.
struct TalkifyWaveformView: View {
    let style: TalkifyWaveformStyle
    let level: Double
    let color: Color
    var compact = false

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    let amplitude = min(max(level, 0), 1)
                    let count = compact ? 5 : 56
                    let midY = size.height / 2
                    let step = size.width / CGFloat(count)
                    let heights = (0..<count).map { index -> CGFloat in
                        let phase = Double(index) * 0.48 - time * 7.5
                        let envelope = 0.18 + 0.82 * abs(sin(phase * 0.31))
                        let carrier = abs(sin(phase)) * 0.58 + abs(sin(phase * 1.73 + 0.8)) * 0.42
                        return max(2, CGFloat((0.08 + amplitude * carrier * envelope) * Double(size.height * 0.48)))
                    }

                    if compact {
                        for (index, height) in heights.enumerated() {
                            let wobble = 0.72 + 0.28 * sin(time * 8 + Double(index))
                            let h = max(3, height * wobble)
                            let rect = CGRect(x: (CGFloat(index) + 0.5) * step - 1.25, y: midY - h / 2, width: 2.5, height: h)
                            context.fill(Path(roundedRect: rect, cornerSize: CGSize(width: 1.25, height: 1.25)), with: .color(color))
                        }
                        return
                    }

                    switch style {
                    case .article:
                        for (index, height) in heights.enumerated() {
                            let rect = CGRect(x: CGFloat(index) * step, y: midY - height, width: max(1, step - 1), height: height * 2)
                            context.fill(Path(rect), with: .color(color.opacity(0.9)))
                        }
                    case .silver, .capsules:
                        for (index, height) in heights.enumerated() {
                            let factor: CGFloat = style == .silver ? 1.2 : 1.65
                            let h = height * factor
                            let width: CGFloat = style == .silver ? 1.8 : 2.6
                            let rect = CGRect(x: (CGFloat(index) + 0.5) * step - width / 2, y: midY - h / 2, width: width, height: h)
                            context.fill(Path(roundedRect: rect, cornerSize: CGSize(width: width / 2, height: width / 2)), with: .color(color.opacity(style == .silver ? 0.72 : 0.95)))
                        }
                    case .dots:
                        for (index, height) in heights.enumerated() {
                            let radius = max(1.1, height * 0.12)
                            let center = CGPoint(x: (CGFloat(index) + 0.5) * step, y: midY)
                            context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)), with: .color(color))
                        }
                    case .chartLine, .curve, .siriWave:
                        let waves = style == .siriWave ? 3 : 1
                        for wave in 0..<waves {
                            var path = Path()
                            for index in 0..<count {
                                let x = CGFloat(index) / CGFloat(max(count - 1, 1)) * size.width
                                let phase = Double(index) * 0.25 - time * (style == .siriWave ? 4.2 : 6.0) + Double(wave) * 1.7
                                let multiplier = style == .siriWave ? 0.38 : (style == .curve ? 0.28 : 0.22)
                                let y = midY + CGFloat(sin(phase) * multiplier * Double(size.height) * amplitude)
                                if index == 0 { path.move(to: CGPoint(x: x, y: y)) }
                                else { path.addLine(to: CGPoint(x: x, y: y)) }
                            }
                            let opacity = style == .siriWave ? [0.95, 0.65, 0.42][wave] : 0.95
                            context.stroke(path, with: .color(color.opacity(opacity)), lineWidth: style == .chartLine ? 1.8 : 1.35)
                        }
                    case .chartArea, .filled:
                        var upper = Path()
                        upper.move(to: CGPoint(x: 0, y: midY))
                        for (index, height) in heights.enumerated() {
                            upper.addLine(to: CGPoint(x: (CGFloat(index) + 0.5) * step, y: midY - height * (style == .filled ? 1.45 : 1)))
                        }
                        upper.addLine(to: CGPoint(x: size.width, y: midY))
                        upper.closeSubpath()
                        context.fill(upper, with: .color(color.opacity(style == .filled ? 0.9 : 0.52)))
                        var lower = Path()
                        lower.move(to: CGPoint(x: 0, y: midY))
                        for (index, height) in heights.enumerated() {
                            lower.addLine(to: CGPoint(x: (CGFloat(index) + 0.5) * step, y: midY + height * 0.65))
                        }
                        lower.addLine(to: CGPoint(x: size.width, y: midY))
                        lower.closeSubpath()
                        context.fill(lower, with: .color(color.opacity(0.22)))
                    }
                }
                .layerEffect(
                    ShaderLibrary.waveformSheen(
                        .float2(proxy.size),
                        .float(Float(time)),
                        .float(Float(min(max(level, 0), 1)))
                    ),
                    maxSampleOffset: CGSize(width: 8, height: 8)
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
