// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import Combine
import Foundation
import os.log

/// The X clipboard history: a global hotkey, a week of day-partitioned copies,
/// and a panel to pick one and paste it into the application that had focus.
///
/// A port of a Hammerspoon spoon, with three of the spoon's behaviours
/// deliberately not copied:
///
/// 1. The spoon stopped watching the pasteboard around its own writes, so a copy
///    the user made inside that window was gone. This capture polls and
///    fingerprints the `changeCount` this app wrote, and never stops.
/// 2. The spoon wrote "the newest entry" back to the pasteboard after a paste.
///    That is not the value that was there, so an unrelated piece of the user's
///    text replaced what they had copied. Nothing is written back here.
/// 3. The spoon's sequential paste could not be stopped. A queue kept typing into
///    whatever window took focus, and the only way out was to quit. Every chain
///    here is cancellable from the panel, from Escape, and from `suspend`.
///
/// It keeps its own store and its own panel, and touches none of the app's
/// existing clipboard history: the two have different retention, different
/// privacy rules, and no reason to share a file.
final class XClipboardService: ObservableObject {
    static let shared = XClipboardService()

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "vorssaint",
                                   category: "x-clipboard")
    private static let pasteboardTimeout: TimeInterval = 1.5
    /// A refusal is reported, then allowed to be reported again: a second press
    /// of the shortcut in the same state says so once more, two seconds later.
    private static let noticeRepeat: TimeInterval = 2

    @Published private(set) var isRunning = false
    /// How many entries the RAM cache holds: the newest combined 32, bounded.
    @Published private(set) var cachedCount = 0
    /// How many the store holds on disk.
    @Published private(set) var storedCount = 0
    @Published private(set) var shortcutRegistrationFailed = false
    /// False when the store was refused, which is what the Settings page shows
    /// in place of a count.
    @Published private(set) var isStoreAvailable = true

    private let hotkey = QuickToolHotkey(id: XClipboardSupport.hotkeyID)
    private let store = XClipboardStore()
    private let capture = XClipboardCapture()
    private let chain = XClipboardPasteChain()
    private let panel = XClipboardPanelController()
    /// The catalog's answer for this Mac, supplied by the parent: this file has
    /// no say over which features exist.
    var availabilityProvider: () -> Bool = { true }
    /// Once per launch: a shortcut mashed without Accessibility nags once, not on
    /// every press.
    private var promptedForAccessibility = false
    private var lastNoticedBlocker: XClipboardPasteBlocker?

    private init() {
        capture.onCapture = { [weak self] record in
            guard let self else { return }
            self.cachedCount = self.capture.cache.count
            Self.log.log(level: .info,
                         "captured \((record.kind == .text ? "text" : "image"), privacy: .public) entry")
        }
        chain.onWrite = { [weak self] changeCount, text in
            // Our own mutation, fingerprinted by its change count. Capture keeps
            // polling, so the user's next copy is seen.
            self?.capture.noteOwnWrite(changeCount: changeCount, text: text)
        }
        chain.onBlocker = { [weak self] blocker in
            self?.report(blocker)
        }
        chain.onFinished = { [weak self] in
            guard let self else { return }
            self.cachedCount = self.capture.cache.count
            self.refreshStoredCount()
        }
        panel.onDismiss = { [weak self] in
            // The panel is the only place a running queue can be seen, so a
            // dismissal is the moment to stop one the user can no longer watch.
            self?.chain.cancel()
            self?.store.endSession()
        }
        hotkey.onPress = { [weak self] in self?.openFromHotkey() }
    }

    // MARK: - Lifecycle

    func syncWithPreferences() {
        let defaults = UserDefaults.standard
        let enabled = XClipboardSupport.shouldRun(
            isAvailable: availabilityProvider(),
            enabled: defaults.bool(forKey: DefaultsKey.xClipboardEnabled),
            sessionActive: SessionActivity.shared.isActive)
        isStoreAvailable = store.rootURL != nil

        if enabled {
            store.beginSession(retentionDays: retentionDays)
            capture.start(store: store)
            refreshStoredCount()
        } else {
            chain.cancel()
            panel.teardown()
            capture.stop()
            store.stop()
            cachedCount = 0
            storedCount = 0
        }
        isRunning = enabled
        shortcutRegistrationFailed = !hotkey.sync(enabled: enabled,
                                                 shortcut: openShortcut,
                                                 storageKey: DefaultsKey.xClipboardOpenShortcut)
    }

    /// Force-stops everything, whatever the preferences say: the hotkey, the
    /// poll, the panel, any paste in flight, and the caches.
    func suspend() {
        chain.cancel()
        panel.teardown()
        capture.stop()
        hotkey.unregister()
        store.stop()
        isRunning = false
        cachedCount = 0
        storedCount = 0
    }

    var retentionDays: Int {
        XClipboardSupport.clampedRetentionDays(
            UserDefaults.standard.integer(forKey: DefaultsKey.xClipboardRetentionDays))
    }

    var openShortcut: GlobalShortcut {
        GlobalShortcut.saved(for: DefaultsKey.xClipboardOpenShortcut,
                             fallback: XClipboardSupport.defaultOpenShortcut)
    }

    /// Clear All from the Settings page. The same store call the panel header
    /// makes, with a banner for the result because the page is a different window
    /// from the one the work happened in.
    func clearStoredHistory() {
        store.clearAll { [weak self] ok in
            guard let self else { return }
            self.panel.clearSelection()
            self.panel.reload()
            self.refreshStoredCount()
            Notifier.post(title: self.text.title,
                          body: ok ? self.text.clearedNotice : self.text.storeNotice)
        }
    }

    /// The hotkey. A running paste queue is stopped by the same press that would
    /// open the panel: the spoon had no cancel, and this is the control a user
    /// has once the queue has run on to a window they did not mean.
    private func openFromHotkey() {
        if chain.isBusy {
            chain.cancel()
            return
        }
        let strings = text
        guard isRunning, isStoreAvailable else {
            // Say why the panel did not come, rather than leaving the chord
            // silent: a hotkey that does nothing reads as a broken app.
            Notifier.post(title: strings.title,
                          body: isStoreAvailable ? strings.offFooter : strings.storageFooter)
            return
        }
        panel.show(actions: self, strings: strings)
    }

    private var text: XClipboardStrings { FeatureStrings.xClipboard(L10n.shared.language) }

    private func refreshStoredCount() {
        store.records { [weak self] records in
            self?.storedCount = records.count
        }
    }

    /// One report per reason: on the panel that asked for it, and in a banner once
    /// the panel is gone. A paste that cannot happen has to say so.
    private func report(_ blocker: XClipboardPasteBlocker) {
        let strings = text
        let body: String
        switch blocker {
        case .accessibility:
            body = strings.permissionFooter
            if !promptedForAccessibility {
                promptedForAccessibility = true
                Permissions.shared.requestAccessibility()
            }
        case .secureInput:
            body = strings.secureInputNotice
        case .unavailable:
            body = strings.pasteBlockedNotice
        case .payload:
            body = strings.storeNotice
        }
        guard lastNoticedBlocker != blocker else { return }
        lastNoticedBlocker = blocker
        if panel.isShowing {
            panel.showNotice(body)
        } else {
            Notifier.post(title: strings.title, body: body)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.noticeRepeat) { [weak self] in
            self?.lastNoticedBlocker = nil
        }
    }

    /// The payload of one card, ready for the pasteboard, or nil when it is gone:
    /// an image whose file retention deleted, or a text record with no text.
    ///
    /// With `paths`, the payload is the *text* the card stands for: a text card
    /// keeps its own text, and an image card becomes the path of the file the
    /// store holds, so a terminal or an editor receives a location it can open.
    /// The picture is never decoded for that.
    private func pasteItem(_ record: XClipboardRecord,
                           paths: Bool = false,
                           completion: @escaping (XClipboardPasteItem?) -> Void) {
        if paths {
            store.imagePath(record) { path in
                if record.isImage {
                    completion(path.map { .text($0) })
                } else {
                    completion(record.text.map { .text($0) })
                }
            }
            return
        }
        if record.isText {
            completion(record.text.map { .text($0) })
            return
        }
        store.readImageData(record) { data in
            guard let data else {
                completion(nil)
                return
            }
            // PNG is what the store keeps. The TIFF is for the targets that read
            // only the older flavor, and its absence is not a reason to refuse
            // the paste.
            completion(.image(png: data, tiff: Self.tiffCopy(png: data)))
        }
    }

    /// PNG to TIFF, on the main thread: the conversion is AppKit work, and the
    /// chain is kept to bytes so its lane stays free of drawing.
    private static func tiffCopy(png: Data) -> Data? {
        guard let rep = NSBitmapImageRep(data: png) else { return nil }
        return rep.representation(using: .tiff, properties: [:])
    }

    /// Puts one entry on the pasteboard without pasting, and hands capture the
    /// fingerprint of that write.
    private func writeOnly(_ item: XClipboardPasteItem, completion: @escaping (Bool) -> Void) {
        let writtenText = item.text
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
                    succeeded = pasteboard.setData(png, forType: .png)
                    if succeeded, let tiff, !isExpired() {
                        _ = pasteboard.setData(tiff, forType: .tiff)
                    }
                }
            }
            return (succeeded, pasteboard.changeCount)
        }, then: { [weak self] result in
            guard let self else {
                completion(false)
                return
            }
            if let result {
                self.capture.noteOwnWrite(changeCount: result.1, text: writtenText)
            }
            completion(result?.0 == true)
        })
    }
}

