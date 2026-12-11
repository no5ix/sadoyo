// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Talkify's dictation session, drawn as a page of Sadoyo's island.
///
/// Talkify drew the same state in a window of its own, below the camera
/// housing. Sadoyo owns the island's one window, so the session's own visuals
/// — the waveform the microphone drives, the windowed draft, the captions for
/// finalizing, shaping and a microphone that has gone quiet — are drawn here,
/// at the island's width, with the island's chrome around them. Everything
/// that decides what the session looks like is Talkify's
/// (`TalkifyDictationHUDContent`, written by `TalkifyDictationHUDController`);
/// this view only reads it.
@available(macOS 26.0, *)
struct TalkifyDictationIslandView: View {
    let settings: TalkifyDictationSessionSettings
    let content: TalkifyDictationHUDContent

    private var text: TalkifyIslandStrings { TalkifyIslandStrings.text(L10n.shared.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if content.showsVoiceVisual {
                voiceVisual
                    .accessibilityHidden(true)
            }
            draft
            captions
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeOut(duration: 0.18), value: content.text)
        .animation(.easeOut(duration: 0.18), value: content.volatileText)
    }

    /// The microphone's shape. With the compiled shaders it is the waveform
    /// the session draws; without them it is the quiet level bar the visuals
    /// already define for Reduce Motion, which needs no shader.
    @ViewBuilder private var voiceVisual: some View {
        if TalkifyShaders.areAvailable {
            TalkifyHUDWaveformView(settings: settings, content: content)
                .frame(height: 44)
        } else {
            TalkifyHUDLevelMeterView(content: content)
                .frame(height: 24)
                .padding(.horizontal, 8)
        }
    }

    /// The last words of the draft, the way the session's band shows them:
    /// a window of the tail, the recognizer's current guess lighter than the
    /// words already committed. The full transcript is what gets inserted;
    /// this is the glance.
    private var draft: some View {
        let window = TalkifyHUDRecentDraftWindow(committed: content.text, volatile: content.volatileText)
        return Text(verbatim: window.displayString)
            .font(.system(size: 15, weight: .medium, design: .rounded))
            .foregroundStyle(.white)
            .lineLimit(3)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(Text(verbatim: content.text + content.volatileText))
    }

    /// One line under the draft: what the session is doing when the words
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
        .animation(.easeOut(duration: 0.18), value: content.shapingName)
        .animation(.easeOut(duration: 0.18), value: content.isFinalizing)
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
}
