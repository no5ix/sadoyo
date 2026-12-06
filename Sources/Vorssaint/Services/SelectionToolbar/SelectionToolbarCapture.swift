// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// The synthetic keystrokes this feature sends, and nothing else.
///
/// macOS suppresses a synthetic keystroke while Secure Event Input is on, and
/// while it is on the system gives no answer: a copy asked of a password field
/// is simply lost. Every caller therefore checks that input is not secure
/// before asking for one of these, and reports the refusal.
enum SelectionToolbarKeystrokes {
    static let copyKey = CGKeyCode(kVK_ANSI_C)
    static let cutKey = CGKeyCode(kVK_ANSI_X)
    static let selectAllKey = CGKeyCode(kVK_ANSI_A)
    static let pasteKey = CGKeyCode(kVK_ANSI_V)
    static let returnKey = CGKeyCode(kVK_Return)

    /// A Command key stroke of one key, released after `duration`. The spoon
    /// used 0.02 for a copy and 0.04 for a select-all, which is the difference
    /// between a field registering the chord and not.
    @discardableResult
    static func command(_ key: CGKeyCode, duration: TimeInterval = 0.02) -> Bool {
        post(key, flags: .maskCommand, duration: duration)
    }

    /// A key stroke with no modifiers, for the Return that sends a prompt the
    /// page has just been given.
    @discardableResult
    static func plain(_ key: CGKeyCode, duration: TimeInterval = 0.02) -> Bool {
        post(key, flags: [], duration: duration)
    }

    @discardableResult
    private static func post(_ key: CGKeyCode, flags: CGEventFlags, duration: TimeInterval) -> Bool {
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false) else { return false }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, duration)) {
            up.post(tap: .cghidEventTap)
        }
        return true
    }

    /// True when the synthetic copy can reach anything: Accessibility is what
    /// lets a tap be posted at all, and secure input swallows the stroke.
    static func canPost() -> Bool {
        AXIsProcessTrusted() && !IsSecureEventInputEnabled()
    }
}

/// The text the user selected, found the way the spoon found it: put Cmd+C to
/// the app that owns the selection, read what it copied, and put the user's
/// clipboard back.
///
/// Three things are protected at once here, and the timings are what makes
/// that possible. The app publishes a copy asynchronously, so one read of the
/// pasteboard is a race: the reads are spaced and bounded, and a pasteboard
/// that never changed is reported as no selection, never as the stale text
/// that is sitting there. The user's own clipboard is snapshotted with all of
/// its flavours, and restored only while the pasteboard still holds this
/// capture's result, so a copy the user made in the meantime is never
/// overwritten. And the app's own clipboard history is told to skip the
/// synthetic copy and the restore, through the same suppression the rest of
/// the app uses, so a private clipboard never fills with text the user never
/// copied.
///
/// When the synthetic copy yields nothing, the Accessibility reader is asked
/// of the app that owns the selection. Both routes can come back empty, and
/// they do: this reports that honestly, and no action runs on invented text.
final class SelectionToolbarCapture {
    enum Route: Equatable {
        /// The app answered a synthetic Cmd+C.
        case copy
        /// Accessibility said what is selected.
        case accessibility
    }

    enum Reason: Equatable {
        case busy
        case noKeystroke
        case noChange
        case notText
        case noSelection
        /// The app marked what it copied as a secret. Its text is not this
        /// feature's to read, send anywhere, or show.
        case concealed
        case cancelled
    }

    struct Result: Equatable {
        let text: String
        let route: Route
        /// False when the user's clipboard was left holding the capture,
        /// because its flavours could not be snapshotted whole and a partial
        /// restore would destroy them.
        let restored: Bool
    }

