// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// The rule a collapse uses to bring its resting content back, run against the
/// production code with the settle and the view's draw supplied as facts.
///
/// A departing page leaves with the shape, and the island's content is one shared
/// hosting view: SwiftUI applies the swap to the resting surface on its own update
/// cycle. Revealing on the settle alone showed, inside the closing shape, the page
/// the island had just closed on - the capture list a dismissed screenshot preview
/// falls back to, and the page a section chose.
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
        func departure() -> (Service, Host) {
            let host = Host()
            let service = Service()
            service.beginDepartureReveal(on: host)
            return (service, host)
        }

        // The click elsewhere: the shape settles while the main thread still has
        // the click's own work, so the swap out of the page comes later.
        let (late, lateHost) = departure()
        lateHost.settle()
        suite.expect(lateHost.reveals == 0,
                     "a collapse keeps its content masked until the view draws the resting surface")
        late.restingSurfaceDidDraw()
        suite.expect(lateHost.reveals == 1,
                     "the view's own draw arms the reveal once the shape has settled")
        late.restingSurfaceDidDraw()
        suite.expect(lateHost.reveals == 1, "the resting surface arms the reveal once")

        // The automatic dismissal: the swap lands before the shape settles.
        let (early, earlyHost) = departure()
        early.restingSurfaceDidDraw()
        suite.expect(earlyHost.reveals == 0,
                     "a resting surface already drawn does not reveal while the shape is still closing")
        earlyHost.settle()
        suite.expect(earlyHost.reveals == 1, "the settle reveals content the view had drawn")

        // A reopen owns the hosting layer: its departure is not this one's.
        let (reopened, reopenedHost) = departure()
        reopened.expanded = true
        reopenedHost.settle()
        suite.expect(reopenedHost.reveals == 0,
                     "an obsolete departure is never finished over a newer presentation")
        reopened.expanded = false
        reopened.restingSurfaceDidDraw()
        suite.expect(reopenedHost.reveals == 0,
                     "the draw of an obsolete departure reveals nothing")

        // A second collapse owns the reveal: a superseded spring's settle says
        // nothing about the departure now running.
        let service = Service()
        let superseded = Host(), current = Host()
        service.beginDepartureReveal(on: superseded)
        service.beginDepartureReveal(on: current)
        service.restingSurfaceDidDraw()
        superseded.settle()
        suite.expect(current.reveals == 0,
                     "a superseded departure's settle does not reveal or clear the departure now running")
        current.settle()
        suite.expect(current.reveals == 1, "the departure now running reveals on its own settle")

        // No departure is running, so the resting surface asks for nothing.
        let idle = Service()
        let idleHost = Host()
        idle.restingSurfaceDidDraw()
        idleHost.settle()
        suite.expect(idleHost.reveals == 0, "a resting surface with no departure reveals nothing")

        // A resting surface the view never draws - the island hidden at rest, a
        // fullscreen surface - must not leave the island masked forever.
        let (_, starvedHost) = departure()
        starvedHost.settle()
        RunLoop.main.run(until: Date().addingTimeInterval(NotchMotion.departureHidden + 0.12))
        suite.expect(starvedHost.reveals == 1,
                     "a departure whose draw never arrives is bounded by the departure's deadline")
    }
}
