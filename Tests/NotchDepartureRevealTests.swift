// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// The rule a collapse uses to bring its resting content back, run against the
/// production code with the settle and the window's committed resting surface
/// supplied as facts.
///
/// A departing page leaves with the shape, and the island's content is one
/// shared hosting view per window: SwiftUI applies the swap to the resting
/// surface on its own update cycle. Revealing on the settle alone showed,
/// inside the closing shape, the page the island had just closed on - the
/// capture list a dismissed screenshot preview falls back to, a page chosen
/// from the sections list, and the page a display's copy carried. A report
/// reaches a departure only from the window that owns it and the generation
/// that armed it: another display's copy, or an older departure's render,
/// cannot release a mask that is not theirs.
enum NotchDepartureRevealTests {
    /// The window that carried the page: its shape's settle, and whether the
    /// masked content was handed back.
    final class Host {
        var departsContent = true
        private(set) var reveals = 0
        private var settled: (() -> Void)?

        func whenSettled(_ action: @escaping () -> Void) { settled = action }

        /// The shape's spring reached its resting size.
        func settle() { settled?() }

        func finishDeparture() {
            reveals += 1
            departsContent = false
        }
    }

    class State {
        var expanded = false
    }

    static func run(_ suite: TestSuite) {
        func departure(carriedByCopy: Bool = false) -> (Service, Host) {
            let host = Host()
            let service = Service()
            if carriedByCopy {
                // A copy carries the page: the island's own window is a
                // different one, and the copy is named by its display.
                service.windowHost = Host()
                service.mirrors[7] = Service.Mirror(host: host)
            } else {
                service.windowHost = host
            }
            service.beginDepartureReveal(on: host)
            return (service, host)
        }
        func generation(_ service: Service) -> UUID {
            guard let generation = service.departureRevealGeneration else {
                preconditionFailure("a live departure reports a generation")
            }
            return generation
        }

        // The blackout gate: collapse sets it before the page swaps for the
        // strip, and only the reveal - settle and resting commit, whichever
        // lands last - may clear it, so the activity never draws inside
        // the closing shape.
        let (gated, gatedHost) = departure()
        gated.collapsing = true
        gatedHost.settle()
        suite.expect(gated.collapsing,
                     "the shape's settle alone does not ungate the strip's activity")
        gated.restingSurfaceDidCommit(generation: generation(gated), hostDisplayID: nil)
        suite.expect(!gated.collapsing,
                     "the reveal ungates the strip's activity with the fade")

        // The click elsewhere: the shape settles while the main thread still has
        // the click's own work, so the swap out of the page comes later.
        let (late, lateHost) = departure()
        let lateGeneration = generation(late)
        lateHost.settle()
        suite.expect(lateHost.reveals == 0,
                     "a collapse keeps its content masked until the window commits its resting surface")
        late.restingSurfaceDidCommit(generation: lateGeneration, hostDisplayID: nil)
        suite.expect(lateHost.reveals == 1,
                     "the window's own committed resting surface arms the reveal once the shape has settled")
        late.restingSurfaceDidCommit(generation: lateGeneration, hostDisplayID: nil)
        suite.expect(lateHost.reveals == 1, "the resting surface arms the reveal once")

        // The automatic dismissal: the resting commit lands before the shape settles.
        let (early, earlyHost) = departure()
        early.restingSurfaceDidCommit(generation: generation(early), hostDisplayID: nil)
        suite.expect(earlyHost.reveals == 0,
                     "a resting surface already committed does not reveal while the shape is still closing")
        earlyHost.settle()
        suite.expect(earlyHost.reveals == 1, "the settle reveals content the window had committed")

        // The island's own window answers for the island's own departure: a
        // copy's report, named for its display, is not this window's fact.
        let (onOwn, ownHost) = departure()
        onOwn.restingSurfaceDidCommit(generation: generation(onOwn), hostDisplayID: 7)
        suite.expect(ownHost.reveals == 0,
                     "a copy's resting commit does not release the island's own departure")

        // A copy that carries the page answers for its own departure: the
        // island's own report, naming no display, says nothing about the copy,
        // and a third display's report says nothing about this copy.
        let (onCopy, copyHost) = departure(carriedByCopy: true)
        onCopy.restingSurfaceDidCommit(generation: generation(onCopy), hostDisplayID: nil)
        suite.expect(copyHost.reveals == 0,
                     "the island's own resting commit does not release a copy's departure")
        onCopy.restingSurfaceDidCommit(generation: generation(onCopy), hostDisplayID: 9)
        suite.expect(copyHost.reveals == 0,
                     "a third display's resting commit does not release this copy's departure")
        copyHost.settle()
        onCopy.restingSurfaceDidCommit(generation: generation(onCopy), hostDisplayID: 7)
        suite.expect(copyHost.reveals == 1,
                     "the copy that carried the page releases its own departure")

        // A second collapse owns the reveal: a superseded spring's settle and
        // the older generation's report say nothing about the departure running.
        let service = Service()
        service.windowHost = Host()
        let superseded = Host(), current = Host()
        service.mirrors[5] = Service.Mirror(host: superseded)
        service.mirrors[7] = Service.Mirror(host: current)
        service.beginDepartureReveal(on: superseded)
        service.beginDepartureReveal(on: current)
        suite.expect(superseded.reveals == 1,
                     "a superseded departure hands the window it masked back unmasked")
        service.restingSurfaceDidCommit(generation: generation(service), hostDisplayID: 7)
        superseded.settle()
        suite.expect(current.reveals == 0,
                     "a superseded departure's settle does not reveal the departure now running")
        current.settle()
        suite.expect(current.reveals == 1,
                     "the departure now running reveals on its own commit and settle")

        // A reopen owns the hosting layer: the departure hands the window back
        // unmasked so the opened page is never left hidden, and reveals no more.
        let (reopened, reopenedHost) = departure()
        let reopenedGeneration = generation(reopened)
        reopened.expanded = true
        reopenedHost.settle()
        suite.expect(reopenedHost.reveals == 1,
                     "a reopen releases the mask a departure armed, so the new page is not hidden")
        reopened.expanded = false
        reopened.restingSurfaceDidCommit(generation: reopenedGeneration, hostDisplayID: nil)
        suite.expect(reopenedHost.reveals == 1, "the report of an obsolete departure reveals nothing")

        // No departure is running, so a resting surface asks for nothing.
        let idle = Service()
        let idleHost = Host()
        idle.restingSurfaceDidCommit(generation: UUID(), hostDisplayID: nil)
        idleHost.settle()
        suite.expect(idleHost.reveals == 0, "a resting surface with no departure reveals nothing")

        // A dismissed preview is removed in the collapse's own transaction, and
        // its content is cleared only as the reveal hands the resting surface
        // over - never while the closing shape can still show it.
        let (capture, captureHost) = departure()
        let id = UUID()
        capture.captureID = id
        capture.departingCaptureRemovalID = id
        captureHost.settle()
        suite.expect(capture.captureID == id,
                     "a departing capture stays installed while the shape is closing")
        capture.restingSurfaceDidCommit(generation: generation(capture), hostDisplayID: nil)
        suite.expect(captureHost.reveals == 1 && capture.clearCaptureCalls == 1 && capture.captureID == nil,
                     "the reveal clears the departing capture once the resting surface is on screen")

        // A newer capture is never cleared by an older departure's reveal.
        let (stale, staleHost) = departure()
        stale.captureID = UUID()
        stale.departingCaptureRemovalID = UUID()
        staleHost.settle()
        stale.restingSurfaceDidCommit(generation: generation(stale), hostDisplayID: nil)
        suite.expect(staleHost.reveals == 1 && stale.clearCaptureCalls == 0 && stale.captureID != nil,
                     "a departure never clears a capture it does not own")

        // A resting surface the view never commits - the island hidden at rest,
        // a fullscreen surface - must not leave the island masked forever, and
        // the bounded departure clears its capture on the way out.
        let (starved, starvedHost) = departure()
        let starvedID = UUID()
        starved.captureID = starvedID
        starved.departingCaptureRemovalID = starvedID
        starvedHost.settle()
        RunLoop.main.run(until: Date().addingTimeInterval(NotchMotion.departureHidden + 0.12))
        suite.expect(starvedHost.reveals == 1 && starved.clearCaptureCalls == 1,
                     "a departure whose commit never arrives is bounded by the departure's deadline")

        // A refresh landing mid-collapse keeps its state change but not its
        // own reveal: .reveal and .replace would remove the departure's
        // mask and fade the page back in inside the closing shape.
        suite.expect(Service.departureTransition(.reveal, departureRunning: true, expanded: false) == .none,
                     "a mid-collapse reveal is deferred to the departure's reveal")
        suite.expect(Service.departureTransition(.replace, departureRunning: true, expanded: false) == .none,
                     "a mid-collapse replace is deferred to the departure's reveal")
        suite.expect(Service.departureTransition(.depart, departureRunning: true, expanded: false) == .depart,
                     "the departure's own transition still arms the mask")
        suite.expect(Service.departureTransition(.dismiss, departureRunning: true, expanded: false) == .dismiss,
                     "a notice's ending keeps its own transition for the canvas to refuse")
        suite.expect(Service.departureTransition(.reveal, departureRunning: true, expanded: true) == .reveal,
                     "a reopen answers for itself")
        suite.expect(Service.departureTransition(.replace, departureRunning: false, expanded: false) == .replace,
                     "with no departure running, a replace presents as asked")
    }
}
