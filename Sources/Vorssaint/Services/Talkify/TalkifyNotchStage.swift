// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.

import AppKit
import SwiftUI

/// The stage Sadoyo gives Talkify's session controllers: Sadoyo's island, not
/// a window of Talkify's.
///
/// Talkify's controllers talk to a `TalkifyHUDStage`, and `TalkifyHUDStageCore`
/// carries the arbitration they depend on — who may preempt whom, when a
/// surface's models are cleared, when a reveal commits a parked frame, what a
/// scheduled self-dismiss is allowed to fire on. That stays in Layer A. What
/// the core cannot know is where the shape lives, so it asks for four things,
/// and this is where they happen: put the surface on a display, draw one
/// parked frame, take the surface away, decide whether the pointer may reach
/// it. Each of those is a Notch lease on Sadoyo's one island window
/// (`presentTalkify` / `updateTalkifyHeight` / `removeTalkify`), so there is
/// no second panel, no second event tap, and no second window to coordinate
/// with the notch the rest of the app draws.
@MainActor
@available(macOS 26.0, *)
final class TalkifyNotchStage: TalkifyHUDStageCore {
    /// The lease this stage currently holds. Nil while the shape is retracted.
    private var lease: TalkifyPresentation?
    /// Which surface the current lease draws, so a change of occupant swaps
    /// the page rather than mutating one page into another's shape.
    private var leaseKind: TalkifyPresentation.Kind = .dictation

    override func mount(on screen: TalkifyHUDScreenSnapshot, rendering settings: TalkifyDictationSessionSettings) {
        let kind: TalkifyPresentation.Kind = occupant == .drop ? .drop : .dictation
        if lease != nil, leaseKind == kind {
            // Same surface, new claim: the page reads the models and the
            // session settings, and both are already published. Nothing to
            // present, and re-presenting would restart the island's open.
            return
        }
        if let lease { NotchService.shared.removeTalkify(id: lease.id) }
        let page = pageView(for: kind, screen: screen, settings: settings)
        let presentation = TalkifyPresentation(kind: kind, page: AnyView(page))
        leaseKind = kind
        lease = presentation
        // Only a drop surface takes the island's focus. A dictation session
        // is display-only: the keys it needs - the release of the push-to-talk
        // key, the latch, Escape - come to it from its own session event tap,
        // not from the window, and the application the user is speaking into
        // has to keep the keyboard. An island that went key over a dictation
        // session would sit between the person and the field they are dictating
        // into, which is the one thing the session must never do.
        NotchService.shared.presentTalkify(presentation, takeFocus: kind == .drop)
    }

    override func commitParkedFrame() {
        // The island has no parked frame to draw: presenting it is the reveal,
        // and the reveal's animation runs on the model the core sets next.
    }

    override func orderWindowOut() {
        guard let lease else { return }
        NotchService.shared.removeTalkify(id: lease.id)
        self.lease = nil
    }

    override func applyAcceptsMouse(_ acceptsMouse: Bool) {
        // Only a drop surface takes the pointer, and the island page that
        // draws it is interactive in Sadoyo's island already; a dictation
        // session is display-only, which the page respects by having nothing
        // to click. Sadoyo's island window keeps its own mouse state, which
        // the notch chrome needs for every other module, so the stage does not
        // reach past the page to the window.
    }

    /// The display the shape opens on: the focused display when Sadoyo knows
    /// it, else the pointer's, else the main one — Talkify's placement rule,
    /// over Sadoyo's screens.
    override func screen(preferring displayID: CGDirectDisplayID?) -> TalkifyHUDScreenSnapshot? {
        TalkifyHUDPlacement.selectDisplay(
            from: Self.currentScreens(),
            targetDisplayID: displayID,
            pointerLocation: NSEvent.mouseLocation
        )
    }

    // MARK: - The page

    @ViewBuilder
    private func pageView(
        for kind: TalkifyPresentation.Kind,
        screen: TalkifyHUDScreenSnapshot,
        settings: TalkifyDictationSessionSettings
    ) -> some View {
        switch kind {
        case .dictation:
            TalkifyDictationIslandView(settings: settings, content: dictationContent, screen: screen)
        case .drop:
            TalkifyDropIslandView(
                settings: settings,
                drop: dropContent,
                onDrop: { [weak self] index in self?.forwardDrop(index) },
                onCardEvent: { [weak self] event in self?.forwardCardEvent(event) }
            )
        }
    }

    private func forwardDrop(_ index: Int) { onDropReceived?(index) }
    private func forwardCardEvent(_ event: TalkifyHUDCardEvent) { onCardEvent?(event) }
}
