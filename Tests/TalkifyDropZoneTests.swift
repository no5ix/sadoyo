// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// Where a dragged file's pointer is, relative to the notch.
///
/// The gesture is progressive on the way in — crossing the top band makes the
/// island peek, continuing toward the notch opens it — and sticky once it
/// lands: an open target holds until the pointer is clear of the shape it
/// opened, and it never collapses back to a hint while the user is still over
/// the thing they are aiming at. The catch area is far wider than the notch so
/// the gesture is "throw it at the top of the screen", and the area an open
/// target tolerates is far larger than the band that opened it, because what it
/// opens is a shape roughly 110 points deep and up to 540 wide.
///
/// Coordinates are AppKit's: the origin is the bottom-left of the main display,
/// so the top edge is `maxY` and `depth` is measured down from it.
enum TalkifyDropZoneTests {
    static func run(_ suite: TestSuite) {
        if #available(macOS 26.0, *) {
            checks(suite)
        } else {
            suite.expect(true,
                         "the drop zone is macOS 26 only: this machine is older, so its rules were not exercised")
        }
    }

    @available(macOS 26.0, *)
    private static func checks(_ suite: TestSuite) {
        typealias Zone = TalkifyDropZone
        let display = CGRect(x: 0, y: 0, width: 1_920, height: 1_080)
        let top = display.maxY
        let centre = display.midX

        func zone(_ current: Zone, depth: CGFloat, offset: CGFloat, x: CGFloat? = nil) -> Zone {
            Zone.next(after: current,
                      at: CGPoint(x: x ?? (centre + offset), y: top - depth),
                      in: display)
        }

        // The published bands.
        suite.expect(Zone.openHeight == 64 && Zone.openReach == 260
                         && Zone.peekHeight == 140 && Zone.peekReach == 420
                         && Zone.holdHeight == 170 && Zone.holdReach == 330,
                     "the bands are the documented ones")
        // The band that opens is inside the band that hints, and the area an
        // open target holds is larger than the band that opened it: one number
        // for both closed the target while the pointer was still on the shape
        // it had just opened.
        suite.expect(Zone.openHeight < Zone.peekHeight && Zone.openReach < Zone.peekReach,
                     "the open band sits inside the peek band")
        suite.expect(Zone.openHeight < Zone.holdHeight && Zone.openReach < Zone.holdReach,
                     "an open target holds past the band that opened it")
        suite.expect(Zone.peekHeight < Zone.holdHeight,
                     "the hold reaches below the peek band, so a pointer on the opened shape keeps it")

        // Far from the notch: outside.
        suite.expect(zone(.outside, depth: 880, offset: 0) == .outside,
                     "a pointer mid-display is outside")
        suite.expect(zone(.outside, depth: 200, offset: 0) == .outside,
                     "below the peek band is outside")
        suite.expect(zone(.outside, depth: 100, offset: 500) == .outside,
                     "inside the peek band's depth but past its reach is outside")
        suite.expect(zone(.outside, depth: 100, offset: -600) == .outside,
                     "the reach is measured in both directions from the centre")

        // The peek band, edges included.
        suite.expect(zone(.outside, depth: 100, offset: 300) == .peek,
                     "the top band near the centre hints")
        suite.expect(zone(.outside, depth: 140, offset: 420) == .peek,
                     "the peek band's far corner is inside it")
        suite.expect(zone(.outside, depth: 141, offset: 0) == .outside,
                     "one point below the peek band's depth is outside it")
        suite.expect(zone(.outside, depth: 0, offset: 419) == .peek,
                     "a pointer on the display's top edge is inside the peek band")

        // The open band, edges included, from outside and from a peek.
        suite.expect(zone(.outside, depth: 30, offset: 100) == .open,
                     "the notch strip opens")
        suite.expect(zone(.peek, depth: 30, offset: 100) == .open,
                     "moving in from a peek opens: the gesture is progressive")
        suite.expect(zone(.outside, depth: 64, offset: 260) == .open,
                     "the open band's far corner is inside it")
        suite.expect(zone(.outside, depth: 65, offset: 0) == .peek,
                     "one point below the open band leaves only the hint")
        suite.expect(zone(.outside, depth: 30, offset: 261) == .peek,
                     "one point past the open reach leaves only the hint")
        suite.expect(zone(.peek, depth: 100, offset: 100) == .peek,
                     "staying in the top band keeps the hint")
        suite.expect(zone(.peek, depth: 880, offset: 0) == .outside,
                     "leaving the band from a peek goes outside, not backwards to a hint")

        // Above the display's top edge (a pointer the window server reports
        // past the frame) is not "at the notch".
        suite.expect(zone(.outside, depth: -1, offset: 0) == .outside,
                     "a pointer above the display's top edge is outside")
        suite.expect(zone(.open, depth: -1, offset: 0) == .outside,
                     "an open target gives up above the display's top edge")
        suite.expect(zone(.open, depth: 0, offset: 0) == .open,
                     "a pointer exactly on the top edge holds the open target")

        // Sticky once open: the shape stays inside the hold area, and it never
        // falls back to a peek. A small move mid-drag closing the target was
        // the bug these numbers exist for.
        suite.expect(zone(.open, depth: 100, offset: 300) == .open,
                     "a pointer on the opened shape keeps it open, well below the band that opened it")
        suite.expect(zone(.open, depth: 170, offset: 330) == .open,
                     "the hold area's far corner still holds the target")
        suite.expect(zone(.open, depth: 171, offset: 0) == .outside,
                     "clear of the shape below, the target gives up")
        suite.expect(zone(.open, depth: 100, offset: 331) == .outside,
                     "clear of the shape to the side, the target gives up")
        suite.expect(zone(.open, depth: 100, offset: 400) == .outside,
                     "inside the peek band but clear of the shape: outside, never a peek")
        suite.expect(zone(.open, depth: 880, offset: 0) == .outside,
                     "a pointer far down the display gives the target up")

        // The same point, seen from each state: what the pointer was doing
        // first decides what it means now.
        let onTheShape = (depth: CGFloat(100), offset: CGFloat(300))
        suite.expect(zone(.outside, depth: onTheShape.depth, offset: onTheShape.offset) == .peek,
                     "a first visit to that point only hints")
        suite.expect(zone(.open, depth: onTheShape.depth, offset: onTheShape.offset) == .open,
                     "the same point holds a target the pointer already opened")

        // A display whose centre is elsewhere: the bands follow the display, not
        // the screen, and a pointer's offset is measured from that centre.
        let second = CGRect(x: 1_920, y: 0, width: 1_920, height: 1_080)
        suite.expect(Zone.next(after: .outside, at: CGPoint(x: 1_920 + 960, y: second.maxY - 20), in: second) == .open,
                     "the second display's own centre opens its own target")
        suite.expect(Zone.next(after: .outside, at: CGPoint(x: second.midX + 400, y: second.maxY - 20), in: second) == .peek,
                     "400 points from the second display's centre is a hint, not a target")
        suite.expect(Zone.next(after: .outside, at: CGPoint(x: 1_920, y: second.maxY - 20), in: second) == .outside,
                     "the second display's left edge is 960 points from its centre: outside")
        suite.expect(Zone.next(after: .outside, at: CGPoint(x: centre, y: top - 20), in: second) == .outside,
                     "the first display's centre is 960 points outside the second's reach")
        // A pointer outside the display's own box, at a depth measured from its
        // top: the guard is on depth, so a pointer above it is outside.
        suite.expect(Zone.next(after: .outside, at: CGPoint(x: second.midX, y: second.maxY + 40), in: second) == .outside,
                     "a pointer above the second display is outside it")

        // Swept invariants, over a grid of the whole top band and beyond: the
        // open target is never seen as a hint, and no zone answers for a
        // pointer above the display.
        var openWasPeek = false, openWasOutsideInsideHold = false, aboveAnswered = false
        var openImpliesOpenBand = false, peekImpliesPeekBand = false
        for depthStride in stride(from: CGFloat(-30), through: 220, by: 5) {
            for offsetStride in stride(from: CGFloat(0), through: 700, by: 10) {
                for sign in [CGFloat(1), -1] {
                    let offset = offsetStride * sign
                    let fromOpen = zone(.open, depth: depthStride, offset: offset)
                    if fromOpen == .peek { openWasPeek = true }
                    if depthStride >= 0 && depthStride <= Zone.holdHeight
                        && abs(offset) <= Zone.holdReach && fromOpen != .open {
                        openWasOutsideInsideHold = true
                    }
                    if depthStride < 0 && fromOpen != .outside { aboveAnswered = true }
                    for current in [Zone.outside, .peek] {
                        let answer = zone(current, depth: depthStride, offset: offset)
                        if answer == .open && (depthStride > Zone.openHeight || abs(offset) > Zone.openReach) {
                            openImpliesOpenBand = true
                        }
                        if answer == .peek && (depthStride > Zone.peekHeight || abs(offset) > Zone.peekReach) {
                            peekImpliesPeekBand = true
                        }
                        if depthStride < 0 && answer != .outside { aboveAnswered = true }
                    }
                }
            }
        }
        suite.expect(!openWasPeek, "an open target is never reported as a hint, at any point")
        suite.expect(!openWasOutsideInsideHold, "every point inside the hold area keeps an open target open")
        suite.expect(!aboveAnswered, "a pointer above the display's top edge is outside, from every state")
        suite.expect(!openImpliesOpenBand, "only the open band opens the target")
        suite.expect(!peekImpliesPeekBand, "only the peek band hints")
    }
}
