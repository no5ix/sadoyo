// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// What one queued paste puts on the pasteboard.
enum XClipboardPasteItem {
    case text(String)
    /// A pasted image carries its PNG, and a TIFF for the targets that only
    /// read the older flavor.
    case image(png: Data, tiff: Data?)

    var kind: XClipboardKind {
        switch self {
        case .text: return .text
        case .image: return .image
        }
    }

    var text: String? {
        switch self {
        case .text(let text): return text
        case .image: return nil
        }
    }
}

/// Writes an entry to the pasteboard, brings the app that had focus before the
/// panel opened back to the front, and posts ⌘V.
///
/// The whole chain is cancellable. The spoon's had no cancel at all: a queue of
/// forty entries kept typing into whichever window had focus long after the
/// user had switched to something else, with no way to stop it short of
/// quitting. Every step here checks a generation, and `cancel()` from the
/// panel, from Escape or from `suspend()` retires it.
///
/// Capture is never switched off around these writes. Each write reports the
/// `changeCount` it produced so capture can ignore that one mutation, and the
/// chain deliberately writes nothing back afterwards: the spoon restored "the
/// newest entry", which is not the value that was on the pasteboard, so an
/// unrelated piece of the user's text could replace what they had just copied.
final class XClipboardPasteChain {
    private static let pasteboardTimeout: TimeInterval = 1.5
    /// A ⌘V posted under a Control the user is still holding becomes ⌃⌘V in the
    /// target. The wait is bounded so a stuck key cannot hold the chain open:
    /// 100 attempts at 15 ms is 1.5 s, then the paste goes ahead.
    private static let modifierAttempts = 100
    private static let modifierPoll: TimeInterval = 0.015
    private static let keyUpDelay: TimeInterval = 0.04

    private var generation = 0
    private var state: ChainState?
    /// Reports the change count of each write, for capture's fingerprint.
    var onWrite: ((Int, String?) -> Void)?
    var onBlocker: ((XClipboardPasteBlocker) -> Void)?
    var onFinished: (() -> Void)?

    private final class ChainState {
        let generation: Int
        let plan: [XClipboardTimedStep]
        let items: [XClipboardPasteItem]
        let destination: NSRunningApplication?
        var step = 0
        var item = 0
        var writes = 0

        init(generation: Int, plan: [XClipboardTimedStep], items: [XClipboardPasteItem],
             destination: NSRunningApplication?) {
            self.generation = generation
            self.plan = plan
            self.items = items
            self.destination = destination
        }
    }

    var isBusy: Bool { state != nil }

    /// Stops the chain, including any step already scheduled. The write that is
    /// already in flight cannot be recalled, and it is not written back: the
    /// user's own next copy simply replaces it.
    func cancel() {
        generation += 1
        state = nil
    }

