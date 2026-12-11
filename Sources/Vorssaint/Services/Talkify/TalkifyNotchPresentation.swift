// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import SwiftUI

/// The presentation phases shared by the Talkify controller and SADOYO's
/// existing Notch. This is a value snapshot: the Notch does not own speech
/// recognition, microphone capture, or dictation tasks.
enum TalkifyHUDPalette: String, CaseIterable, Identifiable, Equatable {
    case graphite
    case violet
    case blue
    case green
    case amber
    case rose

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var accentColor: Color {
        switch self {
        case .graphite: Color(red: 0.78, green: 0.83, blue: 0.90)
        case .violet: Color(red: 0.72, green: 0.61, blue: 1.00)
        case .blue: Color(red: 0.47, green: 0.78, blue: 1.00)
        case .green: Color(red: 0.48, green: 0.84, blue: 0.64)
        case .amber: Color(red: 1.00, green: 0.72, blue: 0.38)
        case .rose: Color(red: 1.00, green: 0.58, blue: 0.68)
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
                                Text(caption)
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
                        Capsule()
                            .fill(LinearGradient(
                                colors: [palette.accentColor.opacity(0.25), palette.accentColor, .white.opacity(0.9), palette.accentColor.opacity(0.25)],
                                startPoint: .leading,
                                endPoint: .trailing
                            ))
                            .frame(width: 42 * scale, height: max(3 * scale, 3 * scale + level * 7 * scale))
                            .shadow(color: palette.accentColor.opacity(0.75), radius: 7 * scale)
                    } else {
                        let barCount = visual == .compact ? 5 : (waveformStyle == .siriWave ? 13 : (waveformStyle == .dots ? 11 : 9))
                        HStack(alignment: .center, spacing: 3) {
                            ForEach(0..<barCount, id: \.self) { index in
                                let distance = abs(CGFloat(index) - CGFloat(barCount - 1) / 2) / max(CGFloat(barCount - 1) / 2, 1)
                                let height = max(3 * scale, 5 * scale + level * (17 * scale * (1 - distance * 0.55)))
                                if waveformStyle == .dots {
                                    Circle()
                                        .fill(palette.accentColor.opacity(0.95))
                                        .frame(width: max(3 * scale, height * 0.42), height: max(3 * scale, height * 0.42))
                                } else {
                                    Capsule()
                                        .fill(palette.accentColor.opacity(waveformStyle == .silver ? 0.72 : 0.95))
                                        .frame(width: waveformStyle == .filled ? 4 * scale : 3 * scale, height: height)
                                }
                            }
                        }
                        .frame(height: 22)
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
    }
}
