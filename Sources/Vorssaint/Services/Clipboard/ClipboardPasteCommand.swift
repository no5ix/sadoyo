// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// Delivers one paste to an application by pressing that application's own
/// Paste command over Accessibility.
///
/// A synthetic Cmd+V posted at the HID event tap is routed by the window
/// server to whichever window holds keyboard focus. The clipboard history
/// panel is a non-activating panel that `showPanel` makes key, so for a beat
/// after a card is clicked the panel, and not the application being pasted
/// into, can be the window that receives the keystroke. Safari is where that
/// shows: WebKit content adopts keyboard focus later than a Cocoa text field,
/// so the keystroke can land on a panel that is on its way off screen and the
/// target receives nothing.
///
/// A menu press has no focus routing to lose. It is addressed to the target by
/// pid, and AppKit dispatches it to that application's own current first
/// responder, so the panel's window state is not in the path at all. The item
/// is found by key equivalent, command character `V` with the Command modifier
/// and nothing else, and never by its localized title: the same rule the
/// matching-style press uses for its Cmd+Opt+Shift+V item.
///
/// The press is attempted first and the addressed keystroke stays the
/// fallback, so an app with no menu bar, no Paste command, a Paste command
/// that is disabled, or an unreadable menu bar is pasted the way it was
/// pasted before.
enum ClipboardPasteCommand {
    enum Outcome: Equatable {
        /// The target's own Paste command ran, so the target read the payload
        /// at press time and the pasteboard is free to change again.
        case pressed
        /// An enabled item was found and the press was refused.
        case pressRefused
        /// Nothing to press: no Cmd+V item, an item that is not enabled, an
        /// unreadable menu bar, a walk that ran out of its bound, or a target
        /// that cannot be addressed at all.
        case unavailable
    }

    /// The walk's own result. `noItem` is separated from `unavailable` because
    /// only a walk that reached its end without a match is evidence about the
    /// application, and only that evidence is cached.
    private enum Walk: Equatable {
        case pressed
        case pressRefused
        case noItem
        case unavailable
    }

    /// A busy target must not hold a thread for Accessibility's multi-second
    /// default. Every element the walk touches gets this bound, as the
    /// matching-style press gives.
    private static let messagingTimeout: Float = 0.25
    /// Depth 3 is a direct item of a top level menu (bar, bar item, menu,
    /// item), which is where every app keeps its Paste command. Anything deeper
    /// is out of reach on purpose.
    private static let maximumDepth = 3
    /// A pathological menu bar must not stall the press. Reaching the cap makes
    /// the walk incomplete, which is reported as unavailable and is not cached.
    private static let maximumVisited = 240

    /// pids whose menu bar was walked to its end with no Cmd+V item, so a
    /// multi-item batch does not walk it again for every item. Main thread,
    /// like every paste path that reads it. An app gets another chance after a
    /// relaunch, which is a new pid, and the addressed keystroke covers it in
    /// the meantime.
    private static var knownWithoutItem: [pid_t: Bool] = [:]

    /// Resolves and presses `pid`'s Paste command, then reports the outcome on
    /// the main thread. The walk reads the target's menu bar and an
    /// unresponsive target can use the whole bound, so it never runs on main;
    /// the pid cache stays on main and is only ever touched there.
    static func press(pid: pid_t, completion: @escaping (Outcome) -> Void) {
        guard pid > 0, pid != ProcessInfo.processInfo.processIdentifier else {
            completion(.unavailable)
            return
        }
        guard knownWithoutItem[pid] != true else {
            completion(.unavailable)
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let walk = pressSynchronously(pid: pid)
            DispatchQueue.main.async {
                if walk == .noItem {
                    knownWithoutItem[pid] = true
                    if knownWithoutItem.count > 64 { knownWithoutItem.removeAll() }
                }
                let outcome: Outcome
                switch walk {
                case .pressed: outcome = .pressed
                case .pressRefused: outcome = .pressRefused
                case .noItem, .unavailable: outcome = .unavailable
                }
                completion(outcome)
            }
        }
    }

