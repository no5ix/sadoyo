// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation
import UniformTypeIdentifiers

/// Watches the general pasteboard and turns a change into a stored entry.
///
/// The pasteboard is polled, and capture is never switched off. The spoon
/// stopped its watcher around every write of its own, and a copy the user made
/// inside that window was lost for good, which is the one clipboard bug a
/// history feature must not have. Instead the poll records the `changeCount`
/// this app wrote and ignores exactly that mutation, so the user's next copy is
/// always seen.
///
/// Every pasteboard read goes through the app's single serial lane: AppKit
/// keeps a mutable type cache on the shared pasteboard, and a read has no time
/// limit because a source app can promise content and render it on demand.
final class XClipboardCapture {
    /// A source app that stops answering must delay capture, never freeze it.
    private static let pasteboardTimeout: TimeInterval = 1.5

    private var timer: Timer?
    /// One read at a time. A lane that has a wedged provider behind it must not
    /// collect a queue of polls, one per tick, for the whole session.
    private var readInFlight = false
    private var lastChangeCount: Int?
    /// The change count of the last write this app made, and its text. Our own
    /// mutation is skipped by count; the text is what the dedupe rule must see,
    /// so a card the panel just copied does not arrive as a second card.
    private var ownWriteChangeCount: Int?
    private var ownWriteText: String?
    private var needsBaseline = true
    /// The newest entries, newest first, bounded: the RAM cache is the newest
    /// combined 32, not the archive.
    private(set) var cache: [XClipboardRecord] = []

    /// Hands the stored record to the service, on the main thread.
    var onCapture: ((XClipboardRecord) -> Void)?

    var isRunning: Bool { timer != nil }

    var newestText: String? { cache.first(where: \.isText)?.text }

    /// A pasteboard read that may answer after capture has been stopped, so the
    /// payload travels as a value and the store keeps its own image bytes.
    private struct Capture {
        let changeCount: Int
        let payload: Payload?

        enum Payload {
            case text(String)
            case image(Data)
        }
    }

    func start(store: XClipboardStore) {
        guard timer == nil else { return }
        needsBaseline = true
        lastChangeCount = nil
        ownWriteChangeCount = nil
        ownWriteText = nil
        let timer = Timer(timeInterval: XClipboardSupport.pollInterval, repeats: true) { [weak self] _ in
            self?.poll(store: store)
        }
        // `.common`, so a copy made while the panel is tracking a scroll is
        // still captured. The default mode stops the timer for the duration of
        // every drag and menu.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        poll(store: store)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        readInFlight = false
        needsBaseline = true
        lastChangeCount = nil
        ownWriteChangeCount = nil
        ownWriteText = nil
        // Copied text does not sit in the process after the feature is off.
        cache.removeAll()
    }

    /// Called with the change count a write of ours produced, so the next poll
    /// ignores its own mutation and nothing else.
    func noteOwnWrite(changeCount: Int, text: String? = nil) {
        lastChangeCount = max(lastChangeCount ?? changeCount, changeCount)
        ownWriteChangeCount = changeCount
        ownWriteText = text
    }

    // MARK: - Polling

    private func poll(store: XClipboardStore) {
        guard timer != nil, !readInFlight else { return }
        readInFlight = true
        let since = lastChangeCount
        let baseline = needsBaseline
        GeneralPasteboardAccess.shared.async(timeout: Self.pasteboardTimeout, {
            (isExpired: () -> Bool) -> Capture? in
            let pasteboard = NSPasteboard.general
            let changeCount = pasteboard.changeCount
            guard !isExpired() else { return nil }
            guard baseline || changeCount != since else {
                return Capture(changeCount: changeCount, payload: nil)
            }
            return Capture(changeCount: changeCount, payload: Self.readPayload(pasteboard))
        }, then: { [weak self] result in
            guard let self, let result else {
                // The deadline passed: nothing was consumed, and the next tick
                // asks again.
                return
            }
            guard self.timer != nil else { return }
            if baseline {
                self.lastChangeCount = result.changeCount
                self.needsBaseline = false
                return
            }
            guard result.changeCount != (self.lastChangeCount ?? -1) else { return }
            self.lastChangeCount = result.changeCount
            // Our own write, and only that one: the count is a fingerprint of
            // the mutation, so a real copy that lands after it is captured.
            if let own = self.ownWriteChangeCount, result.changeCount <= own {
                self.ownWriteChangeCount = nil
                return
            }
            guard let payload = result.payload else { return }
            switch payload {
            case .text(let text):
                self.captureText(text, store: store)
            case .image(let data):
                self.captureImage(data, store: store)
            }
        }, didFinish: { [weak self] _ in
            self?.readInFlight = false
        })
    }

