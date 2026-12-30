// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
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
    /// Live draft text is shared by every listening visual.
    var showsDraftWhileListening: Bool { true }
}

enum TalkifyRevealStyle: String, CaseIterable, Identifiable, Equatable {
    case slide = "Slide"
    case unfurl = "Unfurl"
    case bloom = "Bloom"
    case drift = "Drift"

    var id: String { rawValue }

    var transition: AnyTransition {
        switch self {
        case .slide: .move(edge: .top)
        case .unfurl: .scale(scale: 0.92, anchor: .top).combined(with: .opacity)
        case .bloom: .scale(scale: 0.86, anchor: .top).combined(with: .opacity)
        case .drift: .offset(y: 5).combined(with: .opacity)
        }
    }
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
    var liveTranslationEnabled = false
    var translatedText = ""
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
    var hudClearsMenuBar: Bool?
    var revealStyle: TalkifyRevealStyle?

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

extension TalkifyHUDSnapshot {
    /// The live draft's inset from the island's side edges, per side.
    static let draftSideInset: CGFloat = 24

    /// The translated row's natural height: the draft font's own line height.
    static func translatedRowHeight(scale: CGFloat) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 24 * scale, weight: .medium)
        return ceil(font.ascender - font.descender + font.leading)
    }

    /// The live draft stage's height below the hardware housing. One row keeps
    /// Talkify's scaled band; with live translation the stage is the transcript
    /// row, the translated row at its natural height, the rows' spacing, and a
    /// bottom inset equal to the draft's side inset - the translated text sits
    /// off the island's bottom edge exactly as far as it sits off its sides.
    static func draftStageHeight(scale: CGFloat, showsTranslation: Bool) -> CGFloat {
        guard showsTranslation else { return 40 * scale }
        return 40 * scale + 2 + translatedRowHeight(scale: scale) + draftSideInset * scale
    }
}

/// High-frequency microphone state is isolated from NotchService so audio
/// buffers do not invalidate the entire Notch view hierarchy.
final class TalkifyHUDLiveState: ObservableObject {
    @Published var audioLevel: Double

    init(audioLevel: Double = 0) {
        self.audioLevel = min(max(audioLevel, 0), 1)
    }
}

/// Talkify's visuals are hosted inside SADOYO's one Notch window. This view
/// owns no panel, window, geometry, or display selection.
struct TalkifyHUDView: View {
    let snapshot: TalkifyHUDSnapshot
    @ObservedObject var liveState: TalkifyHUDLiveState
    var housingHeight: CGFloat = 52
    /// The actual Notch surface width. The HUD window can grow independently
    /// of the draft overlay's intrinsic layout, so pass the resolved width in.
    var surfaceWidth: CGFloat = 0
    /// Settings previews deliberately avoid compiling/animating the Metal
    /// shaders used by the live HUD.
    var usesLiveEffects = true
    /// The island is closing with this HUD mounted: the HUD stays as it stood,
    /// and its Metal-backed effects pause at the same view identity so the
    /// closing spring runs alone.
    var isDeparting = false

    @ObservedObject private var settings = TalkifySettings.shared

    private var level: Double {
        min(max(liveState.audioLevel, 0), 1)
    }