    private(set) var isRunning = false
    private var generation = 0
    private var work: [DispatchWorkItem] = []
    /// When the capture in flight started, in system uptime. A capture whose
    /// steps are all scheduled has no thread to watch it: if its answer never
    /// arrives, its lock would refuse every later button as busy for the rest
    /// of the session, which is what turns one lost answer into a toolbar that
    /// does nothing. Past the watchdog the lock is stale and a new capture
    /// takes it over.
    private var startedAt: TimeInterval = 0
    /// True for a capture whose caller keeps the copy on the pasteboard, which
    /// is the Copy button: the user asked for that text to be copied.
    private var keepsPasteboard = false

    typealias TextHandler = (Result) -> Void
    typealias FailHandler = (Reason) -> Void
    private var onText: TextHandler?
    private var onFail: FailHandler?

    /// Runs one capture. `originPID` is the app that owned the selection when
    /// the drag ended; the fallback reader is asked of that app, not of
    /// whatever is in front later. `keepsPasteboard` marks the Copy button.
    func run(originPID: pid_t, keepsPasteboard: Bool,
             onText: @escaping TextHandler, onFail: @escaping FailHandler) {
        if isRunning, ProcessInfo.processInfo.systemUptime - startedAt < SelectionToolbarSupport.captureWatchdog {
            onFail(.busy)
            return
        }
        if isRunning { cancel() }
        cancel()
        isRunning = true
        startedAt = ProcessInfo.processInfo.systemUptime
        self.originPID = originPID
        self.keepsPasteboard = keepsPasteboard
        self.onText = onText
        self.onFail = onFail
        generation &+= 1
        let started = generation
        armWatchdog(started)

        guard SelectionToolbarKeystrokes.canPost() else {
            finishFailure(.noKeystroke)
            return
        }

        // Hand the keyboard back before the stroke is asked for. The bar is a
        // non-activating panel, so pressing one of its buttons never activates
        // this app and the app that owns the selection usually stays in front;
        // when this app is the frontmost one, the stroke would otherwise be
        // answered by this app's own window, which has nothing to copy, and the
        // capture would report a selection that is really the user's.
        handFocusBack(originPID, started: started) { [weak self] in
            guard let self, self.generation == started, self.isRunning else { return }
            self.readPasteboard(started: started)
        }
    }

    /// The snapshot of the user's clipboard, then the stroke, then the reads.
    private func readPasteboard(started: Int) {
        // Snapshot first, on the shared pasteboard lane: promised data can
        // block a read, and every read in the app shares that lane so two
        // features never take turns on the same pasteboard.
        GeneralPasteboardAccess.shared.async { () -> (snapshot: [NSPasteboardItem]?, count: Int) in
            let pasteboard = NSPasteboard.general
            return (Self.snapshot(of: pasteboard), pasteboard.changeCount)
        } then: { [weak self] snapshot, originalCount in
            guard let self, self.generation == started, self.isRunning else { return }
            // The pill is already ordered out by the caller, so the stroke
            // cannot land in this app's own window.
            schedule(0.05, started) {
                guard SelectionToolbarKeystrokes.command(SelectionToolbarKeystrokes.copyKey) else {
                    self.finishFailure(.noKeystroke)
                    return
                }
                // History must skip what the target app is about to copy.
                self.armSuppression(through: originalCount)
                self.read(attempt: 1, started: started, snapshot: snapshot, originalCount: originalCount)
            }
        }
    }

    /// Gives the keyboard to the app that owns the selection, and gives it the
    /// settle the cut action uses for the same reason. Only needed when this
    /// app is the one standing in front: otherwise the owner is already in
    /// front and the stroke has nowhere else to go.
    private func handFocusBack(_ pid: pid_t, started: Int, then: @escaping () -> Void) {
        let own = ProcessInfo.processInfo.processIdentifier
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        guard pid > 0, pid != own, front == own,
              let app = NSRunningApplication(processIdentifier: pid) else {
            then()
            return
        }
        app.activate(options: [])
        schedule(SelectionToolbarSupport.captureKeystrokeDelay, started, then)
    }

