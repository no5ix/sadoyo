// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// A Talkify presentation the island can be asked to hold.
///
/// The carrier is deliberately not macOS-26-only: the island keeps one on any
/// system, and the page it carries is built where the Talkify views exist. It
/// is the handle the lease is taken and given back by — `NotchService` answers
/// `updateTalkifyHeight(id:)` and `removeTalkify(id:)` only to the session
/// whose id it holds, so a callback from a session that already ended cannot
/// move the island, replace a newer session's page, or close it.
@MainActor
final class TalkifyPresentation {
    enum Kind: Equatable {
        /// A Direct Dictation session: listening, the draft, finalizing.
        case dictation
        /// A Drop Transcription: the target, the held file, the finished card.
        case drop
    }

    let id: UUID
    let kind: Kind
    /// The page the island draws for this session.
    let page: AnyView

    init(id: UUID = UUID(), kind: Kind, page: AnyView) {
        self.id = id
        self.kind = kind
        self.page = page
    }
}

/// Whether the session's shader-backed visuals have a Metal library to draw
/// with. SwiftUI reads \`ShaderLibrary.default\` from a \`default.metallib\` in
/// the bundle, and build.sh compiles one only where the Metal toolchain is
/// installed. Without it the waveform's layer effects have no function to
/// call, so a session shows the quiet level meter the visuals already
/// define for Reduce Motion, which needs no shader at all.
enum TalkifyShaders {
    static let areAvailable: Bool = Bundle.main.url(forResource: "default", withExtension: "metallib") != nil
}