    var body: some View {
        let palette = snapshot.hudPalette ?? settings.hudPalette
        let scale = CGFloat(snapshot.hudScale ?? settings.hudScale)
        let showsTranscript = snapshot.hudShowsTranscript ?? settings.hudShowsTranscript
        let voiceVisual = snapshot.voiceVisual ?? settings.voiceVisual
        let isLivePhase = (snapshot.phase == .listening
            || snapshot.phase == .latched
            || snapshot.phase == .transcribing
            || snapshot.phase == .finalizing
            || snapshot.phase == .shaping)
        let flyingGhostShowsDraft = snapshot.flyingGhostShowsDraft ?? settings.flyingGhostShowsDraft
        let showsDraftStage = flyingGhostShowsDraft
        let keepsDraftStage = isLivePhase && showsDraftStage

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
                VStack(spacing: 0) {
                    if keepsDraftStage {
                        // The hardware occupies this entire band. Keep it empty
                        // and place every live word below the physical housing.
                        Color.clear.frame(height: housingHeight)
                    } else {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(palette.accentColor)
                                .frame(width: 6, height: 6)
                            Text(snapshot.title)
                                .font(.system(size: 11 * scale, weight: .semibold))
                                .lineLimit(1)
                            if let caption = snapshot.caption, !caption.isEmpty {
                                Text(caption)
                                    .font(.system(size: 9 * scale, weight: .medium))
                                    .foregroundStyle(palette.accentColor.opacity(0.82))
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                        }
                        .padding(.horizontal, 18)
                        .frame(maxWidth: .infinity, minHeight: housingHeight, maxHeight: housingHeight)
                    }

                    if keepsDraftStage {
                        // The recent words overlay the combined housing and
                        // draft stage, as they do in Talkify's original HUD.
                        Color.clear.frame(height: TalkifyHUDSnapshot.draftStageHeight(
                            scale: scale,
                            showsTranslation: snapshot.liveTranslationEnabled
                        ))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .overlay {
                    if keepsDraftStage && showsTranscript {
                        TalkifyLiveTranscriptOverlay(
                            committedText: snapshot.committedText,
                            volatileText: snapshot.volatileText,
                            translatedText: snapshot.translatedText,
                            showsTranslation: snapshot.liveTranslationEnabled,
                            scale: scale,
                            palette: palette,
                            surfaceWidth: surfaceWidth,
                            housingInset: housingHeight
                        )
                    }
                }
                .foregroundStyle(.white)
                .accessibilityElement(children: .combine)
                .accessibilityLabel([snapshot.title, snapshot.caption, snapshot.transcript, snapshot.liveTranslationEnabled ? snapshot.translatedText : nil]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". "))
            }
        }
        .overlay(alignment: .top) {
            if isLivePhase {
                if usesLiveEffects && voiceVisual.usesEdgeGlow {
                    TalkifyNotchEdgeGlowOverlay(
                        palette: palette,
                        level: level,
                        sessionID: snapshot.sessionID,
                        isDeparting: isDeparting
                    )
                    .frame(height: keepsDraftStage
                        ? housingHeight + TalkifyHUDSnapshot.draftStageHeight(
                            scale: scale,
                            showsTranslation: snapshot.liveTranslationEnabled
                        )
                        : housingHeight)
                } else if !usesLiveEffects {
                    TalkifyHUDPreviewVisual(
                        voiceVisual: voiceVisual,
                        waveformStyle: snapshot.waveformStyle ?? settings.waveformStyle,
                        palette: palette,
                        level: level
                    )
                    .frame(height: voiceVisual == .waveform || voiceVisual == .compact
                        ? housingHeight
                        : (keepsDraftStage
                            ? housingHeight + TalkifyHUDSnapshot.draftStageHeight(
                                scale: scale,
                                showsTranslation: snapshot.liveTranslationEnabled
                            )
                            : housingHeight))
                }
            }
        }
        .transition((snapshot.revealStyle ?? settings.revealStyle).transition)
    }
}


/// Keeps the live transcript rows in a separate view so the HUD's main
/// presentation body remains easy for Swift's type checker to resolve.
private struct TalkifyLiveTranscriptOverlay: View {
    let committedText: String
    let volatileText: String
    let translatedText: String
    let showsTranslation: Bool
    let scale: CGFloat
    let palette: TalkifyHUDPalette
    let surfaceWidth: CGFloat
    /// The hardware band the rows must sit below when the stage stacks two
    /// rows. Zero keeps Talkify's own centered placement.
    var housingInset: CGFloat = 0

