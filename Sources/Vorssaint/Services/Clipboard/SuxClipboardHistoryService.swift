// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import AppKit
import ApplicationServices
import Combine
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import WebKit

/// Native port of sux-mac's day-partitioned clipboard history.
final class SuxClipboardHistoryService: NSObject, ObservableObject, WKScriptMessageHandler, NSWindowDelegate {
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
    private var outsideClickMonitor: Any?
    private var localClickMonitor: Any?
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
        webView.loadHTMLString(panelHTML(), baseURL: rootURL)
        installDismissMonitors(for: panel)
    }

    private func startCapture() {
        guard captureSubscription == nil else { return }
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

        let legacyPinnedURL = legacyRoot.appendingPathComponent("pinned/pinned-history.json")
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
        let needle = query.localizedLowercase
        return typed.filter {
            let searchable = ($0.content ?? "") + " " + $0.displayStamp + " " + ($0.type == "image" ? "[image]" : "[text]")
            return searchable.localizedLowercase.contains(needle)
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
        try? fileManager.removeItem(at: rootURL)
        try? fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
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

    private func setPasteboard(_ entry: Entry, pathsOnly: Bool = false) -> Bool {
        pasteboard.clearContents()
        ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
        if pathsOnly, let path = entry.sourceImagePath ?? entry.imagePath {
            let result = pasteboard.setString(path, forType: .string)
            ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
            return result
        }
        if entry.type == "text", let text = entry.content {
            let result = pasteboard.setString(text, forType: .string)
            ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
            return result
        }
        if entry.type == "image", let path = entry.imagePath,
           let data = try? Data(contentsOf: URL(fileURLWithPath: path)) {
            let result = pasteboard.setData(data, forType: .png)
            ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
            return result
        }
        return false
    }

    private func postPasteShortcut() {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private func paste(_ list: [Entry], pathsOnly: Bool = false) {
        guard !list.isEmpty else { return }
        pasteGeneration += 1
        let generation = pasteGeneration
        let target = targetApplication
        selectedIDs.removeAll()
        closePanel()
        guard let first = list.first, setPasteboard(first, pathsOnly: pathsOnly) else { NSSound.beep(); return }
        guard let target, !target.isTerminated else { return }
        guard AXIsProcessTrusted() else { Permissions.shared.requestAccessibility(); return }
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
        guard setPasteboard(entry, pathsOnly: pathsOnly) else {
            pasteStep(list, index: index + 1, generation: generation, pathsOnly: pathsOnly)
            return
        }
        postPasteShortcut()
        DispatchQueue.main.asyncAfter(deadline: .now() + (entry.type == "image" ? 0.55 : 0.4)) { [weak self] in
            guard let self, self.pasteGeneration == generation else { return }
            if index + 1 < list.count {
                _ = self.pasteboard.setString("\n", forType: .string)
                ClipboardHistoryService.shared.ignoreNextChange(upTo: self.pasteboard.changeCount)
                self.postPasteShortcut()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    self.pasteStep(list, index: index + 1, generation: generation, pathsOnly: pathsOnly)
                }
            } else if let newest = self.entries.first {
                _ = self.setPasteboard(newest)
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
        panel.isMovableByWindowBackground = true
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
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self, weak panel] event in
            guard let self, let panel, panel.isVisible else { return event }
            if event.window !== panel, !panel.frame.insetBy(dx: -2, dy: -2).contains(NSEvent.mouseLocation) {
                self.closePanel()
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

    func isPointInsidePanel(_ point: CGPoint) -> Bool {
        panel?.frame.contains(point) == true
    }

    func dismissIfOutside(_ point: CGPoint) {
        guard panel?.isVisible == true, !isPointInsidePanel(point) else { return }
        closePanel()
    }

    private func closePanel() {
        removeDismissMonitors()
        panel?.orderOut(nil)
        targetApplication = nil
        selectedIDs.removeAll()
    }

    func windowWillClose(_ notification: Notification) { closePanel() }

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
            guard visibleEntries.indices.contains(index) else { return }
            paste([visibleEntries[index]])
        case "copy", "copyHistoryEntry":
            guard visibleEntries.indices.contains(index) else { return }
            copy(visibleEntries[index])
        case "pin":
            guard visibleEntries.indices.contains(index) else { return }
            togglePin(visibleEntries[index])
        case "top", "removeTop":
            guard visibleEntries.indices.contains(index) else { return }
            markTop(visibleEntries[index], marked: action == "top")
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
        case "pasteSelected":
            let map = selectedEntryMap()
            paste(selected.compactMap { map[$0] }.sorted { $0.timestamp < $1.timestamp })
        case "pasteSelectedOrder":
            let map = selectedEntryMap()
            paste(selected.compactMap { map[$0] })
        case "pasteSelectedPaths", "pasteSelectedOrderPaths":
            let map = selectedEntryMap()
            let chosen = selected.compactMap { map[$0] }
            paste(action == "pasteSelectedPaths" ? chosen.sorted { $0.timestamp < $1.timestamp } : chosen, pathsOnly: true)
        case "pasteAllFrom":
            guard visibleEntries.indices.contains(index) else { return }
            let start = visibleEntries[index]
            paste(visibleEntries.filter { $0.timestamp >= start.timestamp }.sorted { $0.timestamp < $1.timestamp })
        case "pasteAllFromPaths":
            guard visibleEntries.indices.contains(index) else { return }
            let start = visibleEntries[index]
            paste(visibleEntries.filter { $0.timestamp >= start.timestamp }.sorted { $0.timestamp < $1.timestamp }, pathsOnly: true)
        case "preview":
            guard visibleEntries.indices.contains(index) else { return }
            let entry = visibleEntries[index]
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
            guard visibleEntries.indices.contains(index), let path = visibleEntries[index].sourceImagePath ?? visibleEntries[index].imagePath else { return }
            _ = pasteboard.setString(path, forType: .string)
            ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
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

    private func renderPanel() {
        guard panel?.isVisible == true else { return }
        evaluate("window.updateCards && window.updateCards(\(Self.jsLiteral(cardsHTML())));")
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
            return "<article class='item \(entry.type)-item' tabindex='0' data-index='\(index)' data-uid='\(uid)' data-kind='\(entry.type)' data-pinned='\(pinned)' data-top-marked='\(entry.topMarkedAt != nil)'><div class='card-meta-row'><input type='checkbox' data-uid='\(uid)'\(selected)><span class='stamp'>\(entry.displayStamp)</span><span class='pin-mark'>\(pinned ? "📍" : "")\(entry.topMarkedAt == nil ? "" : "⬆️")</span></div>\(preview)</article>"
        }.joined()
        let more = visibleEntries.count > pageEntries.count ? "<button class='action' data-action='loadMore'>Load more</button>" : ""
        return cards + more
    }

    private func panelHTML() -> String {
        let dates = (0..<7).compactMap { offset -> String? in
            guard let date = Calendar.current.date(byAdding: .day, value: -offset, to: Date()) else { return nil }
            let key = Self.dateKey(for: date)
            guard entries.contains(where: { $0.dateKey == key }) else { return nil }
            let label = offset == 0 ? "Today" : offset == 1 ? "Yesterday" : String(key.suffix(5)).replacingOccurrences(of: "-", with: ".")
            return "<button class='action filter-button' data-scope='\(key)'>\(label)</button>"
        }.joined()
        return """
        <!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>
        :root{color-scheme:light dark;--panel-bg:#1d1f24;--panel-fg:#f5f6f8;--header-bg:#202329;--border:#3c4049;--control-bg:#15171b;--card-bg:#272a31;--button-bg:#30343d;--muted:#aab0bd;--accent:#7da6ff;--selected-bg:#293b55}
        @media(prefers-color-scheme:light){:root{--panel-bg:#f5f6f8;--panel-fg:#202124;--header-bg:#fff;--border:#d8dbe2;--control-bg:#e5e7eb;--card-bg:#fff;--button-bg:#edf0f5;--muted:#626b79;--accent:#2463eb;--selected-bg:#c8d9fb}}
        *{box-sizing:border-box}html,body{margin:0;width:100%;height:100%;overflow:hidden;background:transparent;color:var(--panel-fg);font:13px -apple-system,BlinkMacSystemFont,sans-serif}
        #shell{display:flex;flex-direction:column;width:100%;height:100%;border-radius:18px;overflow:hidden;background:var(--panel-bg);box-shadow:0 10px 30px rgba(0,0,0,.22)}
        header{padding:14px 16px 12px;background:var(--header-bg)}.top{display:flex;align-items:center;justify-content:space-between;gap:14px}.header-tools{display:flex;gap:7px}h1{margin:0;font-size:14px;font-weight:650}
        input#search{width:100%;margin-top:10px;padding:9px 11px;border:0;border-radius:9px;background:var(--control-bg);color:var(--panel-fg);font-size:13px;outline:none}
        .actions{display:flex;flex-wrap:wrap;gap:8px;margin-top:10px}.action{border:0;border-radius:8px;padding:7px 10px;background:var(--button-bg);color:var(--panel-fg);font-size:12px;cursor:pointer}.action[aria-pressed=true]{background:var(--selected-bg)}
        main{flex:1;min-height:0;overflow:auto;padding:16px 12px;display:flex;flex-direction:column;gap:12px}
        #items{display:grid;grid-template-columns:repeat(auto-fill,minmax(230px,1fr));gap:12px;align-content:start}
        .item{min-width:0;overflow:hidden;border-radius:12px;background:var(--card-bg);padding:10px}.card-meta-row{display:flex;align-items:center;gap:8px;min-height:26px;margin:-10px -10px 9px;padding:6px 10px}.card-meta-row input{width:15px;height:15px;margin:0;accent-color:#3478e5}.stamp{flex:1;text-align:center;color:var(--muted);font-size:10px}.pin-mark{width:18px;text-align:right}
        .image-item .preview{width:100%;height:160px;object-fit:contain;display:block;background:var(--control-bg);border-radius:7px}.text-preview{min-height:70px;max-height:120px;overflow:hidden;white-space:pre-wrap;overflow-wrap:anywhere;font-size:13px;line-height:1.45}
        footer{display:flex;justify-content:space-between;gap:12px;padding:8px 16px;color:var(--muted);background:var(--panel-bg);font-size:11px}
        .danger{color:#dc2626}.item:hover,.item.selected{background:var(--selected-bg)}.empty{padding:40px;text-align:center;color:var(--muted)}
        #preview{display:none;position:fixed;inset:0;z-index:99;background:rgba(0,0,0,.34);align-items:center;justify-content:center;padding:16px}#preview.open{display:flex}#preview pre{max-width:720px;max-height:80vh;overflow:auto;white-space:pre-wrap;overflow-wrap:anywhere;background:var(--card-bg);border:1px solid var(--border);border-radius:12px;padding:16px;color:var(--panel-fg)}#preview img{display:none;max-width:90%;max-height:85%;object-fit:contain;background:var(--card-bg);border-radius:12px;padding:8px}
        #context{display:none;position:fixed;z-index:100;min-width:250px;padding:5px;border:1px solid var(--border);border-radius:8px;background:var(--card-bg);box-shadow:0 8px 28px rgba(0,0,0,.45)}#context button{display:block;width:100%;border:0;border-radius:5px;background:transparent;color:var(--panel-fg);text-align:left;padding:9px 10px;font:13px -apple-system,sans-serif}#context button:hover{background:var(--selected-bg)}
        </style></head><body><div id="shell"><header><div class="top"><h1>Clipboard History</h1><div class="header-tools"><button class="action danger" data-action="clearAll">⚠️ Clear All</button><button class="action" data-action="reloadSoftware">↻ Restart</button></div></div>
        <input id="search" placeholder="Search clipboard history here... Press Enter to search." autocomplete="off" autocorrect="off" autocapitalize="off" spellcheck="false">
        <div class="actions"><button class="action filter-button" data-scope="pinned">📍</button><button class="action filter-button" data-scope="">All</button>\(dates)<span style="width:1px;background:var(--muted);opacity:.5"></span><button class="action filter-button" data-kind="text">Text</button><button class="action filter-button" data-kind="image">Images</button></div></header>
        <main><div id="items">\(cardsHTML())</div></main><footer><span>Tab: next result · Shift+Tab: previous · Arrow keys: navigate · Click: paste · Esc: close</span><span id="count">\(visibleEntries.count) matching items</span></footer></div><div id="preview"><pre></pre><img alt="Clipboard image preview"></div><div id="context"></div>
        <script>
        const bridge=(action,p={})=>{try{window.webkit.messageHandlers.clipboardHistory.postMessage({action,...p})}catch(e){}};
        let query='',kind='all',scope='',selected=[],selectedKinds={};const items=document.getElementById('items'),search=document.getElementById('search'),menu=document.getElementById('context');
        function updateCards(html){items.innerHTML=html;items.querySelectorAll('.item').forEach(x=>x.tabIndex=0);document.getElementById('count').textContent=items.querySelectorAll('.item').length+' matching items'}window.updateCards=updateCards;
        window.showPreview=text=>{const p=document.getElementById('preview');p.querySelector('img').style.display='none';p.querySelector('pre').style.display='block';p.querySelector('pre').textContent=text;p.classList.add('open')};window.showImagePreview=src=>{const p=document.getElementById('preview');p.querySelector('pre').style.display='none';p.querySelector('img').style.display='block';p.querySelector('img').src=src;p.classList.add('open')};
        document.querySelectorAll('[data-scope]').forEach(b=>b.addEventListener('click',()=>{scope=b.dataset.scope;document.querySelectorAll('[data-scope]').forEach(x=>x.setAttribute('aria-pressed',String(x===b)));bridge('scope',{dateKey:scope})}));
        document.querySelectorAll('[data-kind]').forEach(b=>b.addEventListener('click',()=>{kind=b.dataset.kind===kind?'all':b.dataset.kind;document.querySelectorAll('[data-kind]').forEach(x=>x.setAttribute('aria-pressed',String(x.dataset.kind===kind)));bridge('filter',{kind})}));
        search.addEventListener('keydown',e=>{if(e.key==='Enter'){query=search.value.trim();bridge('search',{query})}if(e.key==='Escape'&&search.value){search.value='';query='';bridge('search',{query})}});
        function menuFor(card,x,y){const index=Number(card.dataset.index);const pinned=card.dataset.pinned==='true';const selectedImages=selected.some(id=>selectedKinds[id]==='image');const options=[['preview','👁️ Preview'],['copyHistoryEntry','📋 Copy'],['pin',pinned?'📌 Unpin':'📍 Pin'],...(pinned?[['top','⬆️ Top']]:[]),...(pinned&&card.dataset.topMarked==='true'?[['removeTop','⬇️ Remove from Top']]:[]),['pasteAllFrom','🧴 Paste from Current to First'],...(selected.length?[['pasteSelected','📥 Paste All Selected'],['pasteSelectedOrder','🔢 Paste Selected in Selection Order']]:[]),...(card.dataset.kind==='image'?[['copyPath','📋 Copy Path'],['pastePath','🖼️ Paste Path'],...(selectedImages?[['pasteSelectedPaths','🖼️ Paste All Selected Paths'],['pasteSelectedOrderPaths','🔢 Paste Selected Paths in Order']]:[]),['pasteAllFromPaths','🖼️ Paste Paths from Current to First']]:[])];menu.innerHTML=options.map(([a,l])=>'<button data-context-action="'+a+'">'+l+'</button>').join('');menu.style.display='block';menu.style.left=Math.min(x,innerWidth-270)+'px';menu.style.top=Math.min(y,innerHeight-menu.offsetHeight-8)+'px';menu.dataset.index=String(index);menu.querySelectorAll('button').forEach(b=>b.onclick=()=>{bridge(b.dataset.contextAction,{index,uids:selected});menu.style.display='none'})}
        document.addEventListener('click',e=>{const b=e.target.closest('[data-action]');if(b){if(b.dataset.action==='clearAll'&&!confirm('Delete all clipboard history and pinned items?'))return;bridge(b.dataset.action,{index:Number(b.closest('.item')?.dataset.index||0),uids:selected});return}const cb=e.target.closest('input[type=checkbox]');if(cb){const id=cb.dataset.uid;if(cb.checked){if(!selected.includes(id)){if(selected.length>=99){alert('You can select up to 99 clipboard items');cb.checked=false;return}selected.push(id)}selectedKinds[id]=cb.closest('.item')?.dataset.kind||'text';bridge('selectItem',{uid:id})}else{selected=selected.filter(x=>x!==id);delete selectedKinds[id];bridge('deselectItem',{uid:id})}return}const meta=e.target.closest('.card-meta-row');if(meta){const card=meta.closest('.item');const cb=meta.querySelector('input[type=checkbox]');if(card&&cb){const id=cb.dataset.uid;if(selected.includes(id)){selected=selected.filter(x=>x!==id);delete selectedKinds[id];cb.checked=false;bridge('deselectItem',{uid:id})}else{if(selected.length>=99){alert('You can select up to 99 clipboard items');return}selected.push(id);selectedKinds[id]=card.dataset.kind||'text';cb.checked=true;bridge('selectItem',{uid:id})}return}}const card=e.target.closest('.item');if(card){bridge('paste',{index:Number(card.dataset.index)})}if(!e.target.closest('#context'))menu.style.display='none'});
        document.addEventListener('contextmenu',e=>{const card=e.target.closest('.item');if(!card)return;e.preventDefault();menuFor(card,e.clientX,e.clientY)});
        menu.addEventListener('contextmenu',e=>e.preventDefault());
        document.getElementById('preview').addEventListener('click',e=>{if(e.target.id==='preview')e.currentTarget.classList.remove('open')});
        document.addEventListener('keydown',e=>{
          if(e.key==='Escape'){if(menu.style.display==='block'){menu.style.display='none';return}const p=document.getElementById('preview');if(p.classList.contains('open')){p.classList.remove('open');return}bridge('close');return}
          const cards=[...items.querySelectorAll('.item')];
          if(!cards.length)return;
          const active=document.activeElement;
          const current=cards.indexOf(active?.closest?.('.item'));
          if(e.key==='Tab'){e.preventDefault();const nextIndex=e.shiftKey?(current<=0?cards.length-1:current-1):(current<0||current>=cards.length-1?0:current+1);cards[nextIndex]?.focus();return}
          if(['ArrowDown','ArrowRight','ArrowUp','ArrowLeft'].includes(e.key)&&current>=0){e.preventDefault();const delta=(e.key==='ArrowDown'||e.key==='ArrowRight')?1:-1;cards[Math.max(0,Math.min(cards.length-1,current+delta))]?.focus();return}
          if(e.key==='Enter'&&current>=0&&active?.tagName!=='INPUT'){e.preventDefault();bridge('paste',{index:current})}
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
