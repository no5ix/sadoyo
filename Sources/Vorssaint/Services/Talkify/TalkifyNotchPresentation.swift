// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import SwiftUI

/// The presentation phases shared by the Talkify controller and SADOYO's
/// existing Notch. This is a value snapshot: the Notch does not own speech
/// recognition, microphone capture, or dictation tasks.
enum TalkifyHUDPalette: String, CaseIterable, Identifiable, Equatable {
    case spectrum = "Spectrum"
    case intelligence = "Intelligence"
    case silver = "Silver"
    case aurora = "Aurora"
    case sunset = "Sunset"
    case ocean = "Ocean"
    case mono = "Mono"

    var id: String { rawValue }
    var title: String { rawValue }

    private static let intelligenceHues: [Color] = [
        Color(red: 0.74, green: 0.51, blue: 0.95),
        Color(red: 0.96, green: 0.56, blue: 0.82),
        Color(red: 1.0, green: 0.55, blue: 0.42),
        Color(red: 1.0, green: 0.78, blue: 0.45),
        Color(red: 0.48, green: 0.62, blue: 1.0)
    ]

    var accentColor: Color {
        switch self {
        case .spectrum: Color(red: 0.55, green: 0.5, blue: 1)
        case .intelligence: Self.intelligenceHues[0]
        case .silver: Color(red: 0.75, green: 0.8, blue: 1)
        case .aurora: Color(red: 0.2, green: 0.85, blue: 0.6)
        case .sunset: Color(red: 1, green: 0.45, blue: 0.3)
        case .ocean: Color(red: 0.2, green: 0.6, blue: 1)
        case .mono: .white
        }
    }

    var glowColors: [Color] {
        switch self {
        case .spectrum: [.blue, .purple, .red, .mint, .indigo, .pink, .blue]
        case .intelligence: Self.intelligenceHues + [Self.intelligenceHues[0]]
        case .silver: [.white, Color(red: 0.62, green: 0.72, blue: 1), .white, Color(red: 0.75, green: 0.78, blue: 0.95), .white]
        case .aurora: [.mint, .teal, .green, .cyan, .mint]
        case .sunset: [.orange, .red, .pink, .purple, .orange]
        case .ocean: [.blue, .cyan, .indigo, Color(red: 0, green: 0.1, blue: 0.45), .blue]
        case .mono: [.white, .white]
        }
    }

    var sheenColors: (Color, Color, Color) {
        switch self {
        case .spectrum: (.blue, .purple, .pink)
        case .intelligence: (Self.intelligenceHues[0], Self.intelligenceHues[1], Self.intelligenceHues[3])
        case .silver: (.white, Color(red: 0.62, green: 0.72, blue: 1), .white)
        case .aurora: (.mint, .teal, .cyan)
        case .sunset: (.orange, .pink, .purple)
        case .ocean: (.cyan, .blue, .indigo)
        case .mono: (.white, .white, .white)
        }
    }

    var particleColors: [SIMD4<Float>] {
        switch self {
        case .spectrum: [SIMD4(0.35, 0.45, 1, 1), SIMD4(0.75, 0.4, 1, 1), SIMD4(1, 0.5, 0.75, 1)]
        case .intelligence: [SIMD4(0.74, 0.51, 0.95, 1), SIMD4(0.96, 0.56, 0.82, 1), SIMD4(1, 0.78, 0.45, 1)]
        case .silver: [SIMD4(0.62, 0.72, 1, 1), SIMD4(0.85, 0.9, 1, 1), SIMD4(1, 1, 1, 1)]
        case .aurora: [SIMD4(0.4, 1, 0.8, 1), SIMD4(0.3, 0.85, 0.85, 1), SIMD4(0.9, 1, 0.95, 1)]
        case .sunset: [SIMD4(1, 0.6, 0.25, 1), SIMD4(1, 0.45, 0.6, 1), SIMD4(1, 0.9, 0.8, 1)]
        case .ocean: [SIMD4(0.25, 0.75, 1, 1), SIMD4(0.3, 0.45, 1, 1), SIMD4(0.85, 0.95, 1, 1)]
        case .mono: [SIMD4(1, 1, 1, 1), SIMD4(0.9, 0.9, 0.9, 1), SIMD4(0.75, 0.75, 0.75, 1)]
        }
    }