    var body: some View {
        VStack(spacing: showsTranslation ? 2 : 0) {
            originalTranscript
            if showsTranslation {
                translatedTranscript
            }
        }
        .frame(width: overlayWidth)
        .frame(
            maxWidth: surfaceWidth > 0 ? nil : .infinity,
            maxHeight: .infinity,
            alignment: showsTranslation ? .top : .center
        )
        .padding(.top, showsTranslation ? housingInset : 0)
        .padding(.bottom, showsTranslation ? TalkifyHUDSnapshot.draftSideInset * scale : 0)
    }

    private var originalTranscript: some View {
        TalkifyRecentDraftText(
            committed: committedText,
            volatile: volatileText,
            scale: scale,
            palette: palette,
            availableWidth: draftWidth
        )
        .frame(height: showsTranslation ? 40 * scale : 40)
        .frame(maxWidth: .infinity)
    }

    private var translatedTranscript: some View {
        TalkifyRecentDraftText(
            committed: translatedText,
            volatile: "",
            scale: scale,
            palette: palette,
            availableWidth: draftWidth
        )
        .frame(maxWidth: .infinity)
    }

    /// The width both rows draw in: the island's live width, so a wider HUD
    /// draws more of the draft. Settings previews report no width and keep
    /// Talkify's fixed window.
    private var draftWidth: CGFloat {
        overlayWidth ?? 0
    }

    private var overlayWidth: CGFloat? {
        guard surfaceWidth > 0 else { return nil }
        return max(0, surfaceWidth - 48 * scale)
    }
}

/// A lightweight, shader-free rendering of the selected listening visual for
/// Settings. It updates with the same palette and style as the live HUD without
/// warming Metal shaders or starting the live animation timeline.
private struct TalkifyHUDPreviewVisual: View {
    let voiceVisual: TalkifyVoiceVisualStyle
    let waveformStyle: TalkifyWaveformStyle
    let palette: TalkifyHUDPalette
    let level: Double

    var body: some View {
        GeometryReader { _ in
            switch voiceVisual {
            case .waveform:
                Canvas { context, size in
                    let count = waveformStyle == .dots ? 24 : (waveformStyle == .silver ? 48 : 42)
                    let step = size.width / CGFloat(count)
                    let amplitude = CGFloat(min(max(level, 0.12), 1))
                    for index in 0..<count {
                        let phase = CGFloat(index) * 0.63
                        let variation = 0.22 + 0.78 * abs(sin(phase))
                        let height = max(3, size.height * 0.38 * amplitude * variation)
                        let color = palette.glowColors[index % palette.glowColors.count]
                        if waveformStyle == .dots {
                            let diameter = max(2, min(step * 0.55, height * 0.3))
                            let dot = CGRect(
                                x: CGFloat(index) * step + (step - diameter) / 2,
                                y: (size.height - diameter) / 2,
                                width: diameter,
                                height: diameter
                            )
                            context.fill(Path(ellipseIn: dot), with: .color(color))
                        } else {
                            let barWidth = waveformStyle == .silver ? max(1, step * 0.24) : max(1.5, step * 0.32)
                            let rect = CGRect(
                                x: CGFloat(index) * step + (step - barWidth) / 2,
                                y: size.height / 2 - height / 2,
                                width: barWidth,
                                height: height
                            )
                            context.fill(
                                Path(roundedRect: rect, cornerSize: CGSize(width: barWidth / 2, height: barWidth / 2)),
                                with: .color(color)
                            )
                        }
                    }
                }
            case .compact:
                HStack(spacing: 3) {
                    ForEach(0..<7, id: \.self) { index in
                        Capsule()
                            .fill(palette.accentColor.opacity(0.9))
                            .frame(width: 3, height: 5 + CGFloat((index * 7) % 5) * 3)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .edgeGlow, .edgeGlowDraft, .flyingGhost:
                let gradient = AngularGradient(colors: palette.glowColors, center: .center)
                RoundedRectangle(cornerRadius: 14)
                    .stroke(gradient, lineWidth: 3)
                    .shadow(color: palette.accentColor.opacity(0.85), radius: 7)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(gradient, lineWidth: 1)
                            .blur(radius: 5)
                    }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