    /// Ends a capture that outlived its own steps.
    private func armWatchdog(_ started: Int) {
        schedule(SelectionToolbarSupport.captureWatchdog, started) { [weak self] in
            guard let self, self.isRunning, self.generation == started else { return }
            self.finishFailure(.cancelled)
        }
    }

    /// Ends a capture: its pending reads are cancelled and their answers
    /// dropped. Called when the feature is switched off, the panel closes, or
    /// a session is superseded.
    func cancel() {
        generation &+= 1
        for item in work { item.cancel() }
        work.removeAll()
    }

    /// Ends the capture and releases its callbacks.
    func stop() {
        cancel()
        onText = nil
        onFail = nil
        isRunning = false
        startedAt = 0
        keepsPasteboard = false
    }

    // MARK: - Reading the copy

    private func read(attempt: Int, started: Int, snapshot: [NSPasteboardItem]?, originalCount: Int) {
        let delay = attempt == 1
            ? SelectionToolbarSupport.captureFirstReadDelay
            : SelectionToolbarSupport.captureRetryDelay
        schedule(delay, started) { [weak self] in
            guard let self, self.generation == started else { return }
            GeneralPasteboardAccess.shared.async { () -> (count: Int, text: String, nonTextOnly: Bool, concealed: Bool) in
                let pasteboard = NSPasteboard.general
                return (pasteboard.changeCount,
                        pasteboard.string(forType: .string) ?? "",
                        Self.hasOnlyNonTextPayload(pasteboard),
                        ClipboardHistorySensitiveText.isConcealed(pasteboard.types?.map { $0.rawValue } ?? []))
            } then: { [weak self] count, text, nonTextOnly, concealed in
                guard let self, self.generation == started, self.isRunning else { return }
                if count != originalCount {
                    // The copy is real. A capture that hands the text to the
                    // user, the Copy button, is a copy the user asked for, and
                    // history may record it. Every other capture is this
                    // feature's own round trip through the pasteboard, and
                    // history must skip it, and the restore write that follows.
                    if !self.keepsPasteboard { self.armSuppression(through: count) }
                    if concealed {
                        // A password manager, a token field: the app said the
                        // content is a secret. Restore, report, and keep it.
                        self.restore(snapshot: snapshot, ownedBy: count) { self.finishFailure(.concealed) }
                        return
                    }
                    let clean = SelectionToolbarSupport.sanitizedSelectedText(text)
                    if nonTextOnly || !SelectionToolbarSupport.isPlainTextCapture(clean) {
                        // Something was copied, and it is not text: a file, a
                        // tile, an image. Restore, and report no selection.
                        self.restore(snapshot: snapshot, ownedBy: count) { self.finishFailure(.notText) }
                        return
                    }
                    if clean.isEmpty {
                        self.restore(snapshot: snapshot, ownedBy: count) { self.finishFailure(.noSelection) }
                        return
                    }
                    if SelectionToolbarSupport.textTooLong(clean) {
                        self.restore(snapshot: snapshot, ownedBy: count) { self.finishFailure(.notText) }
                        return
                    }
                    if self.keepsPasteboard {
                        // The Copy button asked for exactly this: leave it.
                        self.finishText(clean, route: .copy, restored: false)
                    } else {
                        self.restore(snapshot: snapshot, ownedBy: count) {
                            self.finishText(clean, route: .copy, restored: snapshot != nil)
                        }
                    }
                    return
                }
                if attempt < SelectionToolbarSupport.captureMaxAttempts {
                    self.read(attempt: attempt + 1, started: started, snapshot: snapshot, originalCount: originalCount)
                    return
                }
                // No app answered the copy. Ask Accessibility the same question
                // of the app that owns the selection, off the main thread: it
                // carries its own bounded timeouts.
                self.readAccessibility(originPID: self.originPID, started: started)
            }
        }
    }