// MARK: - Panel actions

extension XClipboardService: XClipboardPanelActions {
    func xClipboardLoad(offset: Int, count: Int, filter: XClipboardFilter, query: String,
                        completion: @escaping ([XClipboardRecord], Int) -> Void) {
        store.load(offset: offset, count: count, filter: filter, query: query, completion: completion)
    }

    func xClipboardThumbnail(_ record: XClipboardRecord, completion: @escaping (NSImage?) -> Void) {
        store.loadThumbnailImage(record, completion: completion)
    }

    func xClipboardPreviewText(_ record: XClipboardRecord, completion: @escaping (String?) -> Void) {
        guard record.isText, let recordText = record.text else {
            completion(nil)
            return
        }
        completion(XClipboardSupport.previewText(recordText))
    }

    /// Copies one card and leaves the panel open, so a card can be copied and the
    /// list kept. The write is fingerprinted, so it does not arrive as a new card.
    func xClipboardCopy(_ record: XClipboardRecord) {
        pasteItem(record) { [weak self] item in
            guard let self else { return }
            guard let item else {
                self.report(.payload)
                return
            }
            self.writeOnly(item) { [weak self] ok in
                guard let self else { return }
                self.panel.showNotice(ok ? self.text.copiedNotice : self.text.storeNotice)
            }
        }
    }

