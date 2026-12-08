// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import AppKit
import ApplicationServices
import Combine
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import WebKit

/// Native port of sux-mac's day-partitioned clipboard history.
final class SuxClipboardHistoryService: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate, NSWindowDelegate {
    static let shared = SuxClipboardHistoryService()

    @Published private(set) var itemCount = 0
    @Published private(set) var pinnedCount = 0

    struct Entry: Codable, Identifiable, Equatable {
        var id: String
        var type: String
        var timestamp: Date
        var content: String?
        var imagePath: String?
        var sourceImagePath: String?
        var thumbnailPath: String?
        var sourceID: String?
        var pinnedAt: Date?
        var topMarkedAt: Date?
        var isPinned: Bool { pinnedAt != nil }
        var dateKey: String { Self.dateFormatter.string(from: timestamp) }
        var displayStamp: String { Self.stampFormatter.string(from: timestamp) }
        private static let dateFormatter: DateFormatter = {
            let value = DateFormatter()
            value.locale = Locale(identifier: "en_US_POSIX")
            value.timeZone = .current
            value.dateFormat = "yyyy-MM-dd"
            return value
        }()
        private static let stampFormatter: DateFormatter = {
            let value = DateFormatter()
            value.locale = Locale(identifier: "en_US_POSIX")
            value.timeZone = .current
            value.dateFormat = "yyyy-MM-dd HH:mm:ss"
            return value
        }()
    }

    private enum Scope { case all, pinned, date(String) }
    private let fileManager = FileManager.default
    private let pasteboard = NSPasteboard.general
    private let pageSize = 32
    private let retentionDays = 7
    private let thumbnailDimension = 112
    private let maximumImageDimension = 32_768
    private var captureSubscription: AnyCancellable?
    private var lastText = ""
    private var entries: [Entry] = []
    private var pins: [Entry] = []
    private var visibleEntries: [Entry] = []
    private var selectedIDs: [String] = []
    private var scope: Scope = .all
    private var kindFilter = "all"
    private var query = ""
    private var loadedCount = 32
    private var targetApplication: NSRunningApplication?
    private var panel: NSPanel?
    private var webView: WKWebView?
    private var hasLoadedPanelHTML = false
    private var outsideClickMonitor: Any?
    private var localClickMonitor: Any?
    private var closeWorkItem: DispatchWorkItem?
    private var panelDragOffset: NSPoint?
    private var pasteGeneration = 0
    private var captureInFlight = false
    private var syntheticCaptureSuppressionUntil = Date.distantPast
    private let persistQueue = DispatchQueue(label: "com.sadoyo.sux-clipboard.persist", qos: .utility)

