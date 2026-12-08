// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics

enum WindowStageManagerTests {
    static func run(_ suite: TestSuite) {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let visible = CGRect(x: 0, y: 48, width: 1440, height: 827)
        let strip = CGRect(x: 8, y: 200, width: 120, height: 400)
        var reads = 0
        func frames() -> [CGRect] { reads += 1; return [strip] }
        for (enabled, active, hidden): (Bool, Bool, Bool?) in [
            (false, true, false), (true, false, false), (true, true, true), (true, true, nil)
        ] {
            let unchanged = WindowStageManagerSupport.adjustedFrame(
                visibleFrame: visible, screenFrame: screen, enabled: enabled,
                stageManagerEnabled: active, autoHide: hidden, dockPosition: nil,
                stripFrames: frames())
            suite.expect(unchanged == visible && reads == 0,
                         "Stage Manager off, hidden or unknown preserves the frame without reading windows")
        }
        func adjusted(_ rects: [CGRect], dock: String? = nil, rtl: Bool = false,
                      screenFrame: CGRect = CGRect(x: 0, y: 0, width: 1440, height: 900),
                      visibleFrame: CGRect = CGRect(x: 0, y: 48, width: 1440, height: 827)) -> CGRect {
            WindowStageManagerSupport.adjustedFrame(
                visibleFrame: visibleFrame, screenFrame: screenFrame, enabled: true,
                stageManagerEnabled: true, autoHide: false, dockPosition: dock,
                rightToLeft: rtl, stripFrames: rects)
        }
        let reservedWidth = screen.width / 37
        let reserved = adjusted([strip])
        suite.expect(abs(reserved.minX - reservedWidth) < 0.01
                && abs(reserved.width - (visible.width - reservedWidth)) < 0.01
                && reserved.minY == visible.minY && reserved.height == visible.height,
                     "Stage Manager reserves exactly one thirty-seventh of the display width")
        suite.expect(abs(adjusted([CGRect(x: 8, y: 200, width: 172, height: 400)]).minX
                            - reservedWidth) < 0.01 && reads == 0,
                     "the reservation is fixed and does not depend on measuring the live strip")
        let rightStrip = CGRect(x: 1312, y: 200, width: 120, height: 400)
        let leftDock = CGRect(x: 60, y: 0, width: 1380, height: 875)
        let rightReserved = adjusted([rightStrip], dock: "left", visibleFrame: leftDock)
        suite.expect(rightReserved.minX == leftDock.minX
                && abs(rightReserved.width - (leftDock.width - reservedWidth)) < 0.01,
                     "a left Dock keeps its exclusion and reserves one thirty-seventh on the right")
        let rtlRight = adjusted([rightStrip], rtl: true)
        let dockRightRTL = adjusted([strip], dock: "right", rtl: true)
        suite.expect(abs(rtlRight.maxX - (screen.maxX - reservedWidth)) < 0.01
                && abs(dockRightRTL.minX - reservedWidth) < 0.01,
                     "right-to-left desktops use the right strip unless the Dock occupies that side")
        suite.expect(adjusted([]) == reserved,
                     "an obscured or unavailable strip still receives the same fixed reservation")
        suite.expect(adjusted([screen, CGRect(x: 400, y: 200, width: 120, height: 400),
                               CGRect(x: 8, y: 200, width: 12, height: 12)]) == reserved,
                     "desktop overlays and dragged windows cannot change the reserved width")
        let neighbour = screen.offsetBy(dx: -1920, dy: 1080)
        let neighbourVisible = visible.offsetBy(dx: -1920, dy: 1080)
        let neighbourStrip = strip.offsetBy(dx: -1920, dy: 1080)
        let neighbourReserved = adjusted([strip, neighbourStrip], screenFrame: neighbour,
                                          visibleFrame: neighbourVisible)
        suite.expect(abs(neighbourReserved.minX - (neighbour.minX + reservedWidth)) < 0.01
                && neighbourReserved.minY == neighbourVisible.minY
                && abs(neighbourReserved.width - (neighbourVisible.width - reservedWidth)) < 0.01,
                     "each display reserves one thirty-seventh of its own width, including negative origins")
        suite.expect(adjusted([strip.offsetBy(dx: 0, dy: 1080)]) == reserved,
                     "another display's strip cannot change this display's fixed reservation")
        let alreadyInset = CGRect(x: 100, y: 48, width: 1340, height: 827)
        suite.expect(adjusted([], visibleFrame: alreadyInset) == alreadyInset,
                     "an existing system inset is not charged twice")
        let narrow = CGRect(x: 0, y: 0, width: 100, height: 200)
        suite.expect(adjusted([], screenFrame: narrow, visibleFrame: narrow).width == 80,
                     "fallback reservation never leaves less than the minimum layout width")

        func window(owner: String = "WindowManager", alpha: Double = 1) -> [String: Any] {
            [kCGWindowOwnerName as String: owner, kCGWindowAlpha as String: alpha,
             kCGWindowBounds as String: CGRect(x: -1912, y: -780, width: 120, height: 400)
                .dictionaryRepresentation]
        }
        let measured = WindowStageManagerSupport.stripFrames(
            from: [window(), window(owner: "Finder"), window(alpha: 0),
                   [kCGWindowOwnerName as String: "WindowManager"]], screenTop: 900)
        suite.expect(measured == [neighbourStrip],
                     "only visible WindowManager bounds are converted from Quartz into AppKit points")

        suite.expect(WindowLayoutGeometry.rect(for: .maximize, current: screen, visibleFrame: reserved) == reserved,
                     "keyboard maximize fills all remaining space beside Stage Manager")
        let left = WindowLayoutGeometry.rect(for: .leftHalf, current: screen, visibleFrame: reserved)
        let right = WindowLayoutGeometry.rect(for: .rightHalf, current: screen, visibleFrame: reserved)
        suite.expect(left.minX == reserved.minX && left.maxX == right.minX && right.maxX == visible.maxX,
                     "two halves tile the reduced frame without padding the opposite edge")
        let gapped = WindowLayoutGeometry.rect(for: .maximize, current: screen,
                                               visibleFrame: reserved, screenGap: 10)
        suite.expect(gapped == reserved.insetBy(dx: 10, dy: 10),
                     "existing screen gaps are applied after reserving Stage Manager")
        suite.expect(WindowLayoutGeometry.rect(for: .restore, current: screen, visibleFrame: reserved) == screen
                && WindowLayoutGeometry.rect(for: .fullScreen, current: screen, visibleFrame: reserved) == screen,
                     "Restore and native full screen retain their existing pass-through geometry")
        suite.expect(Defaults.registeredDefaults[DefaultsKey.windowReserveStageManagerSpace] as? Bool == false,
                     "Stage Manager reservation is opt-in")
    }
}