    func xClipboardPaste(_ record: XClipboardRecord) {
        pasteItem(record) { [weak self] item in
            guard let self else { return }
            guard let item else {
                self.report(.payload)
                return
            }
            _ = self.chain.run(items: [item],
                               destination: self.panel.pasteTarget,
                               hidePanel: { [weak self] in self?.panel.hideForPaste() })
        }
    }

    /// A list of cards, pasted as one chain: the range the user asked for, the
    /// selection, the selection in the order it was clicked, and either of those
    /// as file paths.
    ///
    /// `order` is the caller's, because only the panel knows what the list it is
    /// holding means; the chain types exactly what it is given. Every payload is
    /// resolved before the chain starts: a card whose image file is gone stops
    /// the queue with a reason, rather than pasting half the selection and
    /// carrying on.
    func xClipboardPasteList(_ records: [XClipboardRecord],
                             order: XClipboardPasteOrder,
                             paths: Bool) {
        guard !records.isEmpty else {
            report(.unavailable)
            return
        }
        let items = XClipboardSupport.orderedForPaste(records, order: order)
        resolve(items, paths: paths) { [weak self] resolved in
            guard let self else { return }
            let ready = resolved.compactMap { $0 }
            guard ready.count == items.count else {
                self.report(.payload)
                return
            }
            _ = self.chain.run(items: ready,
                               destination: self.panel.pasteTarget,
                               hidePanel: { [weak self] in self?.panel.hideForPaste() })
        }
    }

