// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The order in which the clipboard history panel's window is raised.
///
/// The panel's window is clear (`backgroundColor = .clear`, `isOpaque = false`)
/// and draws its own shadow (`hasShadow = true`), while the SwiftUI shell it
/// hosts starts at opacity 0 and fades in. A frame the window server commits
/// before that shell has drawn is therefore a small transparent window with a
/// shadow, and it reads as a flash over the length of the shell's fade - most
/// obvious on the first opening, when the pointer is already inside the frame
/// the panel is about to take and the hosting view is being laid out for the
/// first time.
///
/// Setting `alphaValue = 0` and then `alphaValue = 1` inside one turn of the run
/// loop does not prevent that: AppKit coalesces the two writes into one
/// transaction, the window server only ever sees alpha 1, and the frames the
/// shell has not drawn are exposed anyway. This type keeps the two steps apart.
/// `begin` hands out the token of one opening, the surface is raised only once
/// the hosting view has committed a drawn frame, and a token makes a reveal that
/// belongs to an opening which has closed, or to one a newer opening replaced,
/// answer nothing.
struct SuxClipboardPanelReveal {
    /// One opening of the panel: the window is ordered in hidden and stays
    /// hidden until its surface has been committed.
    struct Token: Equatable {
        fileprivate let generation: Int
        fileprivate init(generation: Int) { self.generation = generation }
    }

    /// The opening whose surface has not been committed yet, if any.
    private(set) var isAwaitingSurface = false
    private var generation = 0

    /// Starts one opening and returns the token its reveal answers to.
    mutating func begin() -> Token {
        generation += 1
        isAwaitingSurface = true
        return Token(generation: generation)
    }

    /// True once for the current opening - the first answer wins, because the
    /// first-frame commit and the fallback timer both answer the same opening -
    /// and false for a reveal belonging to an opening that has closed or has
    /// been replaced by a newer one.
    mutating func claim(_ token: Token) -> Bool {
        guard isAwaitingSurface, token.generation == generation else { return false }
        isAwaitingSurface = false
        return true
    }

    /// Ends the current opening: a commit or a fallback scheduled for it must
    /// not raise a panel that is closing, already closed, or opening again.
    mutating func cancel() {
        generation += 1
        isAwaitingSurface = false
    }
}