    /// The app the drag ended in, kept for the fallback read.
    private var originPID: pid_t = 0

    private func readAccessibility(originPID: pid_t, started: Int) {
        guard originPID > 0, originPID != ProcessInfo.processInfo.processIdentifier else {
            finishFailure(.noSelection)
            return
        }
        schedule(0.02, started) {
            DispatchQueue.global(qos: .userInitiated).async {
                let read = SelectedTextReader.read(processID: originPID)
                let clean = SelectionToolbarSupport.sanitizedSelectedText(read?.text ?? "")
                DispatchQueue.main.async {
                    guard self.generation == started, self.isRunning else { return }
                    if clean.isEmpty || SelectionToolbarSupport.textTooLong(clean) {
                        self.finishFailure(.noSelection)
                    } else {
                        self.finishText(clean, route: .accessibility, restored: true)
                    }
                }
            }
        }
    }

    // MARK: - Pasteboard work

    /// Pushes the clipboard history's own marker past `count`, so the entries
    /// this feature writes are never recorded as user copies.
    private func armSuppression(through count: Int) {
        ClipboardHistoryService.shared.ignoreNextChange(upTo: count)
    }

    /// Puts the user's clipboard back, and only while the pasteboard still
    /// holds this capture's result. A later owner is never overwritten.
    private func restore(snapshot: [NSPasteboardItem]?, ownedBy count: Int, then finish: @escaping () -> Void) {
        guard let snapshot, !snapshot.isEmpty else {
            finish()
            return
        }
        GeneralPasteboardAccess.shared.async { () -> (written: Bool, count: Int)? in
            let pasteboard = NSPasteboard.general
            guard pasteboard.changeCount == count else { return nil }
            pasteboard.clearContents()
            let written = pasteboard.writeObjects(snapshot)
            return (written, pasteboard.changeCount)
        } then: { [weak self] result in
            if let result, result.written {
                self?.armSuppression(through: result.count)
            }
            finish()
        }
    }

    /// A copy of every flavour of every item, or nil when one of them cannot
    /// be copied: a partial snapshot would mean a restore that deletes data.
    private static func snapshot(of pasteboard: NSPasteboard) -> [NSPasteboardItem]? {
        guard let items = pasteboard.pasteboardItems else {
            return pasteboard.types?.isEmpty == false ? nil : []
        }
        var snapshot: [NSPasteboardItem] = []
        for item in items {
            let copy = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type) else { return nil }
                copy.setData(data, forType: type)
            }
            snapshot.append(copy)
        }
        return snapshot
    }

    /// True when the pasteboard carries a payload this feature has no business
    /// with: an image, a file list, a URL, a bookmark.
    private static func hasOnlyNonTextPayload(_ pasteboard: NSPasteboard) -> Bool {
        guard let types = pasteboard.types, !types.isEmpty else { return false }
        let text: [NSPasteboard.PasteboardType] = [
            .string,
            NSPasteboard.PasteboardType("public.html"),
            NSPasteboard.PasteboardType("public.rtf"),
            NSPasteboard.PasteboardType("public.rtfd"),
            NSPasteboard.PasteboardType("public.xml"),
            NSPasteboard.PasteboardType("public.utf16-external-plain-text"),
        ]
        if types.contains(where: { text.contains($0) }) { return false }
        return true
    }

    // MARK: - Scheduling and completion

    private func schedule(_ delay: TimeInterval, _ started: Int, _ action: @escaping () -> Void) {
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.generation == started else { return }
            action()
        }
        work.append(item)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func finishText(_ text: String, route: Route, restored: Bool) {
        cancel()
        isRunning = false
        let completion = onText
        onText = nil
        onFail = nil
        completion?(Result(text: text, route: route, restored: restored))
    }

    private func finishFailure(_ reason: Reason) {
        cancel()
        isRunning = false
        let failure = onFail
        onFail = nil
        onText = nil
        failure?(reason)
    }
}