    /// The path of an image card's file, put on the pasteboard without pasting,
    /// and fingerprinted so it does not arrive back as a new card.
    func xClipboardCopyPath(_ record: XClipboardRecord) {
        store.imagePath(record) { [weak self] path in
            guard let self else { return }
            guard let path else {
                self.panel.showNotice(self.text.noImagePathNotice)
                return
            }
            self.writeOnly(.text(path)) { [weak self] ok in
                guard let self else { return }
                self.panel.showNotice(ok ? self.text.copiedNotice : self.text.storeNotice)
            }
        }
    }

    /// The path of an image card's file, pasted into the app that had focus
    /// before the panel opened.
    func xClipboardPastePath(_ record: XClipboardRecord) {
        store.imagePath(record) { [weak self] path in
            guard let self else { return }
            guard let path else {
                self.panel.showNotice(self.text.noImagePathNotice)
                return
            }
            _ = self.chain.run(items: [.text(path)],
                               destination: self.panel.pasteTarget,
                               hidePanel: { [weak self] in self?.panel.hideForPaste() })
        }
    }

    private func resolve(_ records: [XClipboardRecord],
                         paths: Bool = false,
                         completion: @escaping ([XClipboardPasteItem?]) -> Void) {
        var resolved = [XClipboardPasteItem?](repeating: nil, count: records.count)
        var remaining = records.count
        for (index, record) in records.enumerated() {
            pasteItem(record, paths: paths) { item in
                resolved[index] = item
                remaining -= 1
                if remaining == 0 { completion(resolved) }
            }
        }
    }

    func xClipboardSetPinned(_ record: XClipboardRecord, pinned: Bool) {
        store.setPinned(id: record.id, pinned: pinned) { [weak self] ok in
            guard let self else { return }
            if !ok { self.panel.showNotice(self.text.storeNotice) }
            self.refreshStoredCount()
            self.panel.reload()
        }
    }

    /// Send a pin to the head of the pinned list, or take it off the head. The
    /// store keeps the marker on the pin alone, and the reload shows the new
    /// order: a promotion moves a card, it does not copy one.
    func xClipboardSetTop(_ record: XClipboardRecord, top: Bool) {
        store.setTopMarked(id: record.id, top: top) { [weak self] ok in
            guard let self else { return }
            if !ok { self.panel.showNotice(self.text.storeNotice) }
            self.panel.reload()
        }
    }

    func xClipboardDelete(_ records: [XClipboardRecord]) {
        store.remove(ids: Set(records.map(\.id))) { [weak self] ok in
            guard let self else { return }
            if !ok { self.panel.showNotice(self.text.storeNotice) }
            self.refreshStoredCount()
            self.panel.reload()
        }
    }

    /// Clear All. The Settings page asks twice before it does this; from the panel
    /// header it clears the list the user is looking at.
    func xClipboardClearAll() {
        store.clearAll { [weak self] ok in
            guard let self else { return }
            self.panel.clearSelection()
            self.panel.showNotice(ok ? self.text.clearedNotice : self.text.storeNotice)
            self.refreshStoredCount()
            self.panel.reload()
        }
    }
}