    private var rootURL: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Sadoyo/SuxClipboardHistory", isDirectory: true)
    }
    private var pinnedURL: URL { rootURL.appendingPathComponent("pinned", isDirectory: true) }
    private var pinnedIndexURL: URL { pinnedURL.appendingPathComponent("pinned-history.json") }

    private override init() {
        super.init()
        restoreFromDisk()
    }

    func syncWithPreferences() {
        let enabled = AppFeature.clipboardHistory.isAvailable
            && UserDefaults.standard.bool(forKey: DefaultsKey.clipboardHistoryEnabled)
        if enabled { startCapture() }
        else { stopCapture() }
        if !AppFeature.clipboardHistory.isAvailable { closePanel() }
    }

    func flushBeforeTermination() { persistQueue.sync {} }

    func suppressSyntheticCapture(for interval: TimeInterval = 0.8, expectedPasteboardChanges: Int = 2) {
        syntheticCaptureSuppressionUntil = Date().addingTimeInterval(max(0, interval))
        ClipboardHistoryService.shared.ignoreNextChange(upTo: NSPasteboard.general.changeCount + 1)
    }

    func togglePanel() {
        if panel?.isVisible == true { closePanel() }
        else { showPanel() }
    }

    func showPanel() {
        guard AppFeature.clipboardHistory.isAvailable else { return }
        closeWorkItem?.cancel()
        closeWorkItem = nil
        rememberPasteTarget()
        cleanupExpiredDays()
        startCapture()
        scope = .all
        kindFilter = "all"
        query = ""
        selectedIDs = []
        loadedCount = pageSize
        visibleEntries = currentCollection()
        createPanelIfNeeded()
        guard let panel, let webView else { return }
        positionPanel(panel)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        panel.makeKey()
        if !hasLoadedPanelHTML {
            hasLoadedPanelHTML = true
            webView.loadHTMLString(panelHTML(), baseURL: rootURL)
        } else {
            // Keep the WebView alive between presentations. Reloading the full
            // document replays its entry animation and briefly exposes stale
            // content, which looks like a double flash when the panel opens.
            evaluate("window.resetPanelState && window.resetPanelState()")
            evaluate("window.resetFilters && window.resetFilters()")
            evaluate("document.getElementById('clipboard-panel-shell')?.classList.remove('panel-leave')")
            renderPanel()
            // The document already exists, so nothing re-loads, re-focuses, or
            // scrolls by itself: ask for the search box at the top of the list
            // on every opening.
            focusSearchField(clearQuery: true, resetScroll: true)
        }
        installDismissMonitors(for: panel)
    }

    private func startCapture() {
        guard AppFeature.clipboardHistory.isAvailable,
              UserDefaults.standard.bool(forKey: DefaultsKey.clipboardHistoryEnabled),
              captureSubscription == nil else { return }
        captureSubscription = ClipboardHistoryService.shared.capturedEntry
            .sink { [weak self] sourceEntry in
                DispatchQueue.main.async { self?.capture(sourceEntry) }
            }
    }

    private func stopCapture() {
        captureSubscription?.cancel()
        captureSubscription = nil
        captureInFlight = false
    }

    private func capture(_ sourceEntry: ClipboardHistoryEntry) {
        guard Date() >= syntheticCaptureSuppressionUntil, !captureInFlight else { return }
        captureInFlight = true
        defer { captureInFlight = false }
        switch sourceEntry.kind {
        case .text:
            guard !sourceEntry.text.isEmpty else { return }
            captureText(sourceEntry.text)
        case .image:
            guard let name = sourceEntry.imageFile,
                  let data = ClipboardImageStore.imageData(named: name),
                  let image = NSImage(data: data) else { return }
            lastText = ""
            captureImage(image)
        case .files:
            return
        }
    }

    private func captureText(_ text: String) {
        guard text != lastText, text.count <= ClipboardHistoryEditing.maxCharacters else { return }
        lastText = text
        append(Entry(id: UUID().uuidString, type: "text", timestamp: Date(), content: text))
    }

    private func captureImage(_ image: NSImage) {
        lastText = ""
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              bitmap.pixelsWide > 0, bitmap.pixelsHigh > 0,
              bitmap.pixelsWide <= maximumImageDimension,
              bitmap.pixelsHigh <= maximumImageDimension,
              let png = bitmap.representation(using: .png, properties: [:]) else { return }
        let timestamp = Date()
        let directory = dayURL(Self.dateKey(for: timestamp)).appendingPathComponent("images", isDirectory: true)
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let name = UUID().uuidString + ".png"
            let imageURL = directory.appendingPathComponent(name)
            try png.write(to: imageURL, options: .atomic)
            let thumbnailURL = directory.appendingPathComponent(name.replacingOccurrences(of: ".png", with: ".jpg"))
            if let source = CGImageSourceCreateWithData(png as CFData, nil),
               let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                   kCGImageSourceCreateThumbnailFromImageAlways: true,
                   kCGImageSourceThumbnailMaxPixelSize: thumbnailDimension,
                   kCGImageSourceShouldCacheImmediately: true
               ] as CFDictionary),
               let destination = CGImageDestinationCreateWithURL(thumbnailURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(destination, thumbnail, [kCGImageDestinationLossyCompressionQuality: 0.78] as CFDictionary)
                if !CGImageDestinationFinalize(destination) { try? fileManager.removeItem(at: thumbnailURL) }
            }
            append(Entry(id: UUID().uuidString, type: "image", timestamp: timestamp,
                         imagePath: imageURL.path,
                         thumbnailPath: fileManager.fileExists(atPath: thumbnailURL.path) ? thumbnailURL.path : nil))
        } catch {
            NSLog("[SuxClipboardHistory] Image persistence failed: %@", String(describing: error))
        }
    }

    private func append(_ entry: Entry) {
        entries.append(entry)
        entries.sort { $0.timestamp > $1.timestamp }
        persistDay(entry.dateKey)
        lastText = entries.first?.type == "text" ? (entries.first?.content ?? "") : ""
        updateCounts()
        if panel?.isVisible == true {
            visibleEntries = currentCollection()
            renderPanel()
        }
    }

    private func restoreFromDisk() {
        do {
            try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
            let directories = try fileManager.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: [.isDirectoryKey])
            var restored: [Entry] = []
            for directory in directories {
                let key = directory.lastPathComponent
                guard Self.isDateKey(key) else { continue }
                let index = directory.appendingPathComponent("history.json")
                guard let data = try? Data(contentsOf: index),
                      let dayEntries = try? JSONDecoder.sux.decode([Entry].self, from: data) else { continue }
                restored.append(contentsOf: dayEntries)
            }
            entries = restored.sorted { $0.timestamp > $1.timestamp }
            lastText = entries.first?.type == "text" ? (entries.first?.content ?? "") : ""
            if let data = try? Data(contentsOf: pinnedIndexURL),
               let decoded = try? JSONDecoder.sux.decode([Entry].self, from: data) {
                pins = decoded.sorted(by: Self.pinSort)
            }
            if entries.isEmpty && pins.isEmpty { importLegacyHistoryIfNeeded() }
            cleanupExpiredDays()
            updateCounts()
        } catch {
            NSLog("[SuxClipboardHistory] Restore failed: %@", String(describing: error))
        }
    }

    /// One-time, read-only import of the original Hammerspoon history folder.
    /// The old folder is never modified; images are copied into Sadoyo's
    /// Application Support store and JSON records are rewritten in native form.
    private func importLegacyHistoryIfNeeded() {
        let importKey = "suxClipboardHistoryLegacyImportCompleted"
        guard !UserDefaults.standard.bool(forKey: importKey) else { return }
        let legacyRoot = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents/github/sux-mac/clipboard-history", isDirectory: true)
        guard fileManager.fileExists(atPath: legacyRoot.path) else {
            UserDefaults.standard.set(true, forKey: importKey)
            return
        }

        func copyAsset(_ source: String?, directory: URL, name: String, fallbackExtension: String) -> String? {
            guard let source, fileManager.fileExists(atPath: source) else { return nil }
            let sourceURL = URL(fileURLWithPath: source)
            let ext = sourceURL.pathExtension.isEmpty ? fallbackExtension : sourceURL.pathExtension
            let destination = directory.appendingPathComponent(name + "." + ext)
            do {
                try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
                if fileManager.fileExists(atPath: destination.path) { try fileManager.removeItem(at: destination) }
                try fileManager.copyItem(at: sourceURL, to: destination)
                return destination.path
            } catch {
                NSLog("[SuxClipboardHistory] Legacy asset import failed: %@", String(describing: error))
                return nil
            }
        }

        var imported: [Entry] = []
        var importedImagePaths: [String: String] = [:]
        if let directories = try? fileManager.contentsOfDirectory(at: legacyRoot, includingPropertiesForKeys: [.isDirectoryKey]) {
            for directory in directories {
                let dateKey = directory.lastPathComponent
                guard Self.isDateKey(dateKey) else { continue }
                let indexURL = directory.appendingPathComponent("history.json")
                guard let data = try? Data(contentsOf: indexURL),
                      let records = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { continue }
                for record in records {
                    guard let type = record["type"] as? String,
                          let seconds = (record["ts"] as? NSNumber)?.doubleValue else { continue }
                    let id = record["id"] as? String ?? UUID().uuidString
                    let timestamp = Date(timeIntervalSince1970: seconds)
                    if type == "text", let text = record["content"] as? String {
                        imported.append(Entry(id: id, type: "text", timestamp: timestamp, content: text))
                    } else if type == "image", let sourcePath = record["imagePath"] as? String {
                        let imagePath = copyAsset(sourcePath, directory: dayURL(dateKey).appendingPathComponent("images", isDirectory: true),
                                                  name: id, fallbackExtension: "png")
                        guard let imagePath else { continue }
                        let thumbnailPath = copyAsset(record["thumbnailPath"] as? String,
                                                       directory: dayURL(dateKey).appendingPathComponent("images", isDirectory: true),
                                                       name: id + "-thumbnail", fallbackExtension: "jpg")
                        importedImagePaths[id] = imagePath
                        imported.append(Entry(id: id, type: "image", timestamp: timestamp,
                                              imagePath: imagePath, sourceImagePath: imagePath,
                                              thumbnailPath: thumbnailPath))
                    }
                }
            }
        }

        let legacyPinnedURL = legacyRoot.appendingPathComponent("pinned", isDirectory: true).appendingPathComponent("pinned-history.json")
        if let data = try? Data(contentsOf: legacyPinnedURL),
           let records = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            for record in records {
                guard let type = record["type"] as? String,
                      let seconds = (record["ts"] as? NSNumber)?.doubleValue else { continue }
                let id = record["id"] as? String ?? UUID().uuidString
                let timestamp = Date(timeIntervalSince1970: seconds)
                let pinnedAt = (record["pinnedAt"] as? NSNumber)?.doubleValue
                let topMarkedAt = (record["topMarkedAt"] as? NSNumber)?.doubleValue
                let isTopMarked = record["topMarked"] as? Bool == true
                let topDate = topMarkedAt.map { Date(timeIntervalSince1970: $0) }
                    ?? (isTopMarked ? Date(timeIntervalSince1970: pinnedAt ?? seconds) : nil)
                let sourceID = record["sourceId"] as? String
                if type == "text" {
                    var text = record["content"] as? String
                    if text == nil, let contentPath = record["contentPath"] as? String {
                        text = try? String(contentsOfFile: contentPath, encoding: .utf8)
                    }
                    guard let text else { continue }
                    pins.append(Entry(id: id, type: "text", timestamp: timestamp, content: text,
                                      sourceID: sourceID, pinnedAt: Date(timeIntervalSince1970: pinnedAt ?? seconds),
                                      topMarkedAt: topDate))
                } else if type == "image", let sourcePath = record["imagePath"] as? String {
                    let imagePath = copyAsset(sourcePath, directory: pinnedURL.appendingPathComponent("images", isDirectory: true),
                                              name: id, fallbackExtension: "png")
                    guard let imagePath else { continue }
                    let thumbnailPath = copyAsset(record["thumbnailPath"] as? String,
                                                   directory: pinnedURL.appendingPathComponent("thumbnails", isDirectory: true),
                                                   name: id, fallbackExtension: "jpg")
                    let originalPath = record["sourcePath"] as? String
                    let resolvedSource = originalPath.flatMap { fileManager.fileExists(atPath: $0) ? $0 : nil }
                        ?? sourceID.flatMap { importedImagePaths[$0] }
                    pins.append(Entry(id: id, type: "image", timestamp: timestamp,
                                      imagePath: imagePath, sourceImagePath: resolvedSource,
                                      thumbnailPath: thumbnailPath, sourceID: sourceID,
                                      pinnedAt: Date(timeIntervalSince1970: pinnedAt ?? seconds),
                                      topMarkedAt: topDate))
                }
            }
        }

        entries.append(contentsOf: imported)
        entries.sort { $0.timestamp > $1.timestamp }
        pins.sort(by: Self.pinSort)
        updateCounts()
        lastText = entries.first?.type == "text" ? (entries.first?.content ?? "") : ""
        for key in Set(imported.map(\.dateKey)) { persistDay(key) }
        persistPins()
        UserDefaults.standard.set(true, forKey: importKey)
        NSLog("[SuxClipboardHistory] Imported %ld legacy history entries and %ld pinned entries",
              imported.count, pins.count)
    }

    private func updateCounts() {
        itemCount = entries.count
        pinnedCount = pins.count
    }

    private func persistDay(_ key: String) {
        let snapshot = entries.filter { $0.dateKey == key }
        let url = dayURL(key).appendingPathComponent("history.json")
        persistQueue.async { [weak self] in
            guard let self, let data = try? JSONEncoder.sux.encode(snapshot) else { return }
            do {
                try self.fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
            } catch { NSLog("[SuxClipboardHistory] Day write failed: %@", String(describing: error)) }
        }
    }

    private func persistPins() {
        let snapshot = pins
        let url = pinnedIndexURL
        persistQueue.async { [weak self] in
            guard let self, let data = try? JSONEncoder.sux.encode(snapshot) else { return }
            do {
                try self.fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
            } catch { NSLog("[SuxClipboardHistory] Pin write failed: %@", String(describing: error)) }
        }
    }

    private func cleanupExpiredDays() {
        let cutoff = Date().addingTimeInterval(-Double(retentionDays) * 86_400)
        let old = entries.filter { $0.timestamp < cutoff }
        let oldIDs = Set(old.map(\.id))
        entries.removeAll { oldIDs.contains($0.id) }
        for entry in old {
            if let path = entry.imagePath { try? fileManager.removeItem(atPath: path) }
            if let path = entry.thumbnailPath { try? fileManager.removeItem(atPath: path) }
        }
        lastText = entries.first?.type == "text" ? (entries.first?.content ?? "") : ""
        updateCounts()
        for key in Set(old.map(\.dateKey)) {
            let url = dayURL(key)
            let remaining = entries.filter { $0.dateKey == key }
            if remaining.isEmpty { try? fileManager.removeItem(at: url) }
            else { persistDay(key) }
        }
    }

    private func dayURL(_ key: String) -> URL { rootURL.appendingPathComponent(key, isDirectory: true) }

    private static func dateKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private static func isDateKey(_ value: String) -> Bool {
        value.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil
    }

    private static func pinSort(_ lhs: Entry, _ rhs: Entry) -> Bool {
        switch (lhs.topMarkedAt, rhs.topMarkedAt) {
        case let (left?, right?) where left != right: return left > right
        case (_?, nil): return true
        case (nil, _?): return false
        default: return lhs.timestamp > rhs.timestamp
        }
    }

    private func currentCollection() -> [Entry] {
        let pinnedIDs = Set(pins.compactMap(\.sourceID))
        let all = (pins + entries.filter { !pinnedIDs.contains($0.id) })
            .sorted { $0.timestamp == $1.timestamp ? $0.isPinned && !$1.isPinned : $0.timestamp > $1.timestamp }
        let base: [Entry]
        switch scope {
        case .all: base = all
        case .pinned: base = pins.sorted(by: Self.pinSort)
        case .date(let key): base = entries.filter { $0.dateKey == key }
        }
        let typed = kindFilter == "all" ? base : base.filter { $0.type == kindFilter }
        guard !query.isEmpty else { return typed }
        let needle = query.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        return typed.filter {
            let searchable = ($0.content ?? "") + " " + $0.displayStamp + " " + ($0.type == "image" ? "[image]" : "[text]")
            return searchable.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current).contains(needle)
        }
    }

    private func togglePin(_ entry: Entry) {
        if let index = pins.firstIndex(where: { $0.sourceID == entry.id || $0.id == entry.id }) {
            let removed = pins.remove(at: index)
            if let path = removed.imagePath, path.hasPrefix(pinnedURL.path) { try? fileManager.removeItem(atPath: path) }
            if let path = removed.thumbnailPath { try? fileManager.removeItem(atPath: path) }
            persistPins()
        } else {
            var pinned = entry
            pinned.id = UUID().uuidString
            pinned.sourceID = entry.id
            pinned.sourceImagePath = entry.sourceImagePath ?? entry.imagePath
            pinned.pinnedAt = Date()
            pinned.topMarkedAt = nil
            if entry.type == "image", let path = entry.imagePath {
                let destination = pinnedURL.appendingPathComponent("images", isDirectory: true).appendingPathComponent(pinned.id + ".png")
                do {
                    try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try fileManager.copyItem(atPath: path, toPath: destination.path)
                    pinned.imagePath = destination.path
                    if let thumb = entry.thumbnailPath {
                        let targetThumb = pinnedURL.appendingPathComponent("thumbnails", isDirectory: true).appendingPathComponent(pinned.id + ".jpg")
                        try fileManager.createDirectory(at: targetThumb.deletingLastPathComponent(), withIntermediateDirectories: true)
                        try? fileManager.copyItem(atPath: thumb, toPath: targetThumb.path)
                        pinned.thumbnailPath = fileManager.fileExists(atPath: targetThumb.path) ? targetThumb.path : nil
                    }
                } catch {
                    NSLog("[SuxClipboardHistory] Could not copy pinned image: %@", String(describing: error))
                    return
                }
            }
            pins.append(pinned)
            persistPins()
        }
        updateCounts()
        visibleEntries = currentCollection()
        renderPanel()
    }

    private func markTop(_ entry: Entry, marked: Bool) {
        guard let index = pins.firstIndex(where: { $0.id == entry.id }) else { return }
        pins[index].topMarkedAt = marked ? Date() : nil
        persistPins()
        visibleEntries = currentCollection()
        renderPanel()
    }

    private func clearAll() {
        entries.removeAll()
        pins.removeAll()
        lastText = ""
        persistQueue.sync {
            try? fileManager.removeItem(at: rootURL)
            try? fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        }
        persistPins()
        selectedIDs.removeAll()
        evaluate("window.resetPanelState && window.resetPanelState()")
        visibleEntries.removeAll()
        updateCounts()
        renderPanel()
    }

    private func rememberPasteTarget() {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier != Bundle.main.bundleIdentifier,
              app.activationPolicy == .regular, !app.isTerminated else {
            targetApplication = nil
            return
        }
        targetApplication = app
    }

    private func imagePathForPathPaste(_ entry: Entry) -> String? {
        if let source = entry.sourceImagePath, fileManager.fileExists(atPath: source) { return source }
        if let image = entry.imagePath, fileManager.fileExists(atPath: image) { return image }
        return nil
    }

    /// Replace every pasteboard flavor, rather than adding a string flavor to
    /// an existing image item. NSPasteboard.setString alone does not clear the
    /// previous image payload; the delimiter paste after an image would then
    /// paste that image a second time.
    private func setPasteboardText(_ text: String) -> Bool {
        pasteboard.clearContents()
        ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
        let result = pasteboard.setString(text, forType: .string)
        ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
        return result
    }

    private func setPasteboard(_ entry: Entry, pathsOnly: Bool = false, appendNewline: Bool = false) -> Bool {
        if pathsOnly, entry.type == "image" {
            guard let path = imagePathForPathPaste(entry) else { return false }
            return setPasteboardText(path + (appendNewline ? "\n" : ""))
        }
        if entry.type == "text", let text = entry.content {
            return setPasteboardText(text + (appendNewline ? "\n" : ""))
        }
        pasteboard.clearContents()
        ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
        if entry.type == "image", let path = entry.imagePath,
           let image = NSImage(contentsOfFile: path) {
            let result = pasteboard.writeObjects([image])
            ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
            return result
        }
        return false
    }

    private func visibleEntry(uid: String, fallbackIndex: Int) -> Entry? {
        if !uid.isEmpty {
            return visibleEntries.first(where: { ($0.sourceID ?? $0.id) == uid })
        }
        return visibleEntries.indices.contains(fallbackIndex) ? visibleEntries[fallbackIndex] : nil
    }

    /// Resolve the visible range by stable card identity, not by a row index
    /// into the backing collection. The WebView sends only cards actually
    /// rendered in the active scope/filter/search, in newest-first DOM order.
    private func visibleRange(uids: [String], startUID: String) -> [Entry]? {
        guard let start = uids.firstIndex(of: startUID), !uids.isEmpty else { return nil }
        let map = visibleEntries.reduce(into: [String: Entry]()) { result, entry in
            result[entry.sourceID ?? entry.id] = entry
        }
        let rangeUIDs = uids[...start].reversed()
        var result: [Entry] = []
        for uid in rangeUIDs {
            guard let entry = map[uid] else { return nil }
            result.append(entry)
        }
        return result
    }

    private func postPasteShortcut() {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else { return }
        down.flags = CGEventFlags.maskCommand
        up.flags = CGEventFlags.maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private func paste(_ list: [Entry], pathsOnly: Bool = false) {
        guard !list.isEmpty, let first = list.first else { return }
        // Match sux-mac's all-or-nothing validation for path batches: do not
        // start pasting a range and discover halfway through that an image path
        // has disappeared or a text entry has no payload.
        if pathsOnly {
            let valid = list.allSatisfy { entry in
                if entry.type == "text" { return entry.content != nil }
                if entry.type == "image" { return imagePathForPathPaste(entry) != nil }
                return false
            }
            guard valid else { NSSound.beep(); return }
        }
        pasteGeneration += 1
        let generation = pasteGeneration
        let target = targetApplication
        selectedIDs.removeAll()
        closePanel()

        // A text batch has one unambiguous result: the entries in the requested
        // order, separated by the same newlines the multi-step path inserts.
        // Paste it once instead of racing several pasteboard rewrites and
        // synthetic Cmd+V events (the first item could otherwise be repeated
        // by a target that had not observed the intermediate clipboard change).
        if !pathsOnly, list.allSatisfy({ $0.type == "text" && $0.content != nil }) {
            let combined = list.compactMap(\.content).joined(separator: "\n") + "\n"
            let batch = Entry(id: UUID().uuidString, type: "text",
                              timestamp: Date(), content: combined)
            guard setPasteboard(batch) else { NSSound.beep(); return }
            guard let target, !target.isTerminated else { return }
            guard AXIsProcessTrusted() else { Permissions.shared.requestAccessibility(); return }
            target.activate(options: [])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self, self.pasteGeneration == generation else { return }
                self.postPasteShortcut()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                    guard let self, self.pasteGeneration == generation else { return }
                    if let newest = self.entries.first { _ = self.setPasteboard(newest) }
                }
            }
            return
        }

        // Do not pre-write the first item here. pasteStep owns each item write
        // immediately before its one paste event, after the target is active.
        guard let target, !target.isTerminated else {
            guard setPasteboard(first, pathsOnly: pathsOnly) else { NSSound.beep(); return }
            return
        }
        guard AXIsProcessTrusted() else {
            _ = setPasteboard(first, pathsOnly: pathsOnly)
            Permissions.shared.requestAccessibility()
            return
        }
        target.activate(options: [])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, self.pasteGeneration == generation else { return }
            self.pasteStep(list, index: 0, generation: generation, pathsOnly: pathsOnly)
        }
    }

    private func pasteStep(_ list: [Entry], index: Int, generation: Int, pathsOnly: Bool) {
        guard generation == pasteGeneration, index < list.count else {
            if let newest = entries.first { _ = setPasteboard(newest) }
            return
        }
        let entry = list[index]
        // sux-mac appends a newline to text and path payloads before their one
        // paste. A native image is different: paste the image, then paste a
        // separate newline after it so the target can insert the next item.
        let appendNewline = entry.type == "text" || pathsOnly
        guard setPasteboard(entry, pathsOnly: pathsOnly, appendNewline: appendNewline) else {
            pasteStep(list, index: index + 1, generation: generation, pathsOnly: pathsOnly)
            return
        }
        postPasteShortcut()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, self.pasteGeneration == generation else { return }
            let advance = {
                self.pasteStep(list, index: index + 1, generation: generation, pathsOnly: pathsOnly)
            }
            guard entry.type == "image", !pathsOnly else {
                advance()
                return
            }
            guard self.setPasteboardText("\n") else {
                advance()
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                guard self.pasteGeneration == generation else { return }
                self.postPasteShortcut()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: advance)
            }
        }
    }

    private func copy(_ entry: Entry) {
        guard setPasteboard(entry) else { NSSound.beep(); return }
    }

    private func createPanelIfNeeded() {
        guard panel == nil else { return }
        let controller = WKUserContentController()
        controller.add(self, name: "clipboardHistory")
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.setValue(false, forKey: "drawsBackground")
        view.navigationDelegate = self
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 980, height: 783),
                            styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.title = "Clipboard History"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.contentView = view
        panel.delegate = self
        self.panel = panel
        self.webView = view
    }

    private func positionPanel(_ panel: NSPanel) {
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main
        let frame = screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let width = min(980, frame.width - 24)
        let height = min(783, frame.height - 24)
        panel.setFrame(NSRect(x: frame.midX - width / 2, y: frame.midY - height / 2,
                              width: width, height: height), display: true)
    }

    private func installDismissMonitors(for panel: NSPanel) {
        removeDismissMonitors()
        localClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseDragged, .leftMouseUp]
        ) { [weak self, weak panel] event in
            guard let self, let panel, panel.isVisible else { return event }
            switch event.type {
            case .leftMouseDown:
                if event.window === panel {
                    let bounds = panel.contentView?.bounds ?? .zero
                    let point = event.locationInWindow
                    if point.y >= bounds.maxY - 42, point.x < bounds.maxX - 180 {
                        let mouse = NSEvent.mouseLocation
                        self.panelDragOffset = NSPoint(x: mouse.x - panel.frame.minX,
                                                        y: mouse.y - panel.frame.minY)
                    }
                } else if !panel.frame.insetBy(dx: -2, dy: -2).contains(NSEvent.mouseLocation) {
                    self.closePanel()
                }
            case .leftMouseDragged:
                if let offset = self.panelDragOffset {
                    let mouse = NSEvent.mouseLocation
                    var origin = NSPoint(x: mouse.x - offset.x, y: mouse.y - offset.y)
                    if let screen = panel.screen ?? NSScreen.main {
                        let visible = screen.visibleFrame
                        origin.x = min(max(visible.minX, origin.x), visible.maxX - panel.frame.width)
                        origin.y = min(max(visible.minY, origin.y), visible.maxY - panel.frame.height)
                    }
                    panel.setFrameOrigin(origin)
                }
            case .leftMouseUp:
                self.panelDragOffset = nil
            case .rightMouseDown, .otherMouseDown:
                if event.window !== panel,
                   !panel.frame.insetBy(dx: -2, dy: -2).contains(NSEvent.mouseLocation) {
                    self.closePanel()
                }
            default:
                break
            }
            return event
        }
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self, weak panel] _ in
            guard let self, let panel, panel.isVisible,
                  !panel.frame.insetBy(dx: -2, dy: -2).contains(NSEvent.mouseLocation) else { return }
            self.closePanel()
        }
    }

    private func removeDismissMonitors() {
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor); self.localClickMonitor = nil }
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor); self.outsideClickMonitor = nil }
    }

    func hidePanel() { closePanel() }

    /// True only while the panel is actually on screen.
    ///
    /// Closing the panel only orders it out: the panel object and its last
    /// frame are kept for the next opening. Hit tests must not treat that
    /// stale frame as an exclusion zone, because it silently swallowed pointer
    /// input on the display where the panel was last opened (normally the
    /// primary display) long after the panel had closed.
    func isPointInsidePanel(_ point: CGPoint) -> Bool {
        guard let panel, panel.isVisible else { return false }
        return panel.frame.contains(point)
    }

    func dismissIfOutside(_ point: CGPoint) {
        guard panel?.isVisible == true, !isPointInsidePanel(point) else { return }
        closePanel()
    }

    private func closePanel(animated: Bool = true) {
        removeDismissMonitors()
        targetApplication = nil
        selectedIDs.removeAll()
        evaluate("window.resetPanelState && window.resetPanelState()")
        panelDragOffset = nil
        guard let panel, panel.isVisible else { return }
        closeWorkItem?.cancel()
        guard animated, webView != nil else {
            panel.orderOut(nil)
            panel.alphaValue = 1
            closeWorkItem = nil
            return
        }
        evaluate("document.getElementById('clipboard-panel-shell')?.classList.add('panel-leave')")
        let work = DispatchWorkItem { [weak self] in
            self?.panel?.orderOut(nil)
            self?.panel?.alphaValue = 1
            self?.closeWorkItem = nil
        }
        closeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14, execute: work)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        renderPanel()
        // The first opening builds the document after the window is on screen,
        // so the search box, the scroller, and the chips only exist from here
        // on. The fresh markup already reads All with no kind filter.
        evaluate("window.resetFilters && window.resetFilters()")
        focusSearchField(clearQuery: true, resetScroll: true)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        // Covers openings where the panel turns key a beat after it is ordered
        // front, and re-openings over another app.
        focusSearchField()
    }

    func windowWillClose(_ notification: Notification) { closePanel(animated: false) }

    /// Puts the caret in the panel's search box, optionally starting the list
    /// at its top.
    ///
    /// A DOM `focus()` is dropped while the web view is not the window's first
    /// responder, so the responder is claimed first; that is why focusing from
    /// the page script alone does not survive the panel opening.
    private func focusSearchField(clearQuery: Bool = false, resetScroll: Bool = false) {
        guard let panel, let webView, panel.isVisible else { return }
        if panel.firstResponder !== webView {
            panel.makeFirstResponder(webView)
        }
        evaluate("window.focusSearchField && window.focusSearchField(\(clearQuery ? "true" : "false"), \(resetScroll ? "true" : "false"))")
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        let uid = body["uid"] as? String ?? ""
        let index = body["index"] as? Int ?? 0
        let selected = body["uids"] as? [String] ?? selectedIDs
        switch action {
        case "close": closePanel()
        case "search":
            query = body["query"] as? String ?? ""
            visibleEntries = currentCollection()
            loadedCount = pageSize
            renderPanel()
        case "scope":
            let key = body["dateKey"] as? String ?? ""
            scope = key == "pinned" ? .pinned : (key.isEmpty ? .all : .date(key))
            visibleEntries = currentCollection()
            loadedCount = pageSize
            renderPanel()
        case "filter":
            kindFilter = body["kind"] as? String ?? "all"
            visibleEntries = currentCollection()
            loadedCount = pageSize
            renderPanel()
        case "loadMore":
            loadedCount += pageSize
            renderPanel()
        case "paste":
            guard let entry = visibleEntry(uid: uid, fallbackIndex: index) else { return }
            paste([entry])
        case "copy", "copyHistoryEntry":
            guard let entry = visibleEntry(uid: uid, fallbackIndex: index) else { return }
            copy(entry)
        case "pin":
            guard let entry = visibleEntry(uid: uid, fallbackIndex: index) else { return }
            togglePin(entry)
        case "top", "removeTop":
            guard let entry = visibleEntry(uid: uid, fallbackIndex: index) else { return }
            markTop(entry, marked: action == "top")
        case "selectItem":
            if !selectedIDs.contains(uid) {
                guard selectedIDs.count < 99 else {
                    NSSound.beep()
                    evaluate("window.alert && window.alert('You can select up to 99 clipboard items')")
                    return
                }
                selectedIDs.append(uid)
            }
            renderPanel()
        case "deselectItem":
            selectedIDs.removeAll { $0 == uid }
            renderPanel()
        case "pasteSelected", "pasteSelectedOrder", "pasteSelectedPaths", "pasteSelectedOrderPaths":
            guard let chosen = resolveSelectedEntries(selected) else {
                NSSound.beep()
                return
            }
            let selectionOrder = action == "pasteSelectedOrder" || action == "pasteSelectedOrderPaths"
            let pathsOnly = action == "pasteSelectedPaths" || action == "pasteSelectedOrderPaths"
            let ordered = selectionOrder ? chosen : chosen.sorted {
                if $0.timestamp != $1.timestamp { return $0.timestamp < $1.timestamp }
                return ($0.sourceID ?? $0.id) < ($1.sourceID ?? $1.id)
            }
            paste(ordered, pathsOnly: pathsOnly)
        case "pasteAllFrom", "pasteAllFromPaths":
            let visibleUIDs = body["visibleUIDs"] as? [String] ?? []
            guard let range = visibleRange(uids: visibleUIDs, startUID: uid), !range.isEmpty else {
                NSSound.beep()
                return
            }
            paste(range, pathsOnly: action == "pasteAllFromPaths")
        case "preview":
            guard let entry = visibleEntry(uid: uid, fallbackIndex: index) else { return }
            if entry.type == "image", let path = entry.imagePath,
               let data = try? Data(contentsOf: URL(fileURLWithPath: path)) {
                evaluate("window.showImagePreview && window.showImagePreview(\(Self.jsLiteral("data:image/png;base64," + data.base64EncodedString())));")
            } else {
                let fullText = entry.content ?? ""
                let lines = fullText.components(separatedBy: .newlines)
                let excerpt = lines.prefix(30).joined(separator: "\n")
                let preview = lines.count > 30 ? excerpt + "\n… (preview limited to first 30 lines)" : excerpt
                evaluate("window.showPreview && window.showPreview(\(Self.jsLiteral(preview)));")
            }
        case "copyPath", "pastePath":
            guard let entry = visibleEntry(uid: uid, fallbackIndex: index),
                  let path = imagePathForPathPaste(entry) else { return }
            guard setPasteboardText(path) else { NSSound.beep(); return }
            if action == "pastePath", let targetApplication, !targetApplication.isTerminated {
                guard AXIsProcessTrusted() else { Permissions.shared.requestAccessibility(); return }
                let target = targetApplication
                closePanel()
                target.activate(options: [])
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    self.postPasteShortcut()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        if let newest = self.entries.first { _ = self.setPasteboard(newest) }
                    }
                }
            }
        case "clearAll": clearAll()
        case "reloadSoftware":
            let alert = NSAlert()
            alert.messageText = "Restart Sadoyo?"
            alert.informativeText = "The app will close and reopen to reload its configuration."
            alert.addButton(withTitle: "Restart")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn { FeatureRuntime.shared.relaunchApp() }
        default: break
        }
    }

    private func selectedEntryMap() -> [String: Entry] {
        var result = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        for pin in pins { result[pin.sourceID ?? pin.id] = pin }
        return result
    }

    /// The source implementation refuses a multi-paste if any selected UID
    /// cannot be resolved. Never silently paste only a subset of the selection.
    private func resolveSelectedEntries(_ uids: [String]) -> [Entry]? {
        guard !uids.isEmpty else { return nil }
        let map = selectedEntryMap()
        var seen = Set<String>()
        var result: [Entry] = []
        for uid in uids {
            guard seen.insert(uid).inserted else { continue }
            guard let entry = map[uid] else { return nil }
            result.append(entry)
        }
        return result.count == Set(uids).count ? result : nil
    }

    private func renderPanel() {
        guard panel?.isVisible == true else { return }
        evaluate("window.updateCards && window.updateCards(\(Self.jsLiteral(cardsHTML())), \(visibleEntries.count));")
    }

    private func cardsHTML() -> String {
        let pageEntries = Array(visibleEntries.prefix(loadedCount))
        guard !pageEntries.isEmpty else { return "<div class='empty'>No clipboard items</div>" }
        let cards = pageEntries.enumerated().map { index, entry -> String in
            let uid = Self.htmlEscape(entry.sourceID ?? entry.id)
            let pinned = entry.isPinned || pins.contains(where: { $0.sourceID == entry.id })
            let preview: String
            if entry.type == "image", let thumb = entry.thumbnailPath,
               let data = try? Data(contentsOf: URL(fileURLWithPath: thumb)) {
                preview = "<img class='preview' src='data:image/jpeg;base64,\(data.base64EncodedString())'>"
            } else {
                preview = "<div class='text-preview'>\(Self.htmlEscape(entry.content.map { String($0.prefix(350)) } ?? "[Image]"))</div>"
            }
            let selected = selectedIDs.contains(entry.sourceID ?? entry.id) ? " checked" : ""
            let selectionOrder = selectedIDs.firstIndex(of: entry.sourceID ?? entry.id).map { String($0 + 1) } ?? ""
            let pinMark = pinned ? "📍" : ""
            let topMark = entry.topMarkedAt == nil ? "" : "⬆️"
            let selectionClass = selected.isEmpty ? "" : " selected multi-selected"
            return "<article class='item \(entry.type)-item\(selectionClass)' tabindex='0' data-index='\(index)' data-uid='\(uid)' data-kind='\(entry.type)' data-pinned='\(pinned)' data-top-marked='\(entry.topMarkedAt != nil)'><div class='card-meta-row'><input class='card-select-checkbox' type='checkbox' data-uid='\(uid)'\(selected)><span class='selection-order'>\(selectionOrder)</span><span class='stamp'>\(entry.displayStamp)</span><span class='card-indicators'><span class='pin-mark'>\(pinMark)</span><span class='top-mark'>\(topMark)</span></span></div>\(preview)</article>"
        }.joined()
        let more = visibleEntries.count > pageEntries.count ? "<div class='load-more-wrap'><button class='action' data-action='loadMore'>Load more</button></div>" : ""
        return cards + more
    }

    private func panelHTML() -> String {
        let dates = (0..<7).compactMap { offset -> String? in
            guard let date = Calendar.current.date(byAdding: .day, value: -offset, to: Date()) else { return nil }
            let key = Self.dateKey(for: date)
            // Today is a permanent filter, even before the first item is
            // captured. Otherwise a panel opened early in the day has no way
            // to switch to today's scope when new items arrive.
            if offset != 0 && !entries.contains(where: { $0.dateKey == key }) { return nil }
            let label = offset == 0 ? "Today" : offset == 1 ? "Yesterday" : String(key.suffix(5)).replacingOccurrences(of: "-", with: ".")
            return "<button class='action filter-button' data-scope='\(key)'>\(label)</button>"
        }.joined()
        return """
                <!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>
        :root {
        color-scheme: light dark;
        --panel-bg: #1d1f24;
        --panel-fg: #f5f6f8;
        --header-bg: #202329;
        --border: #3c4049;
        --control-bg: #15171b;
        --control-border: #454a55;
        --card-bg: #272a31;
        --card-border: #414650;
        --button-bg: #30343d;
        --button-border: #4a505b;
        --muted: #aab0bd;
        --subtle: #8e96a5;
        --accent: #7da6ff;
        --selected-bg: #293b55;
        --filter-selected-bg: #e6e8ec;
        --filter-selected-fg: #202329;
        --selected-border: #8cb1ff;
        --footer-bg: #1d1f24;
        }
        @media (prefers-color-scheme: light) {
        :root {
        --panel-bg: #f5f6f8;
        --panel-fg: #202124;
        --header-bg: #ffffff;
        --border: #d8dbe2;
        --control-bg: #e5e7eb;
        --control-border: #c8ccd4;
        --card-bg: #ffffff;
        --card-border: #d5d9e0;
        --button-bg: #edf0f5;
        --button-border: #d0d5de;
        --muted: #626b79;
        --subtle: #697386;
        --accent: #2463eb;
        --selected-bg: #c8d9fb;
        --filter-selected-bg: #454a55;
        --filter-selected-fg: #ffffff;
        --selected-border: #5d8df7;
        --footer-bg: #f5f6f8;
        }
        }
        * { box-sizing: border-box; }
        html, body { width:100%; height:100%; margin:0; overflow:hidden; background:transparent; }
        body {
        background:transparent;
        color:var(--panel-fg);
        font-family:-apple-system,BlinkMacSystemFont,"Helvetica Neue",sans-serif;
        display:flex;
        flex-direction:column;
        }
        #clipboard-panel-shell {
        display:flex;
        flex-direction:column;
        width:100%;
        height:100%;
        min-width:0;
        min-height:0;
        overflow:hidden;
        border:0;
        border-radius:18px;
        background:var(--panel-bg);
        box-shadow:0 10px 30px rgba(0,0,0,.22);
        clip-path:inset(0 round 18px);
        isolation:isolate;
        }
        #clipboard-panel-shell > header,
        #clipboard-panel-shell > main,
        #clipboard-panel-shell > footer { min-width:0; }
        /* Panel open/close animation. The native window is borderless and transparent,
        so the shell - the only painted surface - fades and settles in place. Lua
        drives these classes: the window is shown on the enter state, the transition
        is armed on the next tick, and the close teardown waits for the leave. */
        #clipboard-panel-shell.panel-enter { opacity:0; transform:scale(.965) translateY(10px); }
        #clipboard-panel-shell.panel-enter-active { transition:opacity 150ms ease-out, transform 220ms cubic-bezier(.22,.72,.24,1); opacity:1; transform:none; }
        #clipboard-panel-shell.panel-leave { transition:opacity 120ms ease-in, transform 140ms ease-in; opacity:0; transform:scale(.985) translateY(6px); }
        @media (prefers-reduced-motion: reduce) {
        #clipboard-panel-shell.panel-enter,
        #clipboard-panel-shell.panel-enter-active,
        #clipboard-panel-shell.panel-leave { transition:none; opacity:1; transform:none; }
        }
        header { flex:0 0 auto; position:relative; z-index:5; padding:14px 16px 12px; background:var(--header-bg); }
        .top { display:flex; align-items:center; justify-content:space-between; gap:14px; }
        h1 { margin:0; font-size:14px; font-weight:650; cursor:move; user-select:none; }
        .header-tools { display:flex; align-items:center; gap:10px; margin-left:auto; }
        .header-clear,.header-reload { flex-shrink:0; }
        .count { color:var(--muted); font-size:12px; white-space:nowrap; }
        #clipboard-title { cursor:move; user-select:none; -webkit-user-select:none; }
        #clipboard-panel-shell.dragging { cursor:grabbing; }
        input { width:100%; margin-top:10px; padding:9px 11px; border-radius:9px; border:0; background:var(--control-bg); color:var(--panel-fg); font-size:13px; outline:none; box-shadow:none; }
        input:focus, input:focus-visible { border:0; background:var(--selected-bg); outline:0; box-shadow:none; }
        main:focus { outline:none; }
        .item:focus-visible { outline:2px solid var(--selected-border); outline-offset:2px; }
        .item[hidden], .load-more-wrap[hidden], .empty[hidden] { display:none!important; }
        .actions { display:flex; flex-wrap:wrap; gap:8px; margin-top:10px; }
        /* Separate date filters from content-type filters. */
        .filter-separator { display:block; flex:0 0 1px; width:1px; height:24px; align-self:center; margin:0 3px; background:var(--muted); opacity:.55; }
        .action { border:0; border-radius:8px; padding:7px 10px; background:var(--button-bg); color:var(--panel-fg); cursor:pointer; font-size:12px; box-shadow:none; }
        .action:hover, .action:focus, .action:focus-visible { background:var(--selected-bg); outline:0; box-shadow:none; }
        .action.primary { background:#3267d6; color:#ffffff; }
        .action.filter-button[aria-pressed="true"] { background:var(--filter-selected-bg); color:var(--filter-selected-fg); }
        .action.danger { color:#dc2626; font-weight:700; }
        @media (prefers-color-scheme: dark) {
        .action.danger { color:#fb923c; }
        }
        @media (prefers-color-scheme: light) {
        .action.danger { color:#dc2626; }
        }
        .image-detail { pointer-events:auto; width:min(92vw,1120px); height:min(86vh,900px); max-width:calc(100vw - 24px); max-height:calc(100vh - 24px); padding:34px 12px 12px; }

        main { flex:1 1 auto; min-height:0; overflow-y:auto; overflow-x:hidden; overscroll-behavior:contain; scroll-padding-block:16px; padding:16px 12px; display:flex; flex-direction:column; align-items:stretch; gap:12px; }
        #clipboard-items.item-grid { display:grid; grid-template-columns:repeat(auto-fill,minmax(230px,1fr)); grid-auto-rows:min-content; gap:12px; align-items:start; align-content:start; }

        /* Tab focuses the results container to enable arrow-key navigation. Keep that
        container focus invisible; individual cards retain their own focus/selection
        outlines so the blue border never wraps the entire grid. */
        #clipboard-items:focus,
        #clipboard-items:focus-visible {
        outline: none !important;
        box-shadow: none !important;
        }
        .load-more-wrap { flex:0 0 auto; width:100%; display:flex; justify-content:flex-start; }
        .item { position:relative; cursor:default; }
        .item, .item * { cursor:default; }
        .item:hover { background:var(--selected-bg); }
        /* This overlay lives directly under body, outside the scrolling grid and its
        stacking contexts. Its z-index intentionally exceeds the fixed header. */
        body > #clipboard-preview-overlay { display:none; position:fixed; inset:auto; z-index:2147483647; align-items:center; justify-content:center; padding:16px; background:rgba(0,0,0,.34); box-sizing:border-box; border-radius:18px; overflow:hidden; clip-path:inset(0 round 18px); isolation:isolate; }
        body > #clipboard-preview-overlay.open { display:flex; }
        body > #clipboard-preview-overlay .manual-preview { display:none; position:relative; inset:auto; transform:none; margin:auto; width:min(720px, calc(100vw - 32px)); max-width:calc(100vw - 32px); max-height:calc(100vh - 32px); padding:16px; color:var(--panel-fg); background:var(--card-bg); border:1px solid var(--card-border); border-radius:12px; box-shadow:0 18px 48px rgba(0,0,0,.85); overflow:auto; box-sizing:border-box; flex:none; }
        body > #clipboard-preview-overlay .manual-preview.open { display:block; }
        #clipboard-preview-overlay .manual-preview-title { color:var(--muted); font-size:12px; margin-bottom:10px; }
        #clipboard-preview-overlay .manual-preview-content { max-height:calc(100vh - 96px); overflow:auto; white-space:pre-wrap; overflow-wrap:anywhere; word-break:break-word; font-size:14px; line-height:1.55; user-select:text; }
        body > #clipboard-preview-overlay .manual-preview.image-detail { display:none; width:min(1120px, calc(100vw - 32px)); height:calc(100vh - 64px); max-height:calc(100vh - 64px); padding:14px; overflow:hidden; box-sizing:border-box; }
        body > #clipboard-preview-overlay .manual-preview.image-detail.open { display:flex; flex-direction:column; align-items:center; justify-content:center; }
        body > #clipboard-preview-overlay .manual-preview.image-detail img { display:block; width:100%; height:100%; min-width:0; min-height:0; max-width:100%; max-height:100%; object-fit:contain; border-radius:5px; margin:0 auto; flex:1 1 auto; }
        .item { font:inherit; width:100%; min-width:0; color:inherit; text-align:left; border:0; border-radius:12px; background:var(--card-bg); padding:10px; cursor:default; overflow:hidden; }
        #clipboard-items .item { position:relative; margin:0; border:0; outline:0; }
        #clipboard-items .item:focus,
        #clipboard-items .item:focus-visible { outline:0; }
        #clipboard-items .item.selected,
        #clipboard-items .item:focus,
        #clipboard-items .item:focus-visible,
        #clipboard-items .item:focus-within { z-index:1; background:var(--selected-bg); box-shadow:none; }
        #clipboard-items .item:hover:not(.selected):not(:focus):not(:focus-visible):not(:focus-within) {
        background:color-mix(in srgb, var(--selected-bg) 42%, var(--card-bg));
        }
        /* Explicit pointer-hover state keeps hover feedback reliable in the native WebView. */
        #clipboard-items .item.pointer-hover:not(.selected):not(:focus):not(:focus-visible):not(:focus-within) {
        background:color-mix(in srgb, var(--selected-bg) 42%, var(--card-bg));
        }
        .actions .filter-button.pointer-hover:not([aria-pressed="true"]) {
        background:var(--selected-bg);
        }
        .card-meta-row { position:relative; display:grid; grid-template-columns:16px 22px minmax(0,1fr) auto; column-gap:5px; align-items:center; box-sizing:border-box; width:calc(100% + 20px); min-height:26px; margin:-10px -10px 9px; padding:6px 10px; border-radius:12px 12px 0 0; background:transparent; cursor:pointer; transition:background-color .12s ease; }
        .card-meta-row:hover { background:transparent; }
        .card-meta-row:focus-within { outline:0; }
        .card-meta-row .stamp { position:static; grid-column:3; grid-row:1; justify-self:center; min-width:0; max-width:100%; overflow:hidden; text-overflow:ellipsis; transform:none; margin:0; text-align:center; white-space:nowrap; pointer-events:none; }
        .card-select-checkbox { -webkit-appearance:none; appearance:none; box-sizing:border-box; display:inline-grid; place-content:center; grid-column:1; grid-row:1; justify-self:start; width:15px; height:15px; margin:0; padding:0; border:0; border-radius:4px; background:var(--control-bg); color:#fff; cursor:pointer; z-index:2; }
        .card-select-checkbox:checked { border:0; border-radius:4px; background:#3478e5; }
        .card-select-checkbox:checked::after { content:""; width:7px; height:4px; border:solid #fff; border-width:0 0 2px 2px; transform:rotate(-45deg) translate(1px,-1px); }
        .card-select-checkbox:focus-visible { outline:2px solid var(--accent); outline-offset:2px; }
        .card-meta-row .selection-order { grid-column:2; grid-row:1; justify-self:start; min-width:0; color:var(--text); font-size:11px; line-height:1; white-space:nowrap; }
        .card-meta-row .selection-order { box-sizing:border-box; width:22px; min-width:22px; }
        .card-meta-row .selection-order:empty { visibility:hidden; }
        .card-meta-row .pin-mark { font-size:12px; line-height:1.1; }
        .image-item .meta { padding-top:0; padding-bottom:9px; }
        .image-item .preview { width:100%; height:160px; max-width:100%; object-fit:contain; object-position:center center; display:block; background:var(--control-bg); border-radius:7px; }
        .image-item .preview { aspect-ratio:auto; }
        .image-item .preview:not([src]), .image-item .preview[src=""] { object-fit:contain; }
        .text-preview { overflow-wrap:anywhere; word-break:break-word; }
        .preview.placeholder { display:flex; align-items:center; justify-content:center; color:var(--muted); }
        .meta { padding:9px 2px 1px; }
        .kind { font-size:10px; letter-spacing:.12em; color:var(--accent); font-weight:700; }
        /* Pinned cards carry a corner marker beside the type label. It is decorative
        and click-through, so selection, click-to-paste, keyboard navigation, and the
        context menu keep working exactly as on ordinary cards. */
        /* Reserve a fixed slot for each indicator. Selection only changes the
        checkmark visibility; the pin never shifts when a pinned card is selected. */
        .card-indicators { position:static; grid-column:4; grid-row:1; justify-self:end; display:flex; align-items:center; justify-content:flex-end; gap:3px; min-width:0; pointer-events:none; user-select:none; }
        .card-indicators > .multi-select-mark,
        .card-indicators > .pin-mark { flex:0 0 16px; width:16px; height:16px; box-sizing:border-box; }
        .card-indicators > .multi-select-mark { display:inline-flex; visibility:hidden; align-items:center; justify-content:center; border-radius:50%; background:#2878e8; color:#fff; font-size:13px; font-weight:700; line-height:1; box-shadow:0 1px 4px rgba(0,0,0,.35); }
        .card-indicators > .multi-select-mark[style*="display: none"] { display:inline-flex !important; visibility:hidden; }
        .card-indicators > .multi-select-mark[style*="display: inline-flex"] { visibility:visible; }
        .card-indicators > .pin-mark { display:inline-flex; align-items:center; justify-content:center; font-size:12px; line-height:1.1; }
        .card-indicators > .top-mark { display:inline-flex; flex:0 0 16px; width:16px; height:16px; align-items:center; justify-content:center; font-size:12px; line-height:1.1; }
        .item .meta { padding-right:52px; }
        .item.multi-selected { background:var(--selected-bg); }
        .stamp { color:var(--muted); font-size:10px; margin:0; }
        .text-preview { margin-top:10px; min-height:70px; max-height:120px; overflow:hidden; white-space:pre-wrap; overflow-wrap:anywhere; word-break:normal; font-size:13px; line-height:1.45; }
        .hint { color:var(--subtle); font-size:10px; margin-top:8px; }
        .empty { color:var(--muted); text-align:center; padding:40px 12px; grid-column:1/-1; }
        footer { flex:0 0 auto; display:flex; align-items:center; justify-content:space-between; gap:12px; padding:8px 16px; color:var(--muted); background:var(--footer-bg); font-size:11px; }
        footer .count { margin-left:auto; }
        body.keyboard-mode #search { outline:0; box-shadow:none; }

        #context{display:none;position:fixed;z-index:2147483647;min-width:250px;padding:5px;border:1px solid var(--border);border-radius:9px;background:var(--card-bg);box-shadow:0 8px 28px rgba(0,0,0,.45)}#context button{display:block;width:100%;border:0;border-radius:6px;background:transparent;color:var(--panel-fg);text-align:left;padding:9px 10px;font:13px -apple-system,sans-serif;cursor:pointer}#context button:hover{background:var(--selected-bg)}.preview-close{position:absolute;top:7px;right:7px;z-index:2;border:0;border-radius:6px;padding:5px 8px;background:var(--button-bg);color:var(--panel-fg);cursor:pointer}
        </style></head><body><div id="clipboard-panel-shell"><header><div class="top"><h1 id="clipboard-title">Clipboard History</h1><div class="header-tools"><button class="action danger header-clear" data-action="clearAll">⚠️ Clear All</button><button class="action header-reload" data-action="reloadSoftware">↻ Restart</button></div></div>
        <input id="search" placeholder="Search clipboard history here... Press Enter to search." autocomplete="off" autocorrect="off" autocapitalize="off" spellcheck="false">
        <div class="actions"><button class="action filter-button" data-scope="pinned">📍</button><button class="action filter-button" data-scope="" aria-pressed="true">All</button>\(dates)<span class="filter-separator"></span><button class="action filter-button" data-kind="text">Text</button><button class="action filter-button" data-kind="image">Images</button></div></header>
        <main><div id="clipboard-items" class="item-grid">\(cardsHTML())</div></main><footer><span>Tab: next result · Shift+Tab: previous · Arrow keys: navigate · Click: paste · Esc: close</span><span class="count" id="count">\(visibleEntries.count) matching items</span></footer></div>
        <div id="clipboard-preview-overlay"><div class="manual-preview text-detail"><button class="preview-close" type="button">✕</button><div class="manual-preview-title">Clipboard text</div><div class="manual-preview-content"></div></div><div class="manual-preview image-detail"><button class="preview-close" type="button">✕</button><img alt="Clipboard image preview"></div></div><div id="context"></div>
        <script>
        const bridge=(action,p={})=>{try{window.webkit.messageHandlers.clipboardHistory.postMessage({action,...p})}catch(e){}};
        let query='',kind='all',scope='',selected=[],selectedKinds={};const items=document.getElementById('clipboard-items'),search=document.getElementById('search'),menu=document.getElementById('context'),shell=document.getElementById('clipboard-panel-shell'),preview=document.getElementById('clipboard-preview-overlay'),textPreview=preview.querySelector('.text-detail'),imagePreview=preview.querySelector('.image-detail');
        // Multi-selection and the keyboard cursor belong to one presentation.
        // The document is kept alive, so a carried-over cursor sends Tab from
        // the filters to whatever card was last visited instead of the newest
        // result at the top of the list.
        window.resetPanelState=()=>{selected=[];selectedKinds={};menu.style.display='none';navState.navIndex=-1;navState.lastCardIndex=-1;navState.uid=null;navState.filterIndex=0;navState.lastFilterIndex=0;navState.area='search';clearCardSelection()};
        function updateCards(html,count){items.innerHTML=html;items.querySelectorAll('.item').forEach(x=>x.tabIndex=0);if(window.resetClipboardSelection)window.resetClipboardSelection();document.getElementById('count').textContent=(count??items.querySelectorAll('.item').length)+' matching items'}window.updateCards=updateCards;shell.classList.add('panel-enter');requestAnimationFrame(()=>{shell.classList.add('panel-enter-active');shell.classList.remove('panel-enter')});
        window.showPreview=text=>{textPreview.querySelector('.manual-preview-content').textContent=text;textPreview.classList.add('open');imagePreview.classList.remove('open');preview.classList.add('open')};window.showImagePreview=src=>{imagePreview.querySelector('img').src=src;imagePreview.classList.add('open');textPreview.classList.remove('open');preview.classList.add('open')};
        document.querySelectorAll('[data-scope]').forEach(b=>b.addEventListener('click',()=>{scope=b.dataset.scope;document.querySelectorAll('[data-scope]').forEach(x=>x.setAttribute('aria-pressed',String(x===b)));bridge('scope',{dateKey:scope})}));
        document.querySelectorAll('[data-kind]').forEach(b=>b.addEventListener('click',()=>{kind=b.dataset.kind===kind?'all':b.dataset.kind;document.querySelectorAll('[data-kind]').forEach(x=>x.setAttribute('aria-pressed',String(x.dataset.kind===kind)));bridge('filter',{kind})}));
        // The host opens the panel on All with no kind filter. The document is
        // kept alive between presentations, so the chips keep whatever the user
        // last pressed and read as a filter the list is not honoring.
        window.resetFilters=()=>{kind='all';scope='';document.querySelectorAll('[data-scope]').forEach(x=>x.setAttribute('aria-pressed',String(x.dataset.scope==='')));document.querySelectorAll('[data-kind]').forEach(x=>x.setAttribute('aria-pressed','false'))};
        search.addEventListener('keydown',e=>{if(e.key==='Enter'){query=search.value.trim();bridge('search',{query})}if(e.key==='Escape'&&search.value){e.preventDefault();e.stopPropagation();search.value='';query='';bridge('search',{query})}});
        function menuFor(card,x,y){const index=Number(card.dataset.index);const uid=card.dataset.uid||'';const pinned=card.dataset.pinned==='true';const selectedImages=selected.some(id=>selectedKinds[id]==='image');const options=[['preview','👁️ Preview'],['copyHistoryEntry','📋 Copy'],['pin',pinned?'📌 Unpin':'📍 Pin'],...(pinned?[['top','⬆️ Top']]:[]),...(pinned&&card.dataset.topMarked==='true'?[['removeTop','⬇️ Remove from Top']]:[]),['pasteAllFrom','🧴 Paste from Current to First'],...(selected.length?[['pasteSelected','📥 Paste All Selected'],['pasteSelectedOrder','🔢 Paste Selected in Selection Order']]:[]),...(card.dataset.kind==='image'?[['pastePath','🖼️ Paste Path'],['copyPath','📋 Copy Path'],...(selectedImages?[['pasteSelectedPaths','🖼️ Paste All Selected Paths'],['pasteSelectedOrderPaths','🔢 Paste Selected Paths in Order']]:[]),['pasteAllFromPaths','🖼️ Paste Paths from Current to First']]:[])];menu.innerHTML=options.map(([a,l])=>'<button data-context-action="'+a+'">'+l+'</button>').join('');menu.style.display='block';menu.style.left=Math.min(x,innerWidth-270)+'px';menu.style.top=Math.min(y,innerHeight-menu.offsetHeight-8)+'px';menu.dataset.index=String(index);menu.dataset.uid=uid;menu.querySelectorAll('button').forEach(b=>b.onclick=()=>{const visibleUIDs=[...items.querySelectorAll('.item')].map(x=>x.dataset.uid).filter(Boolean);bridge(b.dataset.contextAction,{index,uid,visibleUIDs,uids:selected});menu.style.display='none'})}
        document.addEventListener('click',e=>{const b=e.target.closest('[data-action]');if(b){if(b.dataset.action==='clearAll'&&!confirm('Delete all clipboard history and pinned items?'))return;bridge(b.dataset.action,{index:Number(b.closest('.item')?.dataset.index||0),uids:selected});return}const cb=e.target.closest('input[type=checkbox]');if(cb){const id=cb.dataset.uid;if(cb.checked){if(!selected.includes(id)){if(selected.length>=99){alert('You can select up to 99 clipboard items');cb.checked=false;return}selected.push(id)}selectedKinds[id]=cb.closest('.item')?.dataset.kind||'text';bridge('selectItem',{uid:id})}else{selected=selected.filter(x=>x!==id);delete selectedKinds[id];bridge('deselectItem',{uid:id})}return}const meta=e.target.closest('.card-meta-row');if(meta){const card=meta.closest('.item');const cb=meta.querySelector('input[type=checkbox]');if(card&&cb){const id=cb.dataset.uid;if(selected.includes(id)){selected=selected.filter(x=>x!==id);delete selectedKinds[id];cb.checked=false;bridge('deselectItem',{uid:id})}else{if(selected.length>=99){alert('You can select up to 99 clipboard items');return}selected.push(id);selectedKinds[id]=card.dataset.kind||'text';cb.checked=true;bridge('selectItem',{uid:id})}return}}const card=e.target.closest('.item');if(card){bridge('paste',{index:Number(card.dataset.index)})}if(!e.target.closest('#context'))menu.style.display='none'});
        document.addEventListener('contextmenu',e=>{const card=e.target.closest('.item');if(!card)return;e.preventDefault();menuFor(card,e.clientX,e.clientY)});
        menu.addEventListener('contextmenu',e=>e.preventDefault());
        preview.addEventListener('click',e=>{if(e.target===preview||e.target.closest('.preview-close')){preview.classList.remove('open');textPreview.classList.remove('open');imagePreview.classList.remove('open')}});
        items.tabIndex=0;items.setAttribute('role','listbox');items.setAttribute('aria-label','Clipboard history results');
        const navState={navIndex:-1,lastCardIndex:-1,uid:null,area:'search',filterIndex:0,lastFilterIndex:0};
        const filterButtons=()=>[...document.querySelectorAll('.filter-button')];
        const cards=()=>[...items.querySelectorAll('.item')].filter(card=>!card.hidden);
        const cardUIDs=()=>cards().map((card,index)=>card.dataset.uid||('idx:'+(card.dataset.index||index)));
        function navClamp(index,count){if(!(count>0))return -1;if(!Number.isInteger(index)||index<0)return 0;return Math.min(index,count-1)}
        function navReconcile(){
          const uids=cardUIDs(),count=uids.length;
          const oldIndex=navState.navIndex;
          let last=navState.uid?uids.indexOf(navState.uid):-1;
          if(last<0)last=navClamp(navState.lastCardIndex>=0?navState.lastCardIndex:oldIndex,count);
          navState.lastCardIndex=last;navState.uid=last>=0?uids[last]:null;
          navState.navIndex=oldIndex<0?-1:(last>=0?last:-1);
        }
        function clearCardSelection(){cards().forEach(card=>card.classList.remove('selected'))}
        function focusSearch(){
          navState.area='search';clearCardSelection();search.focus({preventScroll:true});
          if(search.setSelectionRange){try{search.setSelectionRange(search.value.length,search.value.length)}catch(_){}}
        }
        // Opening the panel always hands the keyboard to the search box and
        // puts the newest results in view. The document is kept alive between
        // presentations, so it keeps the scroll offset the user left it at,
        // which strands the opening on some middle row. The host resets the
        // query on its side, so the box is cleared to match the unfiltered
        // list it is showing. Scrolling stays in the opening path only: a
        // search, filter, or Load more re-render must not move the list.
        window.focusSearchField=(clearQuery,resetScroll)=>{if(clearQuery&&search.value!==''){search.value='';query=''}if(resetScroll){document.querySelectorAll('main').forEach(m=>{m.scrollTop=0});window.scrollTo(0,0)}focusSearch()};
        focusSearch();
        function setFilterFocus(index){
          const filters=filterButtons();
          if(!filters.length){focusSearch();return}
          navState.filterIndex=Math.max(0,Math.min(filters.length-1,index));
          navState.lastFilterIndex=navState.filterIndex;navState.area='filters';
          clearCardSelection();filters[navState.filterIndex].focus({preventScroll:true});
        }
        function focusCard(index){
          const list=cards();
          if(!list.length){navState.area='history';navState.navIndex=-1;navState.lastCardIndex=-1;navState.uid=null;clearCardSelection();items.focus({preventScroll:true});return}
          const next=Math.max(0,Math.min(list.length-1,index));
          navState.navIndex=next;navState.lastCardIndex=next;navState.uid=cardUIDs()[next]||null;navState.area='history';
          list.forEach((card,i)=>card.classList.toggle('selected',i===next));
          list[next].focus({preventScroll:true});
          const main=list[next].closest('main');
          if(main){const viewport=main.getBoundingClientRect(),rect=list[next].getBoundingClientRect();if(rect.top<viewport.top+12)main.scrollTop-=viewport.top+12-rect.top;else if(rect.bottom>viewport.bottom-12)main.scrollTop+=rect.bottom-(viewport.bottom-12)}
        }
        function navMove(forward){
          navReconcile();
          if(navState.area==='search'){if(forward)setFilterFocus(0);return}
          if(navState.area==='filters'){if(forward)focusCard(navState.lastCardIndex>=0?navState.lastCardIndex:0);else focusSearch();return}
          const next=navState.navIndex+(forward?1:-1);
          if(next<0)setFilterFocus(navState.lastFilterIndex);
          else if(next>=cards().length)focusSearch();
          else focusCard(next);
        }
        function resetClipboardSelection(){
          const oldArea=navState.area;navReconcile();
          if(oldArea==='history'&&navState.navIndex>=0){const list=cards();list.forEach((card,i)=>card.classList.toggle('selected',i===navState.navIndex))}
          else clearCardSelection();
        }
        items.addEventListener('focus',()=>{const list=cards();if(list.length){const index=Math.max(0,Math.min(list.length-1,navState.lastCardIndex));list.forEach((card,i)=>card.classList.toggle('selected',i===index))}});
        items.addEventListener('blur',clearCardSelection);
        document.addEventListener('focusin',e=>{
          const list=cards(),index=list.indexOf(e.target);
          if(index>=0){navState.navIndex=index;navState.lastCardIndex=index;navState.uid=cardUIDs()[index]||null;navState.area='history';list.forEach((card,i)=>card.classList.toggle('selected',i===index))}
          else if(e.target===search){navState.navIndex=-1;navState.area='search';clearCardSelection()}
          else{const index=filterButtons().indexOf(e.target);if(index>=0){navState.area='filters';navState.filterIndex=index;navState.lastFilterIndex=index;clearCardSelection()}}
        });
        document.addEventListener('keydown',e=>{
          const target=e.target,list=cards(),filters=filterButtons();
          const isCard=list.includes(target),isFilter=filters.includes(target);
          if(e.key==='Escape'){
            if(menu.style.display==='block'){e.preventDefault();menu.style.display='none';return}
            if(preview.classList.contains('open')){e.preventDefault();preview.classList.remove('open');textPreview.classList.remove('open');imagePreview.classList.remove('open');return}
            if(target!==search&&search.value!==''){e.preventDefault();search.value='';query='';bridge('search',{query});focusSearch();return}
            bridge('close');return
          }
          if(target===search&&e.key==='Enter')return;
          if(e.key==='Tab'&&(target===document.body||target===search||isCard||isFilter||target===items)){
            e.preventDefault();e.stopPropagation();navMove(!e.shiftKey);return
          }
          if(target===search&&e.key==='ArrowDown'){e.preventDefault();setFilterFocus(0);return}
          if(isFilter){
            const index=filters.indexOf(target);navState.area='filters';navState.filterIndex=index;navState.lastFilterIndex=index;
            if(e.key==='ArrowLeft'||e.key==='ArrowRight'){e.preventDefault();setFilterFocus(index+(e.key==='ArrowRight'?1:-1));return}
            if(e.key==='ArrowUp'){e.preventDefault();focusSearch();return}
            if(e.key==='ArrowDown'){e.preventDefault();focusCard(navState.lastCardIndex>=0?navState.lastCardIndex:0);return}
            return
          }
          if(isCard&&e.key==='ArrowUp'){
            const index=list.indexOf(target),columns=Math.max(1,Math.round((target.closest('main')?.clientWidth||250)/250));
            if(index>=0&&index<columns){e.preventDefault();setFilterFocus(navState.lastFilterIndex);return}
          }
          if(['ArrowDown','ArrowUp','ArrowLeft','ArrowRight'].includes(e.key)&&(isCard||target===items||(target===search&&e.key==='ArrowDown'))){
            e.preventDefault();
            const current=isCard?list.indexOf(target):(navState.lastCardIndex>=0?navState.lastCardIndex:0);
            let next=current;
            if(e.key==='ArrowRight')next=current+1;
            else if(e.key==='ArrowLeft')next=current-1;
            else{const columns=Math.max(1,Math.round((document.querySelector('main')?.clientWidth||250)/250));next=current+(e.key==='ArrowDown'?columns:-columns)}
            focusCard(next);return
          }
          if(isCard&&(e.key===' '||e.key==='Spacebar'||e.key==='Space')){e.preventDefault();bridge('paste',{index:Number(target.dataset.index||0)});return}
          if(isCard&&e.key==='Enter'){e.preventDefault();bridge('paste',{index:Number(target.dataset.index||0)})}
        });
        </script></body></html>
        """
    }

    private func evaluate(_ script: String) { webView?.evaluateJavaScript(script, completionHandler: nil) }

    private static func jsLiteral(_ value: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [value], options: [.fragmentsAllowed]),
              let encoded = String(data: data, encoding: .utf8),
              let start = encoded.firstIndex(of: "["),
              let end = encoded.lastIndex(of: "]") else { return "\"\"" }
        return String(encoded[encoded.index(after: start)..<end])
    }

    private static func htmlEscape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }
}

private extension JSONEncoder {
    static var sux: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}
private extension JSONDecoder {
    static var sux: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
