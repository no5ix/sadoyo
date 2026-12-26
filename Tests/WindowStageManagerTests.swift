// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics

enum WindowStageManagerTests {
    static func run(_ suite: TestSuite) {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let visible = CGRect(x: 0, y: 48, width: 1440, height: 827)
        for (enabled, active, hidden): (Bool, Bool, Bool?) in [
            (false, true, false), (true, false, false), (true, true, true), (true, true, nil)
        ] {
            let unchanged = WindowStageManagerSupport.adjustedFrame(
                visibleFrame: visible, screenFrame: screen, enabled: enabled,
                stageManagerEnabled: active, autoHide: hidden, dockPosition: nil)
            suite.expect(unchanged == visible,
                         "Stage Manager off, hidden or unknown preserves the frame")
        }
        func adjusted(dock: String? = nil, rtl: Bool = false,
                      screenFrame: CGRect = CGRect(x: 0, y: 0, width: 1440, height: 900),
                      visibleFrame: CGRect = CGRect(x: 0, y: 48, width: 1440, height: 827)) -> CGRect {
            WindowStageManagerSupport.adjustedFrame(
                visibleFrame: visibleFrame, screenFrame: screenFrame, enabled: true,
                stageManagerEnabled: true, autoHide: false, dockPosition: dock,
                rightToLeft: rtl)
        }
        let reservedWidth = screen.width / 37
        let reserved = adjusted()
        suite.expect(abs(reserved.minX - reservedWidth) < 0.01
                && abs(reserved.width - (visible.width - reservedWidth)) < 0.01
                && reserved.minY == visible.minY && reserved.height == visible.height,
                     "Stage Manager reserves exactly one thirty-seventh of the display width")
        suite.expect(abs(adjusted().minX - reservedWidth) < 0.01,
                     "the reservation is fixed and independent of Stage Manager animation")
        let leftDock = CGRect(x: 60, y: 0, width: 1380, height: 875)
        let rightReserved = adjusted(dock: "left", visibleFrame: leftDock)
        suite.expect(rightReserved.minX == leftDock.minX
                && abs(rightReserved.width - (leftDock.width - reservedWidth)) < 0.01,
                     "a left Dock keeps its exclusion and reserves one thirty-seventh on the right")
        let rtlRight = adjusted(rtl: true)
        let dockRightRTL = adjusted(dock: "right", rtl: true)
        suite.expect(abs(rtlRight.maxX - (screen.maxX - reservedWidth)) < 0.01
                && abs(dockRightRTL.minX - reservedWidth) < 0.01,
                     "right-to-left desktops use the right strip unless the Dock occupies that side")
        suite.expect(adjusted() == reserved,
                     "the reserved width does not depend on Stage Manager animation or visible windows")
        let partiallyInset = CGRect(x: 20, y: 48, width: 1420, height: 827)
        let completedInset = adjusted(visibleFrame: partiallyInset)
        suite.expect(abs(completedInset.minX - reservedWidth) < 0.01
                && abs(completedInset.width - reserved.width) < 0.01,
                     "only the missing portion is added when the system has already inset the display")
        let neighbour = screen.offsetBy(dx: -1920, dy: 1080)
        let neighbourVisible = visible.offsetBy(dx: -1920, dy: 1080)
        let neighbourReserved = adjusted(screenFrame: neighbour, visibleFrame: neighbourVisible)
        suite.expect(abs(neighbourReserved.minX - (neighbour.minX + reservedWidth)) < 0.01
                && neighbourReserved.minY == neighbourVisible.minY
                && abs(neighbourReserved.width - (neighbourVisible.width - reservedWidth)) < 0.01,
                     "each display reserves one thirty-seventh of its own width, including negative origins")
        suite.expect(adjusted() == reserved,
                     "another display cannot change this display's fixed reservation")
        let alreadyInset = CGRect(x: 100, y: 48, width: 1340, height: 827)
        suite.expect(adjusted(visibleFrame: alreadyInset) == alreadyInset,
                     "an existing system inset is not charged twice")
        let narrow = CGRect(x: 0, y: 0, width: 100, height: 200)
        suite.expect(abs(adjusted(screenFrame: narrow, visibleFrame: narrow).width
                            - (narrow.width - narrow.width / 37)) < 0.01,
                     "the one-thirty-seventh reservation scales down on narrow displays")

        // Placements snap to the pixel grid, so the expectations state the
        // snapped frame: the reservation's fractional edges round outward, the
        // halves share their seam, and no edge is padded away.
        suite.expect(WindowLayoutGeometry.rect(for: .maximize, current: screen, visibleFrame: reserved) == reserved.integral,
                     "keyboard maximize fills all remaining space beside Stage Manager, snapped to the pixel grid")
        let left = WindowLayoutGeometry.rect(for: .leftHalf, current: screen, visibleFrame: reserved)
        let right = WindowLayoutGeometry.rect(for: .rightHalf, current: screen, visibleFrame: reserved)
        suite.expect(left.minX == reserved.minX.rounded(.down)
                             && left.maxX >= right.minX
                             && abs(left.maxX - reserved.midX) <= 1
                             && abs(right.minX - reserved.midX) <= 1
                             && right.maxX == visible.maxX,
                     "two halves tile the reduced frame without padding the opposite edge")
        let gapped = WindowLayoutGeometry.rect(for: .maximize, current: screen,
                                               visibleFrame: reserved, screenGap: 10)
        suite.expect(gapped == reserved.insetBy(dx: 10, dy: 10).integral,
                     "existing screen gaps are applied after reserving Stage Manager")
        suite.expect(WindowLayoutGeometry.rect(for: .restore, current: screen, visibleFrame: reserved) == screen
                && WindowLayoutGeometry.rect(for: .fullScreen, current: screen, visibleFrame: reserved) == screen,
                     "Restore and native full screen retain their existing pass-through geometry")
        suite.expect(Defaults.registeredDefaults[DefaultsKey.windowReserveStageManagerSpace] as? Bool == false,
                     "Stage Manager reservation is opt-in")
    }
}