    /// Hands one payload to `pid` the way Direct Dictation's "Insert into the
    /// app" does: the target's own Paste command first, an addressed Cmd+V only
    /// when there is nothing to press, and no activation of the target.
    ///
    /// Leaving the target alone is the point. `NSRunningApplication.activate`
    /// and the Accessibility frontmost write order the target's windows forward,
    /// so a two-window Safari was raised by a clipboard history paste; the two
    /// routes here are addressed to the pid, so the window that holds the
    /// insertion point receives the payload and the target's other windows stay
    /// where they were.
    ///
    /// Resolves on the main thread: true when a route ran, false when neither
    /// one could.
    @MainActor
    static func deliver(to pid: pid_t) async -> Bool {
        await withCheckedContinuation { continuation in
            press(pid: pid) { outcome in
                switch outcome {
                case .pressed:
                    continuation.resume(returning: true)
                case .pressRefused, .unavailable:
                    continuation.resume(returning: postAddressedPaste(to: pid))
                }
            }
        }
    }

    /// Cmd+V posted to the target's pid, the route the selection toolbar uses
    /// for its Copy and Cut. The keystroke enters the target's own event queue,
    /// so the window server's keyboard-focus routing is not in the path and no
    /// window is raised on the way.
    private static func postAddressedPaste(to pid: pid_t) -> Bool {
        guard pid > 0,
              let source = CGEventSource(stateID: .combinedSessionState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else {
            return false
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.postToPid(pid)
        keyUp.postToPid(pid)
        return true
    }

    /// The walk, on a worker thread: it touches only the target's Accessibility
    /// elements and returns a value, and every cache write is handed back to
    /// the main thread.
    private static func pressSynchronously(pid: pid_t) -> Walk {
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, messagingTimeout)
        guard let menuBar: AXUIElement = attribute(kAXMenuBarAttribute, from: application) else {
            // A read failure is a busy or menu-bar-less process, not evidence
            // that the app has no Paste command, so it is not cached.
            return .unavailable
        }
        var visited = 0
        var truncated = false
        guard let item = findPasteItem(in: menuBar, depth: 0,
                                       visited: &visited, truncated: &truncated) else {
            return truncated ? .unavailable : .noItem
        }
        return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
            ? .pressed : .pressRefused
    }

    /// The first item in the menu bar whose key equivalent is a plain Cmd+V and
    /// that is enabled. A Paste command the app has disabled right now is not a
    /// press target: the app is saying it has nothing to paste into, and the
    /// keystroke fallback does exactly what its own Paste would do.
    private static func findPasteItem(in element: AXUIElement,
                                      depth: Int,
                                      visited: inout Int,
                                      truncated: inout Bool) -> AXUIElement? {
        guard depth <= maximumDepth else { return nil }
        guard visited < maximumVisited else {
            truncated = true
            return nil
        }
        visited += 1
        AXUIElementSetMessagingTimeout(element, messagingTimeout)

        if isPasteEquivalent(element) { return element }
        guard depth < maximumDepth else { return nil }

        let children: [AXUIElement] = attribute(kAXChildrenAttribute, from: element) ?? []
        for child in children {
            if let match = findPasteItem(in: child, depth: depth + 1,
                                         visited: &visited, truncated: &truncated) {
                return match
            }
        }
        return nil
    }

    /// `kAXMenuItemCmdCharAttribute` is a menu item's key-equivalent character
    /// and `kAXMenuItemCmdModifiersAttribute` the modifiers beyond Command, the
    /// shift (1) and option (2) bits. Zero means Command alone, so this is the
    /// app's ordinary Paste and never Paste and Match Style, a Paste that moves
    /// a selection, or an app's own Cmd+Shift+V.
    private static func isPasteEquivalent(_ element: AXUIElement) -> Bool {
        guard let command: String = attribute(kAXMenuItemCmdCharAttribute, from: element),
              command.uppercased() == "V" else { return false }
        guard let modifiers: NSNumber = attribute(kAXMenuItemCmdModifiersAttribute, from: element),
              modifiers.uint32Value == 0 else { return false }
        guard let enabled: NSNumber = attribute(kAXEnabledAttribute, from: element),
              enabled.boolValue else { return false }
        return true
    }

    private static func attribute<T>(_ name: String, from element: AXUIElement) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else {
            return nil
        }
        return value as? T
    }
}
