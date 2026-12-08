// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics

/// Shared by the green button and Window Layout to reserve a stable portion
/// of each display for Stage Manager.
enum WindowStageManagerSupport {
    private static let windowManagerDefaults = UserDefaults(suiteName: "com.apple.WindowManager")
    private static let dockDefaults = UserDefaults(suiteName: "com.apple.dock")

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
        // Manager strip. Preserve any inset the system has already applied.
        let desiredInset = screenFrame.width / 37
        let existingInset = onRight
            ? screenFrame.maxX - visibleFrame.maxX
            : visibleFrame.minX - screenFrame.minX
        let inset = min(max(0, desiredInset - existingInset), visibleFrame.width - 80)
        return CGRect(x: visibleFrame.minX + (onRight ? 0 : inset), y: visibleFrame.minY,
                      width: visibleFrame.width - inset, height: visibleFrame.height)
    }
}

extension NSScreen {
    var windowLayoutVisibleFrame: CGRect { WindowStageManagerSupport.visibleFrame(for: self) }
}
