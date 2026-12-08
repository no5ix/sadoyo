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
import SwiftUI

/// Native port of sux-mac's day-partitioned clipboard history.
final class SuxClipboardHistoryService: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = SuxClipboardHistoryService()

    @Published private(set) var itemCount = 0
    @Published private(set) var pinnedCount = 0
    @Published private(set) var visibleEntries: [Entry] = []
    @Published private(set) var selectedIDs: [String] = []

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

    struct DateFilter: Identifiable { let key: String; let label: String; var id: String { key } }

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
    private var scope: Scope = .all
    private var kindFilter = "all"
    private var query = ""
    @Published private(set) var loadedCount = 32
    @Published private(set) var panelPresentationID = 0
    @Published private(set) var panelIsPresented = false
    private var targetApplication: NSRunningApplication?
    private var panel: NSPanel?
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
        panelIsPresented = true
        panelPresentationID += 1
        createPanelIfNeeded()
        guard let panel else { return }
        positionPanel(panel)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        panel.makeKey()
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
        guard let index = pins.firstIndex(where: { $0.id == entry.id || $0.sourceID == entry.id }) else { return }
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
        panel.contentViewController = NSHostingController(rootView: SuxClipboardHistoryPanelView(service: self))
        panel.delegate = self
        self.panel = panel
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
        panelDragOffset = nil
        panelIsPresented = false
        closeWorkItem?.cancel()
        closeWorkItem = nil

        guard animated, let panel, panel.isVisible else {
            panel?.orderOut(nil)
            panel?.alphaValue = 1
            return
        }

        let work = DispatchWorkItem { [weak self, weak panel] in
            guard let self, let panel else { return }
            panel.orderOut(nil)
            panel.alphaValue = 1
            self.closeWorkItem = nil
        }
        closeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14, execute: work)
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


    // MARK: - Native clipboard panel interface

    var nativeDisplayedEntries: [Entry] { Array(visibleEntries.prefix(loadedCount)) }

    var nativeActiveScopeKey: String {
        switch scope {
        case .all: return ""
        case .pinned: return "pinned"
        case .date(let key): return key
        }
    }

    var nativeActiveKind: String { kindFilter }

    var nativeDateFilters: [DateFilter] {
        (0..<7).compactMap { offset in
            guard let date = Calendar.current.date(byAdding: .day, value: -offset, to: Date()) else { return nil }
            let key = Self.dateKey(for: date)
            if offset != 0 && !entries.contains(where: { $0.dateKey == key }) { return nil }
            let label = offset == 0 ? "Today" : offset == 1 ? "Yesterday" : String(key.suffix(5)).replacingOccurrences(of: "-", with: ".")
            return DateFilter(key: key, label: label)
        }
    }

    func nativeIsPinned(_ entry: Entry) -> Bool {
        entry.isPinned || pins.contains(where: { $0.sourceID == entry.id || $0.id == entry.id })
    }

    func nativeIsTopMarked(_ entry: Entry) -> Bool {
        entry.topMarkedAt != nil || pins.contains(where: {
            ($0.sourceID == entry.id || $0.id == entry.id) && $0.topMarkedAt != nil
        })
    }

    func nativeSearch(_ value: String) {
        query = value.trimmingCharacters(in: .whitespacesAndNewlines)
        visibleEntries = currentCollection()
        loadedCount = pageSize
    }

    func nativeSetScope(_ key: String) {
        scope = key == "pinned" ? .pinned : (key.isEmpty ? .all : .date(key))
        visibleEntries = currentCollection()
        loadedCount = pageSize
    }

    func nativeSetKind(_ kind: String) {
        kindFilter = kindFilter == kind ? "all" : kind
        visibleEntries = currentCollection()
        loadedCount = pageSize
    }

    func nativeLoadMore() { loadedCount += pageSize }

    func nativeToggleSelection(_ entry: Entry) {
        let uid = entry.sourceID ?? entry.id
        if selectedIDs.contains(uid) {
            selectedIDs.removeAll { $0 == uid }
        } else if selectedIDs.count < 99 {
            selectedIDs.append(uid)
        } else {
            NSSound.beep()
        }
    }

    func nativePerform(_ action: String, entry: Entry? = nil) {
        switch action {
        case "close":
            closePanel()
        case "paste":
            guard let entry else { return }
            paste([entry])
        case "copy", "copyHistoryEntry":
            guard let entry else { return }
            copy(entry)
        case "pin":
            guard let entry else { return }
            togglePin(entry)
            visibleEntries = currentCollection()
        case "top", "removeTop":
            guard let entry else { return }
            markTop(entry, marked: action == "top")
        case "pasteSelected", "pasteSelectedOrder", "pasteSelectedPaths", "pasteSelectedOrderPaths":
            guard let chosen = resolveSelectedEntries(selectedIDs) else { NSSound.beep(); return }
            let selectionOrder = action == "pasteSelectedOrder" || action == "pasteSelectedOrderPaths"
            let pathsOnly = action == "pasteSelectedPaths" || action == "pasteSelectedOrderPaths"
            let ordered = selectionOrder ? chosen : chosen.sorted {
                if $0.timestamp != $1.timestamp { return $0.timestamp < $1.timestamp }
                return ($0.sourceID ?? $0.id) < ($1.sourceID ?? $1.id)
            }
            paste(ordered, pathsOnly: pathsOnly)
        case "pasteAllFrom", "pasteAllFromPaths":
            guard let entry else { return }
            let ids = nativeDisplayedEntries.map { $0.sourceID ?? $0.id }
            guard let range = visibleRange(uids: ids, startUID: entry.sourceID ?? entry.id), !range.isEmpty else {
                NSSound.beep(); return
            }
            paste(range, pathsOnly: action == "pasteAllFromPaths")
        case "copyPath", "pastePath":
            guard let entry, let path = imagePathForPathPaste(entry) else { return }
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
        case "clearAll":
            let alert = NSAlert()
            alert.messageText = "Clear clipboard history?"
            alert.informativeText = "Delete all clipboard history and pinned items?"
            alert.addButton(withTitle: "Clear All")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn { clearAll() }
        case "reloadSoftware":
            let alert = NSAlert()
            alert.messageText = "Restart Sadoyo?"
            alert.informativeText = "The app will close and reopen to reload its configuration."
            alert.addButton(withTitle: "Restart")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn { FeatureRuntime.shared.relaunchApp() }
        default:
            break
        }
    }

    private func renderPanel() {
        // Observable published state drives the native SwiftUI presentation.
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
