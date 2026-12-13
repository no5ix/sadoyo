// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Which pointer events a card's middle-click target claims: the wheel button
/// only. Left clicks, drags, and the right-click menu keep reaching the SwiftUI
/// card underneath, and the rule is stated here, away from the view, so it can
/// be tested. The Dock Preview card's middle click is the same shape.
enum SuxClipboardCardClick {
    static func handlesMiddleClick(eventType: NSEvent.EventType, buttonNumber: Int,
                                   point: CGPoint, bounds: CGRect, isHidden: Bool) -> Bool {
        (eventType == .otherMouseDown || eventType == .otherMouseUp)
            && buttonNumber == 2
            && !isHidden
            && bounds.contains(point)
    }
}
