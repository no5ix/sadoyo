// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// One of the selection toolbar's floating surfaces: the pill over the
/// selection, the AI answer, the replacement chooser.
///
/// It is an `OverlayPanel`, so a tiling window manager treats it as the
/// borderless overlay it is and leaves it alone. It is `.nonactivatingPanel`, so
/// pressing one of its buttons never activates this app: the frontmost
/// application stays the one that owns the user's text, and its caret and
/// selection survive the click. The toolbar's rule is unchanged — it never takes
/// the keyboard from anybody.
///
/// It does become key, and that is deliberate. Every control on these surfaces is
/// a SwiftUI `Button`, and a SwiftUI control in a window that cannot become key
/// does not reliably report its click: the bar shows, the button highlights, and
/// nothing happens, which is the symptom this file used to cause. Becoming key
/// buys the click. It costs one thing, and the cost is paid in the right place:
/// while this app is the frontmost one, a synthetic keystroke would be answered
/// by this app's own window, so `SelectionToolbarCapture` hands focus back to the
/// app that owns the selection before it sends Cmd+C, and the cut does the same
/// before it sends Cmd+X.
final class SelectionToolbarPanel: OverlayPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Reports the pointer entering and leaving a surface, in AppKit.
///
/// SwiftUI's `onHover` is not enough on its own: these panels are borderless and
/// non-activating, so the pointer can sit over them while another app owns the
/// keyboard, and the hosting view's own tracking is not guaranteed to report it.
/// A pill that expands on a hover nobody reports is a
/// pill that never expands. This view owns an `NSTrackingArea` with
/// `.activeAlways`, so enter, exit, and move are delivered whatever app is
/// frontmost, and it re-checks the pointer when its frame changes so growing
/// the window under a resting pointer is not read as the pointer leaving.
final class SelectionToolbarHoverView: NSView {
    /// Called with true on entering, false on leaving. Only transitions fire.
    var onHover: ((Bool) -> Void)?

    private var tracking: NSTrackingArea?
    private var inside = false

    override var mouseDownCanMoveWindow: Bool { false }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking {
            removeTrackingArea(tracking)
            self.tracking = nil
        }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.activeAlways, .mouseEnteredAndExited, .mouseMoved, .inVisibleRect],
                                  owner: self,
                                  userInfo: nil)
        addTrackingArea(area)
        tracking = area
        // The frame changed under a pointer that never moved: reconcile, so a
        // window that grew around the pointer keeps reporting it as inside.
        reconcile()
    }

    override func mouseEntered(with event: NSEvent) {
        setInside(bounds.contains(convert(event.locationInWindow, from: nil)))
    }

    override func mouseExited(with event: NSEvent) {
        setInside(false)
    }

    override func mouseMoved(with event: NSEvent) {
        setInside(bounds.contains(convert(event.locationInWindow, from: nil)))
    }

    /// The pointer's current position, measured against this view's bounds.
    private func reconcile() {
        guard let window else { return }
        let local = convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        setInside(bounds.contains(local))
    }

    private func setInside(_ value: Bool) {
        guard value != inside else { return }
        inside = value
        onHover?(value)
    }
}

/// Presents one surface, places it, and takes it away.
///
/// The pill's frame comes from `SelectionToolbarSupport`'s geometry, so
/// `show(_:frame:)` uses it exactly. The answer panels are measured from their
/// content and clamped into the screen they land on: a four-column replacement
/// chooser beside a narrow window must not run off the display.
///
/// The content is an `NSHostingView` inside a `SelectionToolbarHoverView`, not a
/// view controller: the window's content view is the hover host, and the SwiftUI
/// tree follows the window as it grows.
final class SelectionToolbarPanelController {
    /// The pointer entering and leaving this surface, whatever app is frontmost.
    var onHover: ((Bool) -> Void)?

    private var host: NSHostingView<AnyView>?
    private var hoverHost: SelectionToolbarHoverView?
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
        let host = NSHostingView(rootView: AnyView(view))
        let hover = SelectionToolbarHoverView(frame: CGRect(origin: .zero, size: frame.size))
        hover.onHover = { [weak self] hovering in self?.onHover?(hovering) }
        hover.addSubview(host)
        host.frame = hover.bounds
        host.autoresizingMask = [.width, .height]
        self.host = host
        self.hoverHost = hover
        let panel = SelectionToolbarPanel(contentRect: frame,
                                          styleMask: [.borderless, .nonactivatingPanel],
                                          backing: .buffered,
                                          defer: false)
        panel.contentView = hover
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

    /// Puts new content in the surface that is already open and leaves the
    /// window's frame alone. Used by the pill: its frame is computed geometry,
    /// and a fitting-size guess for a view pinned to `maxWidth: .infinity` would
    /// shrink the bar inside its own window.
    func updateContent<V: View>(_ view: V) {
        host?.rootView = AnyView(view)
    }

    /// Resizes the window to its content, keeping its top left, and clamps it
    /// into the screen under it.
    func refit() {
        guard let panel, let host else { return }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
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
            hoverHost = nil
            return
        }
        self.panel = nil
        self.host = nil
        self.hoverHost = nil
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
        hoverHost = nil
    }

    /// The screen a surface sits on, by its own rect: a drag can end on any
    /// display, and the clamp must be the display the pill is on.
    private func screenFor(_ frame: CGRect) -> NSScreen? {
        let centre = CGPoint(x: frame.midX, y: frame.midY)
        return NSScreen.screens.first { $0.frame.contains(centre) } ?? NSScreen.main
    }
}
