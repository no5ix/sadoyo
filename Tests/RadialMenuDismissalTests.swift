// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// The wheel's departure must be one visual act: a fade. The dismissal once
/// handed the keyboard back by ordering the panel out and straight front
/// again, and on a multi-display Mac that pair is visible on the display
/// holding the summoned app's key window: the wheel flashed mid-fade while
/// the pointer and the panel's own screen never moved. The flash is a real
/// WindowServer ordering sequence no headless test can watch, so these
/// tests pin the shape of the departure - no window ordering inside the
/// fade, the keyboard leaving through resignKey - and run the fading-wheel
/// bookkeeping for real on the declarations generate_sources.py extracts.
enum RadialMenuDismissalTests {
    private static let servicePath =
        "Sources/Vorssaint/Services/RadialMenu/RadialMenuService.swift"

    static func run(_ suite: TestSuite) {
        let source = (try? String(contentsOfFile: servicePath, encoding: .utf8)) ?? ""
        suite.expect(!source.isEmpty, "\(servicePath) is readable from the repository root")
        if source.isEmpty { return }

        let motion = block(in: source, start: "private enum WheelMotion {") ?? ""
        let dismiss = function(in: motion, start: "static func dismiss(") ?? ""
        let handback = function(in: motion, start: "private static func handKeyboardBack(") ?? ""
        let present = function(in: motion, start: "static func present(") ?? ""
        suite.expect(!motion.isEmpty && !dismiss.isEmpty && !handback.isEmpty && !present.isEmpty,
                     "the wheel keeps its present, dismiss and keyboard-handback")

        // The flash itself: the panel was hidden and shown again at full
        // strength at the top of every dismissal that held key, and when the
        // summoned app's key window sat on an external display the pair
        // committed on separate frames. No ordering of the panel may live
        // inside the fade; its only order-out happens in the caller's
        // completion, once the panel is transparent.
        suite.expect(!dismiss.contains("orderOut") && !dismiss.contains("orderFront"),
                     "the fade-out performs no window ordering, so it cannot blink on any display")
        suite.expect(dismiss.contains("handKeyboardBack(from: panel)"),
                     "the keyboard is given back on the first frame of the fade")
        suite.expect(dismiss.contains("panel.animator().alphaValue = 0")
                         && dismiss.contains("panel.ignoresMouseEvents = true"),
                     "the wheel fades to transparent while clicks pass through below")

        // The keyboard handback resigns key in place - as the notch island
        // does - and moves key to Vorssaint's own window only while
        // Vorssaint is frontmost, so summoning over another app can never
        // leave that app answering to a Sadoyo key window.
        suite.expect(handback.contains("panel.isKeyWindow") && handback.contains("panel.resignKey()"),
                     "a fading panel that holds key resigns key in place")
        suite.expect(handback.contains("NSWorkspace.shared.frontmostApplication")
                         && handback.contains("ProcessInfo.processInfo.processIdentifier"),
                     "the keyboard lands on Vorssaint's own window only while Vorssaint is frontmost")
        suite.expect(handback.contains("$0 !== panel") && handback.contains("canBecomeMain")
                         && handback.contains("next.makeKey()"),
                     "with Vorssaint frontmost the keyboard goes to its next regular visible window")

        // The opening keeps its contract: ordered in transparent, bloomed by
        // the animation, so the fix cannot push the flash to the open side.
        let transparent = present.range(of: "panel.alphaValue = 0")
        suite.expect(transparent != nil
                         && present.range(of: "panel.orderFrontRegardless()",
                                          range: transparent!.lowerBound..<present.endIndex) != nil,
                     "the animated path orders the panel in transparent, never at full strength")

        // PanelDismissal, run for real on the extracted class: a hidden
        // panel completes inline, and the finished dismissal leaves nothing
        // in flight for a stale completion to disturb.
        let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 64, height: 64),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: true)
        let dismissal = PanelDismissal()
        suite.expect(!dismissal.isActive, "a resting wheel has no dismissal in flight")
        var finished = 0
        dismissal.begin(panel) { finished += 1 }
        suite.expect(finished == 1, "a dismissal of a hidden panel finishes exactly once, inline")
        suite.expect(!dismissal.isActive, "a finished dismissal stops guarding the panel")
        suite.expect(!panel.isVisible, "the finished dismissal leaves the panel off screen")
        var cancelled = 0
        dismissal.cancel { cancelled += 1 }
        suite.expect(cancelled == 0, "a cancel after the finish runs no second finisher")
        var reopened = 0
        dismissal.begin(panel) { reopened += 1 }
        suite.expect(reopened == 1, "a wheel dismissed twice in a row closes cleanly twice")

        // The stale-completion guard, pinned in source: begin captures a
        // token, every completion must match it, and cancel moves the token
        // so a summon mid-fade outlives its predecessor's animation.
        let bookkeeping = block(in: source, start: "final class PanelDismissal {") ?? ""
        suite.expect(bookkeeping.contains("let started = token")
                         && bookkeeping.contains("self.isActive, self.token == started"),
                     "an older fade cannot order the panel away under a newer session")
        suite.expect(bookkeeping.contains("token &+= 1"),
                     "begin and cancel move the token, so an old completion can never match")
    }

    /// The source block from a column-zero declaration to its closing brace.
    private static func block(in source: String, start: String) -> String? {
        guard let from = source.range(of: start) else { return nil }
        guard let close = source.range(of: "\n}", range: from.upperBound..<source.endIndex)
        else { return nil }
        return String(source[from.lowerBound..<close.upperBound])
    }

    /// A function inside an extracted enum: four-space closing brace.
    private static func function(in source: String, start: String) -> String? {
        guard let from = source.range(of: start) else { return nil }
        guard let close = source.range(of: "\n    }", range: from.upperBound..<source.endIndex)
        else { return nil }
        return String(source[from.lowerBound..<close.upperBound])
    }
}