    // MARK: - Capturing

    private func captureText(_ text: String, store: XClipboardStore) {
        // Byte for byte, with no trim and no length cap: a copied indent, a
        // fixed-width table and a source file all have to come back exactly as
        // they went in, and a capped entry pastes a truncated document.
        // A copy of what the panel itself just put on the pasteboard is the same
        // newest text, so the dedupe rule below is what keeps it to one card.
        guard XClipboardSupport.shouldCaptureText(text, newestText: newestText ?? ownWriteText) else {
            return
        }
        let record = XClipboardRecord(kind: .text, timestamp: Date(), text: text)
        store.append(record, imageData: nil) { [weak self] stored in
            guard let stored, let self else { return }
            self.insert(stored)
            self.onCapture?(stored)
        }
    }

    private func captureImage(_ data: Data, store: XClipboardStore) {
        let record = XClipboardRecord(kind: .image, timestamp: Date())
        // The bytes are handed straight to the store: decoding, thumbnailing
        // and writing are the store queue's work, never the main thread's.
        store.append(record, imageData: data) { [weak self] stored in
            guard let stored, let self else { return }
            self.insert(stored)
            self.onCapture?(stored)
        }
    }

    private func insert(_ record: XClipboardRecord) {
        cache.removeAll { $0.id == record.id }
        cache.insert(record, at: 0)
        cache = Array(XClipboardSupport.page(cache, offset: 0, count: XClipboardSupport.cacheCount))
    }

    // MARK: - Reading the pasteboard (lane)

    /// Text and image only. A pasteboard that offers a file URL, RTF, HTML or a
    /// color yields nothing: a stored file reference pastes a path the user
    /// never copied, and the archive has no use for the rest.
    private static func readPayload(_ pasteboard: NSPasteboard) -> Capture.Payload? {
        let types = pasteboard.types ?? []
        let text = pasteboard.string(forType: .string)
        let image = readImageData(pasteboard, types: types)
        if let text, XClipboardSupport.isImagePayload(text) {
            // Some apps ship a picture as base64 text. Recorded as text it
            // pastes a wall of base64 into the user's document, so it is an
            // image when the bytes are there, and nothing when they are not.
            return image.map { .image($0) }
        }
        if carriesFileURL(pasteboard, text: text) { return nil }
        if let text { return .text(text) }
        if let image { return .image(image) }
        return nil
    }

    private static func readImageData(_ pasteboard: NSPasteboard,
                                      types: [NSPasteboard.PasteboardType]) -> Data? {
        for type in types where isImageType(type) {
            if let data = pasteboard.data(forType: type), !data.isEmpty { return data }
        }
        return nil
    }

    private static func isImageType(_ type: NSPasteboard.PasteboardType) -> Bool {
        if type == .tiff || type == .png { return true }
        return UTType(type.rawValue)?.conforms(to: .image) == true
    }

    /// A file copy advertises its own path as text. Storing that turns a folder
    /// copy into a text card, and pasting it later writes a path into a
    /// document. The file itself is not a type this feature stores.
    private static func carriesFileURL(_ pasteboard: NSPasteboard, text: String?) -> Bool {
        guard let text, let data = pasteboard.data(forType: .fileURL) else { return false }
        let declared = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: CharacterSet(charactersIn: "\0"))
        guard let declared else { return text.hasPrefix("file://") }
        return text == declared || text.hasPrefix("file://")
    }
}