    var ghostColors: [Color] {
        switch self {
        case .spectrum: [Color(red: 0.42, green: 0.52, blue: 1), Color(red: 0.76, green: 0.5, blue: 1), Color(red: 1, green: 0.5, blue: 0.74), Color(red: 0.55, green: 0.92, blue: 0.85), Color(red: 0.36, green: 0.36, blue: 0.95)]
        case .intelligence: Self.intelligenceHues
        case .silver: [Color(red: 0.9, green: 0.92, blue: 1), Color(red: 0.66, green: 0.74, blue: 1), Color(red: 0.8, green: 0.83, blue: 0.95), Color(red: 0.97, green: 0.97, blue: 1), Color(red: 0.5, green: 0.58, blue: 0.85)]
        case .aurora: [Color(red: 0.45, green: 1, blue: 0.8), Color(red: 0.3, green: 0.82, blue: 0.85), Color(red: 0.5, green: 0.92, blue: 0.5), Color(red: 0.75, green: 1, blue: 0.9), Color(red: 0.15, green: 0.6, blue: 0.7)]
        case .sunset: [Color(red: 1, green: 0.62, blue: 0.3), Color(red: 1, green: 0.45, blue: 0.55), Color(red: 0.78, green: 0.45, blue: 0.95), Color(red: 1, green: 0.82, blue: 0.5), Color(red: 0.85, green: 0.28, blue: 0.35)]
        case .ocean: [Color(red: 0.35, green: 0.6, blue: 1), Color(red: 0.35, green: 0.85, blue: 1), Color(red: 0.5, green: 0.45, blue: 0.98), Color(red: 0.65, green: 0.9, blue: 1), Color(red: 0.12, green: 0.28, blue: 0.7)]
        case .mono: [Color(white: 0.98), Color(white: 0.78), Color(white: 0.88), Color(white: 1), Color(white: 0.55)]
        }
    }
}

enum TalkifyVoiceVisualStyle: String, CaseIterable, Identifiable, Equatable {
    case waveform = "Waveform"
    case edgeGlow = "Edge Glow"
    case edgeGlowDraft = "Edge Glow + Draft"
    case compact = "Compact"
    case flyingGhost = "Flying Ghost"

    var id: String { rawValue }
    var usesEdgeGlow: Bool { self == .edgeGlow || self == .edgeGlowDraft || self == .flyingGhost }
    var showsDraftWhileListening: Bool { self == .edgeGlowDraft || self == .compact || self == .flyingGhost }
}

enum TalkifyWaveformStyle: String, CaseIterable, Identifiable, Equatable {
    case article = "Article"
    case silver = "Silver"
    case capsules = "Capsules"
    case chartLine = "Chart Line"
    case chartArea = "Chart Area"
    case dots = "Dots"
    case curve = "Curve"
    case filled = "Filled"
    case siriWave = "Siri Wave"

    var id: String { rawValue }
}

enum TalkifyLongDraftStyle: String, CaseIterable, Identifiable, Equatable {
    case tailOnly = "Tail Only"
    case growDown = "Grow Down"
    case shrinkToFit = "Shrink to Fit"

    var id: String { rawValue }
    var lineLimit: Int { self == .growDown ? 3 : 1 }
}

enum TalkifyHUDPhase: Equatable {
    case listening
    case latched
    case transcribing
    case finalizing
    case shaping
    case message
    case transcriptReady
}

/// Immutable, session-scoped data for the existing Notch surface.
struct TalkifyHUDSnapshot: Equatable {
    let sessionID: UUID
    var phase: TalkifyHUDPhase
    var committedText = ""
    var volatileText = ""
    var audioLevel: Double = 0
    /// Rolling microphone envelope samples, newest at the right edge.
    var audioHistory: [Double] = Array(repeating: 0, count: 56)
    var caption: String?
    var message: String?
    var transcriptURL: URL?
    var transcriptText: String?
    var transcriptWordCount: Int = 0
    var transcriptDuration: TimeInterval = 0
    var transcriptRemaining: Double = 1
    var transcriptHovered = false
    /// Appearance is captured when dictation starts; Settings edits affect the next session.
    var voiceVisual: TalkifyVoiceVisualStyle?
    var waveformStyle: TalkifyWaveformStyle?
    var longDraftStyle: TalkifyLongDraftStyle?
    var hudPalette: TalkifyHUDPalette?
    var hudShowsTranscript: Bool?
    var hudScale: Double?
    var flyingGhostShowsDraft: Bool?

