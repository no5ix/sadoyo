// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// A Drop Transcription, drawn as a page of Sadoyo's island.
///
/// Talkify showed the same states in a panel of its own, sized by the notch
/// it hung from. Sadoyo owns the island, so the page takes the states and the
/// pieces that draw them - the peek, the receptive target, the held file, the
/// transcript card with its drag, the notice - and lays them out at the width
/// the island offers, with the heights that fit the island's chrome. Talkify's
/// surface view, which sizes itself to a housing band and a window, is not
/// used: that is the window layer Sadoyo deliberately did not port.
///
/// Every state is read from `TalkifyDropHUDContent`, which Drop Transcription
/// writes. The page decides nothing: the drop's meaning, the language a half
/// of a split target answers for, and the card's five-second deadline all stay
/// with the controller.
@available(macOS 26.0, *)
struct TalkifyDropIslandView: View {
    let settings: TalkifyDictationSessionSettings
    let drop: TalkifyDropHUDContent
    /// The index is which half took the drop, which is the language choice
    /// when the target is split. No URL: the drop is answered without reading
    /// one, which is what keeps a drag from being resolved twice.
    var onDrop: (Int) -> Void = { _ in }
    var onCardEvent: (TalkifyHUDCardEvent) -> Void = { _ in }

    private var style: TalkifyDropHUDStyle { TalkifyDropHUDStyle(settings: settings) }
    private var words: TalkifyIslandStrings { TalkifyIslandStrings.text(L10n.shared.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            state
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeOut(duration: 0.18), value: drop.mode)
        .animation(.easeOut(duration: 0.18), value: drop.isOpen)
    }

    @ViewBuilder private var state: some View {
        switch drop.mode {
        case .none:
            EmptyView()
        case .armed:
            if drop.isOpen {
                TalkifyDropTargetView(
                    style: style,
                    fileName: drop.fileName,
                    languageTags: drop.languageTags,
                    words: words,
                    onDrop: onDrop
                )
                .frame(height: 78)
            } else {
                // A hint at distance: the island says it is a target, without
                // the words a pointer far away cannot read.
                TalkifyDropPeekView(style: style)
                    .frame(height: 18)
            }
        case .held:
            TalkifyDropHeldFileView(style: style, fileName: drop.fileName, icon: drop.heldIcon)
                .frame(height: 56)
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(words.transcribing)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.65))
                Spacer(minLength: 0)
            }
            .accessibilityLabel(Text(words.transcribing))
        case .transcript:
            if let transcript = drop.transcript {
                TalkifyTranscriptCardView(
                    style: style,
                    transcript: transcript,
                    isHovered: drop.isCardHovered,
                    remaining: drop.remainingFraction,
                    onEvent: onCardEvent
                )
                .frame(height: 88)
            }
        case .notice:
            TalkifyDropNoticeView(style: style, symbol: drop.noticeSymbol, text: drop.noticeText)
                .frame(height: 44)
        }
    }
}
