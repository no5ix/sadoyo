// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// One of the selection toolbar's floating surfaces: the pill over the
/// selection, the AI answer, the replacement chooser.
///
/// It is an `OverlayPanel`, so a tiling window manager treats it as the
/// borderless overlay it is and leaves it alone. It is `.nonactivatingPanel`
/// and never becomes key: the text the user is writing in the app underneath
/// keeps its caret, its selection and its keyboard focus, and a click on a
/// button here is a click, not a change of owner. That is also why the toolbar
/// can be summed up in one rule: it never takes the keyboard from anybody.
final class SelectionToolbarPanel: OverlayPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Presents one surface, places it, and takes it away.
///
/// The pill's frame comes from `SelectionToolbarSupport`'s geometry, so
/// `show(_:frame:)` uses it exactly. The answer panels are measured from their
/// content and clamped into the screen they land on: a four-column replacement
/// chooser beside a narrow window must not run off the display.
final class SelectionToolbarPanelController {
    private var host: NSHostingController<AnyView>?
    private(set) var panel: SelectionToolbarPanel?
    private var fade: DispatchWorkItem?

    var isVisible: Bool { panel?.isVisible == true }
    var frame: CGRect { panel?.frame ?? .zero }

    /// Orders the surface out at `frame`, fading in.
    func show<V: View>(_ view: V, frame: CGRect) {
        show(view, frame: frame, animated: true)
    }

    /// Orders the surface out at `frame`, with the fade the spoon's CSS did.
    func show<V: View>(_ view: V, frame: CGRect, animated: Bool) {
        let host = NSHostingController(rootView: AnyView(view))
        self.host = host
        let panel = SelectionToolbarPanel(contentRect: frame,
                                          styleMask: [.borderless, .nonactivatingPanel],
                                          backing: .buffered,
                                          defer: false)
        panel.contentViewController = host
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary,
                                    .transient, .ignoresCycle]
        panel.acceptsMouseMovedEvents = true
        panel.setFrame(frame, display: false)
        self.panel = panel
        panel.alphaValue = animated ? 0 : 1
        panel.orderFrontRegardless()
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        fade?.cancel()
        let work = DispatchWorkItem {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
            }
        }
        fade = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.01, execute: work)
    }

    /// Puts new content in the surface that is already open, and refits the
    /// window to it. Used by the answer panel: loading, then an answer, then a
    /// failure, all in the same window, so nothing jumps.
    func update<V: View>(_ view: V) {
        host?.rootView = AnyView(view)
        refit()
    }

    /// Resizes the window to its content, keeping its top left, and clamps it
    /// into the screen under it.
    func refit() {
        guard let panel, let host else { return }
        host.view.layoutSubtreeIfNeeded()
        let size = host.view.fittingSize
        guard size.width > 1, size.height > 1 else { return }
        let current = panel.frame
        var frame = CGRect(x: current.minX, y: current.maxY - size.height,
                           width: size.width, height: size.height)
        if let screen = screenFor(frame) {
            let visible = screen.visibleFrame
            frame.origin.x = min(max(frame.origin.x, visible.minX + 8), visible.maxX - frame.width - 8)
            frame.origin.y = min(max(frame.origin.y, visible.minY + 8), visible.maxY - frame.height - 8)
        }
        panel.setFrame(frame, display: true)
    }

    /// Moves the surface without touching its content: the pill growing from
    /// its compact 48 points to the full bar.
    func setFrame(_ frame: CGRect) {
        panel?.setFrame(frame, display: true)
    }

    /// Fades the surface away and orders it out. The panel object is dropped:
    /// the toolbar's surfaces are made when needed, so a switched-off feature
    /// leaves no window, no hosting view and no backing store behind it.
    func dismiss() {
        fade?.cancel()
        fade = nil
        guard let panel else {
            host = nil
            return
        }
        self.panel = nil
        self.host = nil
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.orderOut(nil)
            return
        }
        panel.alphaValue = 0.001
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.1
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 0
        }, completionHandler: { panel.orderOut(nil) })
    }

    /// Removes the surface with no fade, for a teardown.
    func removeImmediately() {
        fade?.cancel()
        fade = nil
        panel?.orderOut(nil)
        panel = nil
        host = nil
    }

    /// The screen a surface sits on, by its own rect: a drag can end on any
    /// display, and the clamp must be the display the pill is on.
    private func screenFor(_ frame: CGRect) -> NSScreen? {
        let centre = CGPoint(x: frame.midX, y: frame.midY)
        return NSScreen.screens.first { $0.frame.contains(centre) } ?? NSScreen.main
    }
}