    var title: String {
        switch phase {
        case .listening: "Listening"
        case .latched: "Listening"
        case .transcribing: "Transcribing"
        case .finalizing: "Finalizing…"
        case .shaping: "Shaping text…"
        case .message: message ?? "Talkify"
        case .transcriptReady: "Transcript ready"
        }
    }

    var transcript: String {
        [committedText, volatileText].filter { !$0.isEmpty }.joined()
    }
}

/// Talkify's visuals are hosted inside SADOYO's one Notch window. This view
/// owns no panel, window, geometry, or display selection.
struct TalkifyHUDView: View {
    let snapshot: TalkifyHUDSnapshot

    @ObservedObject private var settings = TalkifySettings.shared

    private var level: CGFloat {
        CGFloat(min(max(snapshot.audioLevel, 0), 1))
    }

    var body: some View {
        let visual = snapshot.voiceVisual ?? settings.voiceVisual
        let waveformStyle = snapshot.waveformStyle ?? settings.waveformStyle
        let longDraftStyle = snapshot.longDraftStyle ?? settings.longDraftStyle
        let palette = snapshot.hudPalette ?? settings.hudPalette
        let showsTranscript = snapshot.hudShowsTranscript ?? settings.hudShowsTranscript
        let scale = CGFloat(snapshot.hudScale ?? settings.hudScale)
        let showsGhostDraft = snapshot.flyingGhostShowsDraft ?? settings.flyingGhostShowsDraft
        Group {
            if snapshot.phase == .transcriptReady,
               let url = snapshot.transcriptURL,
               let transcript = snapshot.transcriptText {
                TalkifyTranscriptCardView(
                    url: url,
                    text: transcript,
                    wordCount: snapshot.transcriptWordCount,
                    duration: snapshot.transcriptDuration,
                    remaining: snapshot.transcriptRemaining,
                    isHovered: snapshot.transcriptHovered,
                    palette: palette,
                    onEvent: { TalkifyTranscriptOffer.shared.handle($0) }
                )
            } else {
                let showsDraft = showsTranscript && visual.showsDraftWhileListening
                    && (visual != .flyingGhost || showsGhostDraft)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(snapshot.phase == .message ? palette.accentColor : palette.accentColor)
                                .frame(width: 6, height: 6)
                            Text(snapshot.title)
                                .font(.system(size: 11 * scale, weight: .semibold))
                                .lineLimit(1)
                            if let caption = snapshot.caption, !caption.isEmpty {
                                TalkifyShapingSheenText(text: caption, level: Double(level))
                                    .font(.system(size: 9 * scale, weight: .medium))
                                    .foregroundStyle(palette.accentColor.opacity(0.78))
                                    .lineLimit(1)
                            }
                        }
                        if showsDraft, !snapshot.transcript.isEmpty {
                            Text(snapshot.transcript)
                                .font(.system(size: 10 * scale))
                                .foregroundStyle(.white.opacity(0.9))
                                .lineLimit(longDraftStyle.lineLimit)
                                .minimumScaleFactor(longDraftStyle == .shrinkToFit ? 0.72 : 1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .shadow(color: visual == .flyingGhost ? palette.accentColor.opacity(0.35) : .clear, radius: 5)
                        }
                    }
                    Spacer(minLength: 4)
                    if visual.usesEdgeGlow {
                        if visual == .flyingGhost {
                            TalkifyGhostIndicator(color: palette.accentColor, level: Double(level))
                                .frame(width: 42 * scale, height: 24 * scale)
                        } else {
                            Color.clear.frame(width: 42 * scale, height: 24 * scale)
                        }
                    } else {
                        TalkifyWaveformView(
                            style: waveformStyle,
                            level: Double(level),
                            samples: snapshot.audioHistory,
                            color: palette.accentColor,
                            compact: visual == .compact
                        )
                        .frame(width: visual == .compact ? 30 : 82, height: 24)
                        .accessibilityHidden(true)
                }
                }
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity, minHeight: 52, maxHeight: .infinity)
                .foregroundStyle(.white)
                .accessibilityElement(children: .combine)
                .accessibilityLabel([snapshot.title, snapshot.caption, snapshot.transcript]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". "))
            }
        }
        .overlay {
            if visual == .edgeGlow || visual == .edgeGlowDraft,
               snapshot.phase == .listening || snapshot.phase == .latched {
                TalkifyNotchEdgeGlowOverlay(
                    color: palette.accentColor,
                    level: Double(level),
                    sessionID: snapshot.sessionID
                )
            }
        }
    }
}
