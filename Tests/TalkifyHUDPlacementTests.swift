// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// Which display a Talkify surface opens on.
///
/// Talkify has one shape, and the two features that draw it ask for a display
/// rather than choosing one: the display holding the focused input wins, then
/// the display the pointer is on, then the main one — in that order, always. The
/// island's own adapter overrides the same rule with Sadoyo's knowledge of the
/// focused display, so this selection is the rule both features fall back on,
/// and it is the only reason a session's shape lands next to the words being
/// dictated rather than on the display macOS happens to call main.
///
/// The edge rule is the part a "simplification" breaks: `NSEvent.mouseLocation`
/// reports exactly `maxY` when the cursor rests at the top of a screen, so the
/// top and right edges are inside. The snapshot's own notch and menu-bar numbers
/// travel with the display that wins, because the window frame is built from
/// them.
enum TalkifyHUDPlacementTests {
    static func run(_ suite: TestSuite) {
        if #available(macOS 26.0, *) {
            checks(suite)
        } else {
            suite.expect(true,
                         "display placement is macOS 26 only: this machine is older, so its rules were not exercised")
        }
    }

    @available(macOS 26.0, *)
    private static func snapshot(_ id: CGDirectDisplayID, _ frame: CGRect,
                                 safeAreaTop: CGFloat = 0, menuBarHeight: CGFloat = 0) -> TalkifyHUDScreenSnapshot {
        TalkifyHUDScreenSnapshot(id: id, frame: frame, safeAreaTop: safeAreaTop,
                                 auxiliaryTopLeftArea: nil, auxiliaryTopRightArea: nil,
                                 menuBarHeight: menuBarHeight)
    }

    @available(macOS 26.0, *)
    private static func checks(_ suite: TestSuite) {
        typealias Placement = TalkifyHUDPlacement
        // The first element is the main display, matching `NSScreen.screens`.
        let main = snapshot(1, CGRect(x: 0, y: 0, width: 1920, height: 1080),
                            safeAreaTop: 32, menuBarHeight: 37)
        let right = snapshot(2, CGRect(x: 1920, y: 0, width: 1920, height: 1080), menuBarHeight: 0)
        let left = snapshot(3, CGRect(x: -1080, y: 0, width: 1080, height: 1440), menuBarHeight: 0)
        let displays = [main, right, left]

        suite.expect(Placement.selectDisplay(from: displays, targetDisplayID: 2,
                                             pointerLocation: CGPoint(x: 100, y: 500))?.id == 2,
                     "the display of the focused input wins over the pointer's display")
        suite.expect(Placement.selectDisplay(from: displays, targetDisplayID: 3,
                                             pointerLocation: CGPoint(x: 2_400, y: 500))?.id == 3,
                     "the requested display wins when the pointer is on a third one")
        suite.expect(Placement.selectDisplay(from: displays, targetDisplayID: 1,
                                             pointerLocation: CGPoint(x: 2_400, y: 500))?.id == 1,
                     "asking for the main display by id is honoured, not the pointer")
        // An id the app no longer has (a display unplugged between the focus
        // query and the claim) must fall through to the pointer, not vanish.
        suite.expect(Placement.selectDisplay(from: displays, targetDisplayID: 99,
                                             pointerLocation: CGPoint(x: 2_400, y: 500))?.id == 2,
                     "an unknown target display falls to the pointer's")
        suite.expect(Placement.selectDisplay(from: displays, targetDisplayID: nil,
                                             pointerLocation: CGPoint(x: 2_400, y: 500))?.id == 2,
                     "with no target, the pointer's display is chosen")
        suite.expect(Placement.selectDisplay(from: displays, targetDisplayID: nil,
                                             pointerLocation: CGPoint(x: -500, y: 100))?.id == 3,
                     "the pointer on a portrait display to the left is honoured")
        suite.expect(Placement.selectDisplay(from: displays, targetDisplayID: nil,
                                             pointerLocation: CGPoint(x: 960, y: 500))?.id == 1,
                     "the pointer on the main display keeps the shape on the main display")

        // The pointer in no display at all — a gap between two screens, or
        // under the menu bar of a setup whose coordinates do not line up —
        // leaves the main display, matching Talkify's placement.
        suite.expect(Placement.selectDisplay(from: displays, targetDisplayID: nil,
                                             pointerLocation: CGPoint(x: 1_900, y: -20))?.id == 1,
                     "a pointer below every display falls to the main display")
        suite.expect(Placement.selectDisplay(from: [right], targetDisplayID: nil,
                                             pointerLocation: CGPoint(x: 0, y: 0))?.id == 2,
                     "with the pointer on no listed display, the first is the main one")

        // The top and right edges are inside: the pointer resting at the top of
        // a screen reports exactly `maxY`, and that is the gesture this feature
        // is built around — a file thrown at the top of the display.
        suite.expect(Placement.selectDisplay(from: displays, targetDisplayID: nil,
                                             pointerLocation: CGPoint(x: 960, y: 1_080))?.id == 1,
                     "a pointer exactly at the main display's top edge is on it")
        suite.expect(Placement.selectDisplay(from: displays, targetDisplayID: nil,
                                             pointerLocation: CGPoint(x: 2_400, y: 1_080))?.id == 2,
                     "a pointer at the second display's top edge is on it")
        suite.expect(Placement.selectDisplay(from: displays, targetDisplayID: nil,
                                             pointerLocation: CGPoint(x: 1_920, y: 500))?.id == 1,
                     "a pointer on the shared edge is on the first display listing it, so the right edge is inside")
        suite.expect(Placement.selectDisplay(from: displays, targetDisplayID: nil,
                                             pointerLocation: CGPoint(x: 3_840, y: 500))?.id == 2,
                     "a pointer at the far right edge of the last display is on it")
        suite.expect(Placement.selectDisplay(from: displays, targetDisplayID: nil,
                                             pointerLocation: CGPoint(x: 1_920, y: 1_080))?.id == 1,
                     "the top-right corner of the main display belongs to the main display")
        suite.expect(Placement.selectDisplay(from: displays, targetDisplayID: nil,
                                             pointerLocation: CGPoint(x: 960, y: 1_081))?.id == 1,
                     "a pointer just above every display still falls to the main display")

        // The winner carries its own geometry: the window frame is built from
        // the notch and the menu-bar strip of the display that was picked, so a
        // selection that returned a rebuilt snapshot would put the shape over
        // the wrong strip.
        let chosen = Placement.selectDisplay(from: displays, targetDisplayID: 1,
                                             pointerLocation: CGPoint(x: 2_400, y: 500))
        suite.expect(chosen == main, "the chosen snapshot is that display's own, notch and menu bar included")
        let plain = snapshot(1, CGRect(x: 0, y: 0, width: 1920, height: 1080))
        suite.expect(Placement.selectDisplay(from: [plain, right], targetDisplayID: 1,
                                             pointerLocation: .zero)?.safeAreaTop == 0,
                     "the selection is by id and frame, not by the decorations a display carries")
        suite.expect(Placement.selectDisplay(from: [snapshot(4, CGRect(x: 0, y: 0, width: 100, height: 100),
                                                                   menuBarHeight: 24), main],
                                             targetDisplayID: nil,
                                             pointerLocation: CGPoint(x: 50, y: 50))?.menuBarHeight == 24,
                     "the menu-bar strip travels with the display the pointer is on")

        // Nothing to choose from.
        suite.expect(Placement.selectDisplay(from: [], targetDisplayID: nil, pointerLocation: .zero) == nil,
                     "no displays at all is answered, not crashed")
        suite.expect(Placement.selectDisplay(from: [], targetDisplayID: 7, pointerLocation: .zero) == nil,
                     "a target id with no displays is answered, not crashed")

        // A display with no area of its own cannot hold the pointer, so the
        // pointer elsewhere falls through to the main display.
        let zero = snapshot(5, .zero)
        suite.expect(Placement.selectDisplay(from: [zero, main], targetDisplayID: nil,
                                             pointerLocation: CGPoint(x: 500, y: 500))?.id == 1,
                     "a zero-frame display does not win the pointer")
    }
}
