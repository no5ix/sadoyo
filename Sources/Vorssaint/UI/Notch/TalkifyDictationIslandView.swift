// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.

import SwiftUI

/// Talkify's dictation session, drawn as a page of Sadoyo's island.
///
/// Talkify drew the same state in a window of its own, below the camera
/// housing, and its shell applied the session's appearance there: the chosen
/// visual, the palette the glow wears, the reveal the shape opens with, the
/// long-draft behaviour, and the size. Sadoyo owns the island's one window
/// and its shape, so the shell's *bands and overlays* are drawn here at the
/// island's width and the island keeps its own chrome — but every appearance
/// decision is Talkify's, read from `TalkifyDictationSessionSettings` and
/// applied by the same components the shell uses.
///
/// Without the compiled shader library — a Command Line Tools install missing
/// the Metal compiler — the waveform, edge glow and particle visuals have no
/// functions to call, and a session falls back to the quiet level meter the
/// visuals themselves define for Reduce Motion, which needs no shader.
@available(macOS 26.0, *)
struct TalkifyDictationIslandView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let settings: TalkifyDictationSessionSettings
    let content: TalkifyDictationHUDContent
    /// The display the session opened on: the visuals size themselves against
    /// its housing exactly as the shell does.
    let screen: TalkifyHUDScreenSnapshot

    private var text: TalkifyIslandStrings { TalkifyIslandStrings.text(L10n.shared.language) }

    private var metrics: TalkifyHUDMetrics {
        TalkifyDictationHUDShellView.metrics(
            picked: settings.hudMetrics,
            screen: screen,
            visual: settings.voiceVisual,
            reduceMotion: reduceMotion
        )
    }

    /// Whether the shader-drawn visuals can render at all.
    private var showsShaderVisuals: Bool {
        TalkifyShaders.areAvailable && !reduceMotion
    }

    private var showsFlyingGhost: Bool {
        settings.voiceVisual == .flyingGhost && !reduceMotion
    }

    /// The recent-word line replaces the live draft for the visuals built
    /// around it, exactly as the shell decides.
    private var showsRecentDraft: Bool {
        TalkifyDictationHUDShellView.showsRecentDraft(
            visual: settings.voiceVisual,
            listening: content.showsVoiceVisual,
            dismissing: content.isDismissing,
            shaping: content.shapingName != nil,
            reduceMotion: reduceMotion
        )
    }

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 6) {
                voiceBand
                draftArea
                captions
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)

            // The palette's light, behind the words: mounted whenever the
            // visual is selected, so its drain-out ramp can render too.
            edgeGlow
            particleCloud
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeOut(duration: 0.18), value: content.text)
        .animation(.easeOut(duration: 0.18), value: content.volatileText)
        // The session's reveal, in the shape's style: the island's own window
        // does the opening, and the content parks and unfurls the way the
        // shell's surface does.
        .opacity(revealOpacity)
        .scaleEffect(x: revealScale.x, y: revealScale.y, anchor: .top)
        .offset(y: revealOffset)
        .animation(revealAnimation, value: content.isRevealed)
    }

    // MARK: - The appearance's pieces

    /// The microphone's band, by the chosen visual. Waveform fills its tall
    /// band; Edge Glow keeps its band as an empty stage for the light; Compact
    /// and Edge Glow + Draft have no band of their own; Flying Ghost's stage
    /// is the draft area. The level meter stands in wherever the shader
    /// visuals cannot render.
    @ViewBuilder private var voiceBand: some View {
        switch settings.voiceVisual {
        case .compact, .flyingGhost:
            EmptyView()
        case .waveform:
            if showsShaderVisuals {
                TalkifyHUDWaveformView(settings: settings, content: content)
                    .frame(height: metrics.waveBandHeight)
            } else {
                levelMeter
            }
        case .glow, .glowDraft:
            if showsShaderVisuals {
                Color.clear.frame(height: metrics.waveBandHeight)
            } else {
                levelMeter
            }
        }
    }

    private var levelMeter: some View {
        TalkifyHUDLevelMeterView(content: content)
            .frame(height: metrics.visualBandHeight)
    }

    /// The words: the recent-word window for the visuals built around it, the
    /// live draft otherwise, with the long-draft behaviour the setting picks.
    @ViewBuilder private var draftArea: some View {
        if showsFlyingGhost {
            ghostStage
        } else if showsRecentDraft {
            TalkifyHUDRecentDraftText(
                committed: content.text,
                volatile: content.volatileText,
                scale: metrics.scale
            )
            .frame(minHeight: metrics.glowDraftStageHeight)
        } else if settings.voiceVisual == .compact {
            HStack(alignment: .top, spacing: 10 * metrics.scale) {
                TalkifyHUDCompactIndicatorView(content: content, scale: metrics.scale)
                    .padding(.top, 3 * metrics.scale)
                longDraftText
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.system(size: 15 * metrics.scale, weight: .medium))
            .foregroundStyle(.white)
        } else {
            longDraftText
                .font(.system(size: 15 * metrics.scale, weight: .medium))
                .foregroundStyle(.white)
        }
    }

    /// Committed draft in full white, the current guess lighter, so new words
    /// show as soon as the recognizer emits them — the shell's own text.
    private var liveDraft: AttributedString {
        var guess = AttributedString(content.volatileText)
        guess.font = .system(size: 15 * metrics.scale, weight: .regular)
        guess.foregroundColor = Color.white.opacity(0.55)
        return AttributedString(content.text) + guess
    }

    /// The long draft, by the style the setting picks: Tail Only keeps the
    /// newest line, Grow Down springs the page taller as words wrap, and
    /// Shrink to Fit scales a single line down to read it all.
    @ViewBuilder private var longDraftText: some View {
        switch settings.longDraftStyle {
        case .tailOnly:
            Text(liveDraft)
                .lineLimit(1)
                .truncationMode(.head)
        case .growDown:
            Text(liveDraft)
                .lineLimit(4)
                .multilineTextAlignment(.leading)
        case .shrinkToFit:
            Text(liveDraft)
                .lineLimit(1)
                .truncationMode(.head)
                .minimumScaleFactor(0.55)
        }
    }

    /// Coarse height for Grow Down's spring: one step per ~40 characters, the
    /// shell's own token.
    private var draftHeightToken: Int {
        (content.text.count + content.volatileText.count) / 40
    }

    /// Flying Ghost: the palette's rim around the shape, the ghost that flies
    /// out of the housing, and its words. The bite count is the tokens the
    /// word window has already dropped — words the ghost has eaten.
    private var ghostStage: some View {
        ZStack(alignment: .center) {
            TalkifyHUDFlyingGhostRimView(content: content, palette: settings.glowPalette, metrics: metrics)
            TalkifyHUDFlyingGhostStageView(
                content: content,
                palette: settings.glowPalette,
                scale: metrics.scale,
                textColors: ghostTextColors,
                showsDraft: settings.flyingGhostShowsDraft,
                stageHeight: metrics.glowDraftStageHeight
            )
            TalkifyHUDFlyingGhostView(
                content: content,
                palette: settings.glowPalette,
                metrics: metrics,
                housingHeight: TalkifyHUDNotchGeometry.closedSize(for: screen).height,
                stageHeight: metrics.glowDraftStageHeight,
                bites: ghostBites,
                eating: ghostHasDraft
            )
        }
        .frame(minHeight: metrics.glowDraftStageHeight + 24)
        .animation(.spring(TalkifyHUDFlyingGhostView.islandSpring), value: ghostHasDraft)
    }

    /// White at the start of the line, warming into the palette: the shell's
    /// own ghost text colors.
    private var ghostTextColors: [Color] {
        [.white] + settings.glowPalette.ghostColors.prefix(3).map { $0.mix(with: .white, by: 0.4) }
    }

    private var ghostHasDraft: Bool {
        showsFlyingGhost && settings.flyingGhostShowsDraft
            && (!content.text.isEmpty || !content.volatileText.isEmpty)
    }

    private var ghostBites: Int {
        guard ghostHasDraft else { return 0 }
        let window = TalkifyHUDRecentDraftWindow(
            committed: content.text,
            volatile: content.volatileText,
            limit: TalkifyHUDRecentDraftText.fedWordLimit
        )
        return max(0, window.tokenCount - window.visibleTokens.count)
    }

    /// The edge-glow voice visual: the palette's light blooming from the
    /// housing along the silhouette, breathing with the voice. Mounted
    /// whenever the visual is selected, so the drain-out ramp renders too.
    @ViewBuilder private var edgeGlow: some View {
        if showsShaderVisuals, settings.voiceVisual.usesEdgeGlow {
            TalkifyHUDEdgeGlowView(
                content: content,
                settings: settings,
                metrics: metrics,
                topFilletRadius: TalkifyHUDNotchGeometry.filletSize(for: screen),
                voiceGain: showsFlyingGhost ? 0.3 : 1,
                strength: showsFlyingGhost ? 0.8 * settings.glowPalette.ghostGlowBalance : 1
            )
            .allowsHitTesting(false)
        }
    }

    /// The particle cloud, only for the palette's particle centers.
    @ViewBuilder private var particleCloud: some View {
        if showsShaderVisuals, settings.voiceVisual == .glow, settings.glowCenter == .particles {
            TalkifyHUDParticleCloudView(
                content: content,
                settings: settings,
                cornerRadius: metrics.bottomCornerRadius,
                topFilletRadius: TalkifyHUDNotchGeometry.filletSize(for: screen)
            )
            .allowsHitTesting(false)
        }
    }

    // MARK: - Captions

    /// One line under the words: what the session is doing when the words
    /// themselves do not say. Listening, finalizing, shaping with a prompt,
    /// and the microphone going quiet, which must not read as silence.
    @ViewBuilder private var captions: some View {
        HStack(spacing: 8) {
            if let shaping = content.shapingName {
                caption(text.shapingWith(shaping), symbol: "sparkles")
            } else if content.isFinalizing {
                caption(text.finalizing, symbol: "hourglass")
            } else if content.showsVoiceVisual {
                caption(content.isAudioAlive ? text.listening : text.deadMicrophone,
                        symbol: content.isAudioAlive ? "mic.fill" : "mic.slash.fill")
            }
            if let tag = content.languageTag {
                Text(verbatim: tag)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.white.opacity(0.10), in: Capsule())
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityLabel(Text(captionsAccessibility))
        .animation(.easeOut(duration: 0.18), value: content.shapingName)
        .animation(.easeOut(duration: 0.18), value: content.isFinalizing)
    }

    private var captionsAccessibility: String {
        [content.shapingName, content.isFinalizing ? text.finalizing : nil,
         content.showsVoiceVisual ? (content.isAudioAlive ? text.listening : text.deadMicrophone) : nil]
            .compactMap { $0 }.joined(separator: ", ")
    }

    private func caption(_ title: String, symbol: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
            Text(title)
                .font(.system(size: 11, weight: .medium, design: .rounded))
        }
        .foregroundStyle(.white.opacity(0.65))
        .accessibilityLabel(Text(title))
    }

    // MARK: - The reveal, in the session's style

    /// Parked means not yet revealed: where position moves at all, the content
    /// sits above its own top edge, exactly as the shell's surface parks.
    private var isParked: Bool {
        !content.isRevealed && !reduceMotion
    }

    private var revealOffset: CGFloat {
        guard isParked else { return 0 }
        switch settings.revealStyle {
        case .slide: return -28
        case .unfurl, .bloom: return 0
        case .drift: return -14
        }
    }

    private var revealScale: (x: CGFloat, y: CGFloat) {
        guard isParked else { return (1, 1) }
        switch settings.revealStyle {
        case .slide, .drift: return (1, 1)
        case .unfurl: return (1, 0.001)
        case .bloom: return (0.55, 0.55)
        }
    }

    private var revealOpacity: Double {
        if reduceMotion { return content.isRevealed ? 1 : 0 }
        switch settings.revealStyle {
        case .slide, .unfurl: return 1
        case .bloom, .drift: return content.isRevealed ? 1 : 0
        }
    }

    /// The shell's own reveal table: bounce in the top-anchored scale, none in
    /// position, and the two styles that move position easing instead.
    private var revealAnimation: Animation {
        if reduceMotion {
            return .linear(duration: 0.15)
        }
        if content.isRevealed {
            switch settings.revealStyle {
            case .slide: return .spring(duration: 0.4, bounce: 0)
            case .unfurl: return .spring(duration: 0.45, bounce: 0.3)
            case .bloom: return .spring(duration: 0.4, bounce: 0.25)
            case .drift: return .easeOut(duration: 0.24)
            }
        }
        switch settings.revealStyle {
        case .slide, .unfurl, .bloom: return .spring(duration: 0.28, bounce: 0)
        case .drift: return .easeIn(duration: 0.18)
        }
    }
}
