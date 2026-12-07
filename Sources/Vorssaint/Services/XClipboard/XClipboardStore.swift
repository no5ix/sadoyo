// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers
import os.log

/// The X clipboard history's own store: one JSON index per day, PNG originals,
/// 112 px JPEG thumbnails, and a pinned collection.
///
/// It is deliberately not the app's existing clipboard history. That store is a
/// bounded in-app list with its own privacy rules; this feature is a
/// day-partitioned archive, and folding one into the other would make a single
/// retention rule answer for two very different bodies of the user's text.
///
/// Every read and write runs on one serial queue. Encoding a day of long text,
/// decoding a screenshot and walking the folders are real work, and the panel
/// asks for a page on every keystroke: on the main thread that is a beachball
/// per character. Completions land on the main queue.
final class XClipboardStore {
    /// One day's index is kept so paging and filtering do not re-decode the same
    /// file per keystroke. Bounded to the newest keys.
    private static let dayCacheLimit = 8

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "vorssaint",
                                    category: "x-clipboard")

    private let queue = DispatchQueue(label: "com.sadoyo.x-clipboard.store", qos: .utility)
    private let calendar: Calendar
    private let now: () -> Date
    /// A container of its own, so a test can point the whole store at a
    /// temporary folder. Nil is the app's own Application Support container.
    private let containerOverride: URL?

    private var dayCache: [String: [XClipboardRecord]] = [:]
    private var pinnedCache: [XClipboardRecord]?
    private var cleanedDateKey: String?
    /// Set once a refused root has been logged, so a refused store says so once
    /// rather than re-walking the path on every operation.
    private var reportedRefusal = false

    init(container: URL? = nil,
         calendar: Calendar = .current,
         now: @escaping () -> Date = Date.init) {
        self.containerOverride = container
        self.calendar = calendar
        self.now = now
    }

    // MARK: - Root

    /// `<Application Support>/<bundle>/x-clipboard-history`, refused inside a
    /// checkout.
    ///
    /// The app's container is used rather than a folder named after the display
    /// name: `PrivateFileStore` creates it owner-only (0700, files 0600). Copied
    /// text is the most sensitive material this feature can hold, and a
    /// hand-built path outside the container inherits the process umask, which
    /// leaves it readable by every other account on the Mac.
    var rootURL: URL? {
        guard let container = containerOverride ?? PrivateFileStore.containerURL else { return nil }
        let root = XClipboardSupport.storeRoot(in: container)
        let allowed = XClipboardSupport.isStoreRootAllowed(root) { directory in
            FileManager.default.fileExists(atPath: directory.appendingPathComponent(".git").path)
        }
        guard allowed else {
            if !reportedRefusal {
                reportedRefusal = true
                Self.log.warning("store refused: \(root.path, privacy: .public) sits inside a Git checkout")
            }
            return nil
        }
        return root
    }

    /// Prunes expired days. Safe to call on every open: the scan runs at most
    /// once per day, because it is a walk of every day folder and its subtree.
    func beginSession(retentionDays: Int) {
        let today = XClipboardSupport.dateKey(for: now(), calendar: calendar)
        queue.async { [weak self] in
            guard let self, self.cleanedDateKey != today else { return }
            self.cleanedDateKey = today
            self.prune(retentionDays: retentionDays)
        }
    }

    /// Drops the caches. The panel is closed, and the next open reads afresh, so
    /// a whole afternoon of decoded day indexes is not held for a closed window.
    func endSession() {
        queue.async { [weak self] in
            self?.dayCache.removeAll()
            self?.pinnedCache = nil
        }
    }

    /// Drops the caches on a forced stop. The serial queue is a stored property,
    /// so nothing scheduled on it outlives the process.
    func stop() {
        endSession()
    }

    // MARK: - Reads

    /// One page of the list, newest first, plus how many records match the
    /// scope. The count is of what the store holds, and Load more adds another
    /// batch to the list.
    func load(offset: Int,
              count: Int,
              filter: XClipboardFilter,
              query: String,
              completion: @escaping ([XClipboardRecord], Int) -> Void) {
        queue.async { [weak self] in
            guard let self else {
                DispatchQueue.main.async { completion([], 0) }
                return
            }
            let matching = self.allRecords().filter {
                XClipboardSupport.matches($0, query: query, filter: filter, calendar: self.calendar)
            }
            // The scope decides the order, not just the members: the pinned
            // list puts a card promoted with `Top` at its head, and paging
            // that list has to walk the order the user is reading.
            let ordered = XClipboardSupport.orderedForScope(matching, filter: filter)
            let page = Array(XClipboardSupport.page(ordered, offset: offset, count: count))
            DispatchQueue.main.async { completion(page, matching.count) }
        }
    }

    /// Every record in the store, merged with the pins. For the Settings page's
    /// count, and to resolve a selected card that has scrolled out of the
    /// rendered page.
    func records(completion: @escaping ([XClipboardRecord]) -> Void) {
        queue.async { [weak self] in
            let all = self?.allRecords() ?? []
            DispatchQueue.main.async { completion(all) }
        }
    }

    func readImageData(_ record: XClipboardRecord, completion: @escaping (Data?) -> Void) {
        queue.async { [weak self] in
            let data = self?.readData(relative: record.imageFile)
            DispatchQueue.main.async { completion(data) }
        }
    }

    /// The absolute path of the PNG a card's image lives in, nil when the card
    /// is not an image, names no file, or the file is gone. Metadata only: a
    /// path is reported without ever decoding the picture, and a path is never
    /// offered for a file that cannot be read, because a terminal that receives
    /// one has to be able to open it.
    func imagePath(_ record: XClipboardRecord, completion: @escaping (String?) -> Void) {
        queue.async { [weak self] in
            let path: String? = self?.absoluteImagePath(record)
            DispatchQueue.main.async { completion(path) }
        }
    }

    /// Decodes off the main thread and hands back a usable image, nil on
    /// failure. A card that gets nil draws the placeholder; nothing is invented.
    func loadThumbnailImage(_ record: XClipboardRecord, completion: @escaping (NSImage?) -> Void) {
        queue.async { [weak self] in
            let image: NSImage?
            if let data = self?.readData(relative: record.thumbnailFile) {
                image = Self.decodeImage(data)
            } else {
                image = nil
            }
            DispatchQueue.main.async { completion(image) }
        }
    }

    // MARK: - Writes

    /// Stores a capture. An image's PNG and thumbnail are written first: the
    /// record only enters the index once its payload is on disk, so a card can
    /// never point at a file that is not there.
    ///
    /// The completion carries the record as stored, file paths included, or nil
    /// when nothing was written.
    func append(_ record: XClipboardRecord,
                imageData: Data?,
                completion: ((XClipboardRecord?) -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self, let root = self.rootURL else {
                DispatchQueue.main.async { completion?(nil) }
                return
            }
            let dateKey = XClipboardSupport.dateKey(for: record.timestamp, calendar: self.calendar)
            var stored = record
            if record.isImage {
                guard let raw = imageData, Self.isImageSizeAllowed(imageData: raw),
                      // The pasteboard usually hands over TIFF bytes. They are
                      // re-encoded to PNG before they are stored, so the file a
                      // record names is the format its name claims, and a card
                      // never grows a decode of the source flavor at paste time.
                      let png = Self.pngCopy(raw) else {
                    DispatchQueue.main.async { completion?(nil) }
                    return
                }
                let imageRelative = XClipboardSupport.relativeImagePath(dateKey: dateKey, id: record.id)
                guard Self.writeData(png, root: root, relative: imageRelative) else {
                    DispatchQueue.main.async { completion?(nil) }
                    return
                }
                stored.imageFile = imageRelative
                // A thumbnail is a convenience. Its failure leaves the card on
                // the placeholder with the original intact, so it is no reason
                // to lose the copy.
                let thumbnailRelative = XClipboardSupport.relativeThumbnailPath(dateKey: dateKey,
                                                                               id: record.id)
                if let thumbnail = Self.thumbnailJPEG(pngData: png),
                   Self.writeData(thumbnail, root: root, relative: thumbnailRelative) {
                    stored.thumbnailFile = thumbnailRelative
                }
            }
            var records = self.dayRecords(dateKey)
            records.append(stored)
            guard self.writeDayRecords(dateKey, records) else {
                // The payload is on disk and the index is not: take the files
                // back so a failed capture leaves no orphan.
                Self.removeFile(root: root, relative: stored.imageFile)
                Self.removeFile(root: root, relative: stored.thumbnailFile)
                DispatchQueue.main.async { completion?(nil) }
                return
            }
            DispatchQueue.main.async { completion?(stored) }
        }
    }

    /// Pinning copies the payload into the pinned collection, so a retention
    /// sweep of an old day can never delete what the user pinned.
    func setPinned(id: UUID, pinned: Bool, completion: ((Bool) -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self, let root = self.rootURL else {
                DispatchQueue.main.async { completion?(false) }
                return
            }
            guard let source = self.allRecords().first(where: { $0.id == id }) else {
                DispatchQueue.main.async { completion?(false) }
                return
            }
            var pinnedRecords = self.pinnedRecords()
            if pinned {
                guard !pinnedRecords.contains(where: { $0.id == id }) else {
                    DispatchQueue.main.async { completion?(true) }
                    return
                }
                var copy = XClipboardRecord(id: source.id, kind: source.kind,
                                            timestamp: source.timestamp, text: source.text,
                                            isPinned: true)
                if source.isImage {
                    guard let imageRelative = source.imageFile,
                          let data = self.readData(relative: imageRelative) else {
                        DispatchQueue.main.async { completion?(false) }
                        return
                    }
                    let target = XClipboardSupport.relativePinnedImagePath(id: id)
                    guard Self.writeData(data, root: root, relative: target) else {
                        DispatchQueue.main.async { completion?(false) }
                        return
                    }
                    copy.imageFile = target
                    let thumbnailTarget = XClipboardSupport.relativePinnedThumbnailPath(id: id)
                    if let thumbnailRelative = source.thumbnailFile,
                       let thumbnail = self.readData(relative: thumbnailRelative),
                       Self.writeData(thumbnail, root: root, relative: thumbnailTarget) {
                        copy.thumbnailFile = thumbnailTarget
                    }
                }
                pinnedRecords.append(copy)
            } else {
                guard let existing = pinnedRecords.first(where: { $0.id == id }) else {
                    DispatchQueue.main.async { completion?(true) }
                    return
                }
                pinnedRecords.removeAll { $0.id == id }
                Self.removeFile(root: root, relative: existing.imageFile)
                Self.removeFile(root: root, relative: existing.thumbnailFile)
            }
            guard self.writePinnedRecords(pinnedRecords) else {
                DispatchQueue.main.async { completion?(false) }
                return
            }
            DispatchQueue.main.async { completion?(true) }
        }
    }

    /// Promote a pin to the head of the pinned list, or take the marker off it.
    /// Only a pin can be promoted: the marker is carried by the pinned copy, so
    /// an unpin drops it with the copy, and the ordinary record and its payload
    /// files are never touched. The pin's own timestamp is not rewritten, so
    /// removing the marker puts the card back in the pinned chronology.
    func setTopMarked(id: UUID, top: Bool, completion: ((Bool) -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self else {
                DispatchQueue.main.async { completion?(false) }
                return
            }
            var records = self.pinnedRecords()
            guard let index = records.firstIndex(where: { $0.id == id }) else {
                DispatchQueue.main.async { completion?(false) }
                return
            }
            if top {
                let marked = records.filter(\.isTopMarked).compactMap(\.topMarkedAt)
                records[index].isTopMarked = true
                records[index].topMarkedAt = XClipboardSupport.topMarkTime(existing: marked,
                                                                           now: self.now())
            } else {
                guard records[index].isTopMarked else {
                    DispatchQueue.main.async { completion?(true) }
                    return
                }
                records[index].isTopMarked = false
                records[index].topMarkedAt = nil
            }
            guard self.writePinnedRecords(records) else {
                DispatchQueue.main.async { completion?(false) }
                return
            }
            DispatchQueue.main.async { completion?(true) }
        }
    }

    /// Deletes records and their payloads. The pinned copy and the ordinary
    /// record it was pinned from share one id, so one card's Delete removes
    /// both, which is what one card means to the user.
    func remove(ids: Set<UUID>, completion: ((Bool) -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self, let root = self.rootURL else {
                DispatchQueue.main.async { completion?(false) }
                return
            }
            var ok = true
            let pinned = self.pinnedRecords()
            let doomedPinned = pinned.filter { ids.contains($0.id) }
            if !doomedPinned.isEmpty {
                if !self.writePinnedRecords(pinned.filter { !ids.contains($0.id) }) { ok = false }
                for record in doomedPinned {
                    Self.removeFile(root: root, relative: record.imageFile)
                    Self.removeFile(root: root, relative: record.thumbnailFile)
                }
            }
            for dateKey in self.dayKeys() {
                let records = self.dayRecords(dateKey)
                let doomed = records.filter { ids.contains($0.id) }
                guard !doomed.isEmpty else { continue }
                guard self.writeDayRecords(dateKey, records.filter { !ids.contains($0.id) }) else {
                    ok = false
                    continue
                }
                for record in doomed {
                    Self.removeFile(root: root, relative: record.imageFile)
                    Self.removeFile(root: root, relative: record.thumbnailFile)
                }
            }
            DispatchQueue.main.async { completion?(ok) }
        }
    }

    /// Everything: every day folder and the pinned payloads. The pinned index
    /// goes first, so a failure part way through leaves a readable store rather
    /// than a half-deleted one.
    func clearAll(completion: ((Bool) -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self, let root = self.rootURL else {
                DispatchQueue.main.async { completion?(false) }
                return
            }
            var ok = self.writePinnedRecords([])
            for dateKey in self.dayKeys() {
                let directory = root.appendingPathComponent(dateKey, isDirectory: true)
                if (try? FileManager.default.removeItem(at: directory)) == nil { ok = false }
            }
            self.dayCache.removeAll()
            ok = Self.removePinnedPayloads(root: root) && ok
            DispatchQueue.main.async { completion?(ok) }
        }
    }

    // MARK: - Queue only

    private func dayKeys() -> [String] {
        guard let root = rootURL,
              let names = try? FileManager.default.contentsOfDirectory(atPath: root.path)
        else { return [] }
        return XClipboardSupport.dayKeys(in: names)
    }

    private func allRecords() -> [XClipboardRecord] {
        var ordinary: [XClipboardRecord] = []
        for dateKey in dayKeys() {
            ordinary.append(contentsOf: dayRecords(dateKey))
        }
        return XClipboardSupport.merged(ordinary: ordinary, pinned: pinnedRecords())
    }

    private func dayRecords(_ dateKey: String) -> [XClipboardRecord] {
        if let cached = dayCache[dateKey] { return cached }
        let records: [XClipboardRecord]
        if let root = rootURL,
           let data = FileManager.default.contents(
               atPath: Self.dayHistoryURL(root: root, dateKey: dateKey).path) {
            records = Self.decodeRecords(data) ?? []
        } else {
            records = []
        }
        dayCache[dateKey] = records
        trimDayCache()
        return records
    }

    @discardableResult
    private func writeDayRecords(_ dateKey: String, _ records: [XClipboardRecord]) -> Bool {
        let sorted = XClipboardSupport.sortedNewestFirst(records)
        guard let root = rootURL, let data = Self.encodeRecords(sorted) else { return false }
        let url = Self.dayHistoryURL(root: root, dateKey: dateKey)
        guard Self.writeDirectory(url.deletingLastPathComponent()) else { return false }
        guard PrivateFileStore.write(data, to: url) else { return false }
        dayCache[dateKey] = sorted
        trimDayCache()
        return true
    }

    private func pinnedRecords() -> [XClipboardRecord] {
        if let cached = pinnedCache { return cached }
        let records: [XClipboardRecord]
        if let root = rootURL, let url = Self.pinnedHistoryURL(root),
           let data = FileManager.default.contents(atPath: url.path) {
            records = Self.decodeRecords(data) ?? []
        } else {
            records = []
        }
        pinnedCache = records
        return records
    }

    @discardableResult
    private func writePinnedRecords(_ records: [XClipboardRecord]) -> Bool {
        guard let root = rootURL, let url = Self.pinnedHistoryURL(root),
              let data = Self.encodeRecords(records.map { record in
                  // Everything the record carries is kept, the promotion marker
                  // included; only the pin flag is asserted.
                  var pinned = record
                  pinned.isPinned = true
                  return pinned
              }) else { return false }
        let directory = url.deletingLastPathComponent()
        guard Self.writeDirectory(directory), PrivateFileStore.write(data, to: url) else { return false }
        pinnedCache = records
        return true
    }

    private func readData(relative: String?) -> Data? {
        // A relative path is data that came out of an index file, so it is
        // checked before it reaches the file system: nothing in an index may
        // walk out of the store with `..`.
        guard let relative, Self.isContainedRelative(relative), let root = rootURL else { return nil }
        return FileManager.default.contents(atPath: root.appendingPathComponent(relative).path)
    }

    /// Queue only: the readable absolute path of a card's image file.
    private func absoluteImagePath(_ record: XClipboardRecord) -> String? {
        guard record.isImage, let relative = record.imageFile,
              Self.isContainedRelative(relative), let root = rootURL else { return nil }
        let url = root.appendingPathComponent(relative)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url.path
    }

    private func prune(retentionDays: Int) {
        guard let root = rootURL else { return }
        let cutoff = XClipboardSupport.cutoffDateKey(today: now(), retentionDays: retentionDays,
                                                     calendar: calendar)
        for dateKey in XClipboardSupport.expiredDateKeys(keys: dayKeys(), cutoff: cutoff) {
            let directory = root.appendingPathComponent(dateKey, isDirectory: true)
            // Only ever a validated `YYYY-MM-DD` folder directly under our own
            // root: this cannot reach the pinned collection, let alone a parent.
            guard (try? FileManager.default.removeItem(at: directory)) != nil else { continue }
            dayCache.removeValue(forKey: dateKey)
        }
    }

    private func trimDayCache() {
        guard dayCache.count > Self.dayCacheLimit else { return }
        for dateKey in dayCache.keys.sorted(by: >).dropFirst(Self.dayCacheLimit) {
            dayCache.removeValue(forKey: dateKey)
        }
    }

    /// One day's index file: `<root>/<dateKey>/<dateKey>-history.json`.
    ///
    /// The reader and the writer name it through this one function. They used to
    /// name it independently, and they disagreed: the writer created the file
    /// inside the day folder and the reader opened `<root>/<dateKey>-history.json`
    /// one level above it. A capture therefore reached the disk, and the panel
    /// and the Settings count read an empty history, because the file the reader
    /// asked for never existed.
    static func dayHistoryURL(root: URL, dateKey: String) -> URL {
        root.appendingPathComponent(dateKey, isDirectory: true)
            .appendingPathComponent(XClipboardSupport.historyFileName(dateKey: dateKey))
    }

    private static func pinnedHistoryURL(_ root: URL) -> URL? {
        root.appendingPathComponent(XClipboardSupport.pinnedDirectoryName, isDirectory: true)
            .appendingPathComponent(XClipboardSupport.pinnedHistoryFileName)
    }

    /// True when `relative` stays inside its root once normalized.
    static func isContainedRelative(_ relative: String) -> Bool {
        !relative.hasPrefix("/")
            && !relative.split(separator: "/").contains("..")
    }

    private static func directoryURL(root: URL, relative: String) -> URL {
        root.appendingPathComponent(relative).deletingLastPathComponent()
    }

    /// Owner-only, with its parents.
    private static func writeDirectory(_ url: URL) -> Bool {
        PrivateFileStore.createDirectory(at: url)
    }

    private static func writeData(_ data: Data, root: URL, relative: String) -> Bool {
        guard isContainedRelative(relative) else { return false }
        guard writeDirectory(directoryURL(root: root, relative: relative)) else { return false }
        return PrivateFileStore.write(data, to: root.appendingPathComponent(relative))
    }

    private static func removeFile(root: URL, relative: String?) {
        guard let relative, isContainedRelative(relative) else { return }
        try? FileManager.default.removeItem(at: root.appendingPathComponent(relative))
    }

    private static func removePinnedPayloads(root: URL) -> Bool {
        let manager = FileManager.default
        var ok = true
        for name in [XClipboardSupport.pinnedImagesDirectoryName,
                     XClipboardSupport.pinnedThumbnailsDirectoryName] {
            let url = root.appendingPathComponent(XClipboardSupport.pinnedDirectoryName)
                .appendingPathComponent(name, isDirectory: true)
            guard manager.fileExists(atPath: url.path) else { continue }
            if (try? manager.removeItem(at: url)) == nil { ok = false }
        }
        return ok
    }

    // MARK: - Payload helpers

    static func encodeRecords(_ records: [XClipboardRecord]) -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(records)
    }

    /// nil means the file is not readable JSON. A caller treats that as an empty
    /// day; it never writes an empty index over a file it could not read,
    /// because only a real mutation rewrites an index.
    static func decodeRecords(_ data: Data) -> [XClipboardRecord]? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let records = try? decoder.decode([XClipboardRecord].self, from: data) else { return nil }
        return records.filter { record in
            // A hand-edited or truncated index must not put a card on screen
            // with neither payload nor file, and must not smuggle in a kind the
            // feature does not store.
            record.kind == .text ? record.text != nil : record.imageFile != nil
        }
    }

    static func isImageSizeAllowed(imageData: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(imageData as CFData,
                                                       [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return false }
        return XClipboardSupport.isImageSizeAllowed(width: width, height: height)
    }

    /// PNG bytes, from whatever bitmap flavor the pasteboard offered. A source
    /// that is already PNG is kept as it is: re-encoding a screenshot that needs
    /// nothing costs a full decode for no gain.
    static func pngCopy(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData,
                                                       [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        if let type = CGImageSourceGetType(source) as? String,
           UTType(type)?.conforms(to: .png) == true {
            return data
        }
        guard let image = CGImageSourceCreateImageAtIndex(source, 0,
                                                         [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output,
                                                                 UTType.png.identifier as CFString,
                                                                 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    /// The 112 px JPEG a card draws. ImageIO's thumbnail reads a downsampled
    /// image, so a 6000 px screenshot is never decoded at full size for a card
    /// the width of a thumb.
    static func thumbnailJPEG(pngData: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(pngData as CFData,
                                                       [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceShouldCacheImmediately: true,
                  kCGImageSourceThumbnailMaxPixelSize: XClipboardSupport.thumbnailPixelSize,
              ] as CFDictionary)
        else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output,
                                                                 UTType.jpeg.identifier as CFString,
                                                                 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image,
                                   [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    /// Decodes through ImageIO and wraps a `CGImage`. `NSImage(data:)` decodes
    /// lazily, and a lazy image on a card is decoded again at draw time, on the
    /// main thread, while the list scrolls.
    static func decodeImage(_ data: Data) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData,
                                                       [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateImageAtIndex(source, 0,
                                                          [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }
}
