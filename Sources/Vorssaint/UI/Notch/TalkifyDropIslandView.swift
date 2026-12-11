// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// A Drop Transcription, drawn as a page of Sadoyo's island.
///
/// Talkify showed the same surface in a panel of its own, the width of the
/// notch it sat under. Sadoyo owns the island, so the page is given the
/// island's width and the surface keeps its own rules — which half of a split
/// target took the file, the card the transcript arrives in, the notice that
/// a job is running. The measured page height travels back to the service
/// (`updateTalkifyHeight`), the way every other page's does.
@available(macOS 26.0, *)
struct TalkifyDropIslandView: View {
    let screen: TalkifyHUDScreenSnapshot
    let settings: TalkifyDictationSessionSettings
    let drop: TalkifyDropHUDContent
    var onDrop: (Int) -> Void = { _ in }
    var onCardEvent: (TalkifyHUDCardEvent) -> Void = { _ in }

    var body: some View {
        TalkifyDropHUDView(
            screen: screen,
            settings: settings,
            drop: drop,
            onDrop: onDrop,
            onCardEvent: onCardEvent
        )
        .frame(maxWidth: .infinity, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
    }
}