    /// Runs a one-entry paste, or a queue in the given order. Returns false when
    /// the chain refused to start, with the reason on `onBlocker`, so the caller
    /// leaves the panel open and says why instead of closing on a paste that
    /// never happened.
    @discardableResult
    func run(items: [XClipboardPasteItem],
             destination: NSRunningApplication?,
             hidePanel: @escaping () -> Void) -> Bool {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.run(items: items, destination: destination,
                                               hidePanel: hidePanel) }
            return true
        }
        guard !items.isEmpty else {
            onBlocker?(.payload)
            return false
        }
        guard state == nil else {
            // One pasteboard. A second chain would interleave its writes with the
            // first and paste entries into the wrong place.
            onBlocker?(.unavailable)
            return false
        }
        // Checked before anything is written: a chain that cannot post ⌘V must
        // leave the user's clipboard exactly as it was.
        guard AXIsProcessTrusted() else {
            onBlocker?(.accessibility)
            return false
        }
        guard SecureInputMonitor.shared.holder == .off else {
            onBlocker?(.secureInput)
            return false
        }
        let next = generation + 1
        generation = next
        state = ChainState(generation: next, plan: Self.plan(for: items), items: items,
                           destination: destination)
        hidePanel()
        advance(generation: next)
        return true
    }

    private static func plan(for items: [XClipboardPasteItem]) -> [XClipboardTimedStep] {
        if items.count == 1 {
            // The write happens now; the spoon's visible timings follow it.
            return [XClipboardTimedStep(after: 0, step: .write)] + XClipboardSupport.singlePastePlan()
        }
        return XClipboardSupport.sequentialPastePlan(kinds: items.map(\.kind))
    }

    // MARK: - Stepping

    private func advance(generation: Int) {
        guard let state, state.generation == generation else {
            finish(generation: generation)
            return
        }
        guard state.step < state.plan.count else {
            finish(generation: generation)
            return
        }
        let timed = state.plan[state.step]
        state.step += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + timed.after) { [weak self] in
            guard let self, let state = self.state, state.generation == generation else { return }
            switch timed.step {
            case .activate:
                state.destination?.activate(options: [])
                self.advance(generation: generation)
            case .write:
                self.write(state: state, separator: false, generation: generation)
            case .separator:
                self.write(state: state, separator: true, generation: generation)
            case .pasteKey:
                self.postPasteKey(generation: generation, attempt: 0)
            case .next:
                state.item += 1
                self.advance(generation: generation)
            case .resume:
                self.finish(generation: generation)
            }
        }
    }

    private func finish(generation: Int) {
        guard state?.generation == generation else { return }
        state = nil
        onFinished?()
    }

    // MARK: - Writing

    private func write(state: ChainState, separator: Bool, generation: Int) {
        let item: XClipboardPasteItem?
        if separator {
            item = .text(XClipboardSupport.imageSeparator)
        } else if state.item >= 0, state.item < state.items.count {
            item = state.items[state.item]
        } else {
            item = nil
        }
        guard let item else {
            finish(generation: generation)
            return
        }
        let text = separator ? XClipboardSupport.imageSeparator : item.text
        GeneralPasteboardAccess.shared.async(timeout: Self.pasteboardTimeout, {
            (isExpired: () -> Bool) -> (Bool, Int)? in
            let pasteboard = NSPasteboard.general
            guard !isExpired() else { return nil }
            _ = pasteboard.clearContents()
            var succeeded = false
            if !isExpired() {
                switch item {
                case .text(let text):
                    succeeded = pasteboard.setString(text, forType: .string)
                case .image(let png, let tiff):
                    // PNG first: it is what the store keeps. The TIFF goes in
                    // alongside for the targets that read only the old flavor.
                    succeeded = pasteboard.setData(png, forType: .png)
                    if succeeded, let tiff, !isExpired() {
                        _ = pasteboard.setData(tiff, forType: .tiff)
                    }
                }
            }
            return (succeeded, pasteboard.changeCount)
        }, then: { [weak self] result in
            guard let self, self.state?.generation == generation else {
                // Cancelled mid-write. The mutation is already the pasteboard's,
                // so hand capture its fingerprint and stop.
                if let result { self?.onWrite?(result.1, nil) }
                return
            }
            guard let result, result.0 else {
                // No write, so nothing to paste. Stop the chain rather than
                // posting ⌘V into the user's own clipboard.
                self.state = nil
                self.onBlocker?(.payload)
                self.onFinished?()
                return
            }
            // Our mutation, fingerprinted, and capture keeps running.
            self.onWrite?(result.1, text)
            self.advance(generation: generation)
        })
    }

    // MARK: - ⌘V

    private func postPasteKey(generation: Int, attempt: Int) {
        guard state?.generation == generation else { return }
        let held = CGEventSource.flagsState(.combinedSessionState)
            .intersection([.maskCommand, .maskAlternate, .maskShift, .maskControl])
        guard held.isEmpty || attempt >= Self.modifierAttempts else {
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.modifierPoll) { [weak self] in
                self?.postPasteKey(generation: generation, attempt: attempt + 1)
            }
            return
        }
        guard let keyDown = CGEvent(keyboardEventSource: nil,
                                    virtualKey: CGKeyCode(XClipboardSupport.pasteKeyCode),
                                    keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: nil,
                                  virtualKey: CGKeyCode(XClipboardSupport.pasteKeyCode),
                                  keyDown: false) else {
            state = nil
            onBlocker?(.payload)
            onFinished?()
            return
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.keyUpDelay) { [weak self] in
            guard let self, self.state?.generation == generation else { return }
            keyUp.post(tap: .cghidEventTap)
            self.advance(generation: generation)
        }
    }
}
