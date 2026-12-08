// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics

/// Shared by the green button and Window Layout. Window-server bounds are in
/// points and need no screen capture; no window titles or images are read.
enum WindowStageManagerSupport {
    private static let windowManagerDefaults = UserDefaults(suiteName: "com.apple.WindowManager")
    private static let dockDefaults = UserDefaults(suiteName: "com.apple.dock")
    private static var sampledAt: TimeInterval = -.infinity
    private static var sampledFrames: [CGRect] = []

    static func visibleFrame(for screen: NSScreen) -> CGRect {
        adjustedFrame(
            visibleFrame: screen.visibleFrame,
            screenFrame: screen.frame,
            enabled: UserDefaults.standard.bool(forKey: DefaultsKey.windowReserveStageManagerSpace),
            stageManagerEnabled: windowManagerDefaults?.bool(forKey: "GloballyEnabled") == true,
            autoHide: windowManagerDefaults?.object(forKey: "AutoHide") as? Bool,
            dockPosition: dockDefaults?.string(forKey: "orientation"),
            rightToLeft: Locale.current.language.characterDirection == .rightToLeft)
    }

    /// Keep the existing menu-bar and Dock exclusions and reserve a fixed
    /// 1/37 of the current display width on the side opposite the Dock.
    static func adjustedFrame(visibleFrame: CGRect,
                              screenFrame: CGRect,
                              enabled: Bool,
                              stageManagerEnabled: Bool,
                              autoHide: Bool?,
                              dockPosition: String?,
                              rightToLeft: Bool = false) -> CGRect {
        guard enabled, stageManagerEnabled, autoHide == false,
              visibleFrame.width > 80, visibleFrame.height > 0 else { return visibleFrame }
        let onRight = dockPosition == "left" || (dockPosition != "right" && rightToLeft)
        // Reserve a stable 1/37 of this display's width for the Stage
        // Manager strip. The live strip bounds vary during animation and can
        // be obscured by windows, making placement jump between widths.
        let inset = min(screenFrame.width / 37, visibleFrame.width - 80)
        return CGRect(x: visibleFrame.minX + (onRight ? 0 : inset), y: visibleFrame.minY,
                      width: visibleFrame.width - inset, height: visibleFrame.height)
    }

}

extension NSScreen {
    var windowLayoutVisibleFrame: CGRect { WindowStageManagerSupport.visibleFrame(for: self) }
}
