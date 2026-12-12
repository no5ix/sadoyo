// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Combine
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Native port of sux-mac's day-partitioned clipboard history.
///
/// The panel is a native AppKit window hosting a SwiftUI view. It used to host
/// a `WKWebView` fed by a generated HTML, CSS, and JavaScript document, and
/// every interaction crossed a script bridge: opening the panel started
/// WebKit's content, networking, and graphics services, and closing it only
/// ordered the window out, so those processes and their memory stayed resident
/// for the rest of the session. The presentation lives in
/// `SuxClipboardHistoryPanelView`, the rules behind it in
/// `SuxClipboardHistoryModel` and `SuxClipboardKeyboardRouter`, and this class
/// keeps what was always its own: the day-partitioned store on disk, the
/// capture subscription, the pasteboard writes, the deliveries to the
/// application being pasted into, and the window and event-monitor lifecycle.
final class SuxClipboardHistoryService: NSObject, ObservableObject, NSWindowDelegate, SuxClipboardHistoryActions {
    static let shared = SuxClipboardHistoryService()

    @Published private(set) var itemCount = 0
    @Published private(set) var pinnedCount = 0

    /// The stored entry, named as the panel and the tests know it.
    typealias Entry = SuxClipboardHistoryEntry

    private let fileManager = FileManager.default
    private let pasteboard = NSPasteboard.general
    private let retentionDays = 7
    private let thumbnailDimension = 112
    private let maximumImageDimension = 32_768
    /// How long a batch paste waits after one paste event before it rewrites
    /// the pasteboard for the next item. Long enough for the target app to read
    /// the pasteboard it was handed, short enough that a batch reads as one
    /// fast sequence: a batch of ten lands in about two seconds.
    private let pasteStepDelay: TimeInterval = 0.2
    /// The gap between an image's own paste and the newline pasted after it.
    private let pasteNewlineDelay: TimeInterval = 0.08
    private var captureSubscription: AnyCancellable?
    private var lastText = ""
    private var entries: [Entry] = []
    private var pins: [Entry] = []
    private var targetApplication: NSRunningApplication?
    private var panel: NSPanel?
    private var hostingController: NSHostingController<SuxClipboardHistoryPanelView>?
    private let model = SuxClipboardHistoryViewModel()
    private var outsideClickMonitor: Any?
    private var localClickMonitor: Any?
    private var keyMonitor: Any?
    private var closeWorkItem: DispatchWorkItem?
    /// The reveal order of the panel's window, and the opening it belongs to.
    private var panelReveal = SuxClipboardPanelReveal()
    /// How long a committed surface may stay unacknowledged before the window is
    /// raised anyway, so a panel whose commit never answers is never invisible.
    private static let panelSurfaceFallbackDelay: TimeInterval = 0.2
    /// The window's own raise, kept shorter than the shell's enter fade.
    private static let panelSurfaceRaiseDuration: TimeInterval = 0.12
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
        model.actions = self
        model.beep = { NSSound.beep() }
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
        // A paste whose keystroke has not been posted yet is a live handoff, and
        // its keystroke belongs to the application it was aimed at. Opening the
        // panel voids it, so a late Cmd+V cannot arrive in the panel that is
        // about to open and type a `v` into the search box.
        pasteGeneration += 1
        rememberPasteTarget()
        cleanupExpiredDays()
        startCapture()
        createPanelIfNeeded()
        guard let panel, let hostingController else { return }
        // Order the window in hidden, not half drawn. The window is clear and
        // carries its own shadow, so every frame the window server commits
        // before the SwiftUI shell has drawn is a small transparent window with
        // a shadow - the flash of the first opening, worst when the pointer is
        // already inside the frame the panel is about to take.
        // `commitPanelSurface` raises the window once its surface is committed.
        panel.alphaValue = 0
        positionPanel(panel)
        // Every opening is a fresh look at the whole list: no filter, no
        // search, no selection, the caret in the search box, the list at its
        // top. The view model owns that reset, so no stale state survives a
        // window that is ordered out rather than destroyed.
        model.present(entries: entries, pins: pins)
        let revealToken = panelReveal.begin()
        hostingController.view.layoutSubtreeIfNeeded()
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.orderFrontRegardless()
        panel.makeKey()
        installDismissMonitors(for: panel)
        focusSearchField()
        commitPanelSurface(panel, token: revealToken)
    }

    /// Lay the panel out, then raise its window once the hosting view has
    /// committed a drawn surface.
    ///
    /// The `alphaValue = 0` / `alphaValue = 1` pair used to sit on both sides of
    /// `orderFrontRegardless` in this one turn of the run loop. AppKit coalesces
    /// them into a single transaction, the window server only ever sees alpha 1,
    /// and the frames the shell has not drawn yet go out anyway: a clear window
    /// with its shadow, for as long as the shell takes to fade in. The
    /// transaction's completion block runs after the commit that draws the
    /// hosting view has reached the window server, so the raise starts behind
    /// the first complete frame. The fallback covers a commit that never
    /// answers - a display going away, a Space that stays hidden - because a
    /// panel nobody raises is a panel that never appears.
    private func commitPanelSurface(_ panel: NSPanel, token: SuxClipboardPanelReveal.Token) {
        hostingController?.view.layoutSubtreeIfNeeded()
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak panel] in
            // The commit's own turn draws the shell's first frame; the raise
            // belongs to the turn after it.
            DispatchQueue.main.async { self?.raisePanel(panel, token: token) }
        }
        panel.displayIfNeeded()
        CATransaction.commit()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.panelSurfaceFallbackDelay) { [weak self, weak panel] in
            self?.raisePanel(panel, token: token)
        }
    }

    /// Raise one opening's window, once, and only while that opening is the
    /// current one. A commit or a fallback answering an opening that has closed
    /// or been replaced by a newer opening does nothing.
    private func raisePanel(_ panel: NSPanel?, token: SuxClipboardPanelReveal.Token) {
        guard panelReveal.claim(token), let panel, panel.isVisible else { return }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            panel.alphaValue = 1
            return
        }
        // A fade is not motion, and Reduce Motion is already served by the
        // direct path above: this only hides the frames the shell has not drawn.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.panelSurfaceRaiseDuration
            context.allowsImplicitAnimation = true
            panel.animator().alphaValue = 1
        }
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

    // MARK: - Panel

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
        // The shell fills the window, so the panel's shadow is the window's own:
        // the window server draws it from the shell's rounded alpha shape and it
        // follows the entry and exit animation. A SwiftUI `.shadow` on the shell
        // has no room to draw, because it is clipped at the window edge.
        panel.hasShadow = true
        let host = NSHostingController(rootView: SuxClipboardHistoryPanelView(model: model))
        // The window owns the size; the SwiftUI tree fills it.
        host.sizingOptions = []
        panel.contentViewController = host
        panel.delegate = self
        self.panel = panel
        self.hostingController = host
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
        installKeyMonitor(for: panel)
    }

    /// The panel's own keys: Tab and Shift+Tab walk search, chips, and cards,
    /// the arrows move inside a region, Space pastes the card under the caret,
    /// Return is left to the search box as its own commit, and Escape peels off
    /// the menu, the preview, the search, then the panel. Everything else
    /// reaches the focused control, so typing, selection, ⌘C, ⌘V, and an input
    /// method's candidates stay theirs.
    private func installKeyMonitor(for panel: NSPanel) {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak panel] event in
            guard let self, let panel, panel.isVisible, event.window === panel else { return event }
            if let textView = panel.firstResponder as? NSTextView,
               ClipboardHistoryFocus.textViewOwnsKeys(isComposing: textView.hasMarkedText(),
                                                     isFieldEditor: textView.isFieldEditor,
                                                     isEditable: textView.isEditable) {
                return event
            }
            guard let key = Self.routedKey(for: event) else { return event }
            return self.model.handle(key) ? nil : event
        }
    }

    private static func routedKey(for event: NSEvent) -> SuxClipboardKey? {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control])
        guard modifiers.isEmpty else { return nil }
        let shift = event.modifierFlags.contains(.shift)
        switch Int(event.keyCode) {
        case kVK_Tab: return .tab(forward: !shift)
        case kVK_Escape: return .escape
        case kVK_LeftArrow: return .arrow(.left)
        case kVK_RightArrow: return .arrow(.right)
        case kVK_DownArrow: return .arrow(.down)
        case kVK_UpArrow: return .arrow(.up)
        case kVK_Space: return .activate
        // `Return` is the search box's keystroke and never the grid's, so the
        // keystroke is left to the field and its own commit wherever the caret
        // sits: Enter confirms the query that was typed, and Enter on a card
        // cannot paste it. The router turns it into a chip press on a chip.
        case kVK_Return, kVK_ANSI_KeypadEnter: return .searchReturn
        default: return nil
        }
    }

    private func removeDismissMonitors() {
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor); self.localClickMonitor = nil }
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor); self.outsideClickMonitor = nil }
        removeKeyMonitor()
    }

    private func removeKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor); self.keyMonitor = nil }
    }

    /// Puts the caret in the panel's search box.
    ///
    /// A SwiftUI focus change only takes on a window that is key, so the
    /// responder is claimed first, as the web view needed it before a DOM
    /// `focus()` did.
    private func focusSearchField() {
        guard let panel, let hostingController, panel.isVisible else { return }
        if panel.firstResponder !== hostingController.view {
            panel.makeFirstResponder(hostingController.view)
        }
        model.requestSearchFocus()
    }

    private func closePanel(animated: Bool = true) {
        // A surface commit or a fallback scheduled for the opening that is
        // closing must not raise a panel on its way out.
        panelReveal.cancel()
        // A raise that is still in flight is not part of a leave: bring the
        // window back to full alpha so leaving is the shell's own fade, not a
        // second fade of a half-raised window.
        if let panel, panel.alphaValue < 1 { panel.alphaValue = 1 }
        removeDismissMonitors()
        targetApplication = nil
        model.resetForClose()
        panelDragOffset = nil
        guard let panel, panel.isVisible else { return }
        closeWorkItem?.cancel()
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              hostingController != nil else {
            panel.orderOut(nil)
            panel.alphaValue = 1
            closeWorkItem = nil
            return
        }
        model.beginLeave()
        let work = DispatchWorkItem { [weak self] in
            self?.panel?.orderOut(nil)
            self?.panel?.alphaValue = 1
            self?.closeWorkItem = nil
        }
        closeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14, execute: work)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        // Covers openings where the panel turns key a beat after it is ordered
        // front, and re-openings over another app.
        focusSearchField()
    }

    func windowWillClose(_ notification: Notification) { closePanel(animated: false) }

    // MARK: - Presentation commands

    /// The panel's state is republished from the store after every change, so
    /// a copy captured while the panel is open appears in the grid at once.
    private func publishState() {
        model.replaceData(entries: entries, pins: pins)
    }

    func suxClipboardHistory(_ model: SuxClipboardHistoryViewModel, didSend command: SuxClipboardHistoryCommand) {
        switch command {
        case .paste(let list, _, let pathsOnly):
            paste(list, pathsOnly: pathsOnly)
        case .pasteRange(let list, let pathsOnly):
            paste(list, pathsOnly: pathsOnly)
        case .copy(let entry):
            copy(entry)
        case .copyPath(let entry):
            guard let path = imagePathForPathPaste(entry) else { return }
            guard setPasteboardText(path) else { NSSound.beep(); return }
        case .pastePath(let entry):
            pastePath(entry)
        case .togglePin(let entry):
            togglePin(entry)
        case .markTop(let entry, let marked):
            markTop(entry, marked: marked)
        case .clearAll:
            clearAll()
        case .close:
            closePanel()
        case .restart:
            restartWithAlert()
        }
    }

    private func pastePath(_ entry: Entry) {
        guard let path = imagePathForPathPaste(entry) else { return }
        guard setPasteboardText(path) else { NSSound.beep(); return }
        guard let target = targetApplication, !target.isTerminated else { return }
        guard AXIsProcessTrusted() else { Permissions.shared.requestAccessibility(); return }
        closePanel()
        activatePasteTarget(target)
        pasteGeneration += 1
        let generation = pasteGeneration
        pasteToTarget(target, generation: generation) { [weak self] in
            self?.deliverPaste(to: target, generation: generation) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                    guard let self, self.pasteGeneration == generation, let newest = self.entries.first else { return }
                    _ = self.setPasteboard(newest)
                }
            }
        }
    }

    private func restartWithAlert() {
        let alert = NSAlert()
        alert.messageText = "Restart Sadoyo?"
        alert.informativeText = "The app will close and reopen to reload its configuration."
        alert.addButton(withTitle: "Restart")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { FeatureRuntime.shared.relaunchApp() }
    }

    // MARK: - Capture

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
        append(Entry(id: UUID().uuidString, type: Entry.textKind, timestamp: Date(), content: text))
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
            append(Entry(id: UUID().uuidString, type: Entry.imageKind, timestamp: timestamp,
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
        lastText = entries.first?.type == Entry.textKind ? (entries.first?.content ?? "") : ""
        updateCounts()
        if panel?.isVisible == true { publishState() }
    }

    // MARK: - Store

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
            lastText = entries.first?.type == Entry.textKind ? (entries.first?.content ?? "") : ""
            if let data = try? Data(contentsOf: pinnedIndexURL),
               let decoded = try? JSONDecoder.sux.decode([Entry].self, from: data) {
                pins = decoded.sorted(by: Self.pinSort)
            }
            if entries.isEmpty && pins.isEmpty { importLegacyHistoryIfNeeded() }
            cleanupExpiredDays()
            updateCounts()
            publishState()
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
                    if type == Entry.textKind, let text = record["content"] as? String {
                        imported.append(Entry(id: id, type: type, timestamp: timestamp, content: text))
                    } else if type == Entry.imageKind, let sourcePath = record["imagePath"] as? String {
                        let imagePath = copyAsset(sourcePath, directory: dayURL(dateKey).appendingPathComponent("images", isDirectory: true),
                                                  name: id, fallbackExtension: "png")
                        guard let imagePath else { continue }
                        let thumbnailPath = copyAsset(record["thumbnailPath"] as? String,
                                                       directory: dayURL(dateKey).appendingPathComponent("images", isDirectory: true),
                                                       name: id + "-thumbnail", fallbackExtension: "jpg")
                        importedImagePaths[id] = imagePath
                        imported.append(Entry(id: id, type: type, timestamp: timestamp,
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
                if type == Entry.textKind {
                    var text = record["content"] as? String
                    if text == nil, let contentPath = record["contentPath"] as? String {
                        text = try? String(contentsOfFile: contentPath, encoding: .utf8)
                    }
                    guard let text else { continue }
                    pins.append(Entry(id: id, type: type, timestamp: timestamp, content: text,
                                      sourceID: sourceID, pinnedAt: Date(timeIntervalSince1970: pinnedAt ?? seconds),
                                      topMarkedAt: topDate))
                } else if type == Entry.imageKind, let sourcePath = record["imagePath"] as? String {
                    let imagePath = copyAsset(sourcePath, directory: pinnedURL.appendingPathComponent("images", isDirectory: true),
                                              name: id, fallbackExtension: "png")
                    guard let imagePath else { continue }
                    let thumbnailPath = copyAsset(record["thumbnailPath"] as? String,
                                                   directory: pinnedURL.appendingPathComponent("thumbnails", isDirectory: true),
                                                   name: id, fallbackExtension: "jpg")
                    let originalPath = record["sourcePath"] as? String
                    let resolvedSource = originalPath.flatMap { fileManager.fileExists(atPath: $0) ? $0 : nil }
                        ?? sourceID.flatMap { importedImagePaths[$0] }
                    pins.append(Entry(id: id, type: type, timestamp: timestamp,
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
        lastText = entries.first?.type == Entry.textKind ? (entries.first?.content ?? "") : ""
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
        lastText = entries.first?.type == Entry.textKind ? (entries.first?.content ?? "") : ""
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
        SuxClipboardHistoryFilter.pinSort(lhs, rhs)
    }

    // MARK: - Mutations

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
            if entry.type == Entry.imageKind, let path = entry.imagePath {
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
        publishState()
    }

    private func markTop(_ entry: Entry, marked: Bool) {
        guard let index = pins.firstIndex(where: { $0.id == entry.id }) else { return }
        pins[index].topMarkedAt = marked ? Date() : nil
        persistPins()
        publishState()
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
        model.clearSelection()
        updateCounts()
        publishState()
    }

    // MARK: - Pasteboard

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
        if pathsOnly, entry.type == Entry.imageKind {
            guard let path = imagePathForPathPaste(entry) else { return false }
            return setPasteboardText(path + (appendNewline ? "\n" : ""))
        }
        if entry.type == Entry.textKind, let text = entry.content {
            return setPasteboardText(text + (appendNewline ? "\n" : ""))
        }
        pasteboard.clearContents()
        ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
        if entry.type == Entry.imageKind, let path = entry.imagePath,
           let image = NSImage(contentsOfFile: path) {
            let result = pasteboard.writeObjects([image])
            ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
            return result
        }
        return false
    }

    /// Posts Cmd+V to the target process rather than at the HID event tap.
    ///
    /// `postToPid` is addressed: the keystroke enters the target's own event
    /// queue and AppKit resolves the menu's Cmd+V equivalent there, so the
    /// window server never decides which window's keyboard focus receives it.
    /// A panel that has not finished ordering out is therefore out of the path,
    /// as on the primary route. The unaddressed tap stays for a target with no
    /// pid to address.
    private func postPasteShortcut(to pid: pid_t) {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else { return }
        down.flags = CGEventFlags.maskCommand
        up.flags = CGEventFlags.maskCommand
        if pid > 0 {
            down.postToPid(pid)
            up.postToPid(pid)
        } else {
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }

    /// Brings the paste target forward as strongly as the target allows.
    ///
    /// An accessory app asking another app to come forward is refused by the
    /// cooperative `activate(from:)` more often than by the plain activation,
    /// and by both more often than by the Accessibility frontmost write, so all
    /// three are tried. The write is off the main thread: it reads and writes
    /// the target, and a busy target can use the whole messaging bound.
    private func activatePasteTarget(_ target: NSRunningApplication) {
        if !target.activate(from: NSRunningApplication.current, options: []) {
            target.activate(options: [])
        }
        guard AXIsProcessTrusted() else { return }
        let pid = target.processIdentifier
        DispatchQueue.global(qos: .userInitiated).async {
            let application = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(application, 0.2)
            AXUIElementSetAttributeValue(application, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        }
    }

    /// Hands one payload to the target by exactly one route.
    ///
    /// The target's own Paste command is pressed first (`ClipboardPasteCommand`):
    /// it is addressed to the target by pid, AppKit dispatches it to the
    /// target's current first responder, and it lands whether or not the target
    /// has finished taking keyboard focus back from the panel. The addressed
    /// keystroke is the fallback for an app whose menu bar exposes no enabled
    /// Cmd+V item, and the two routes are never both taken, so one click never
    /// pastes twice.
    ///
    /// `completion` runs on the main thread after the attempt, and once, so a
    /// multi-item batch writes its next payload only after the target has been
    /// given this one.
    private func deliverPaste(to target: NSRunningApplication,
                              generation: Int,
                              completion: @escaping () -> Void) {
        guard pasteGeneration == generation, !target.isTerminated else { return }
        let pid = target.processIdentifier
        ClipboardPasteCommand.press(pid: pid) { [weak self] outcome in
            guard let self, self.pasteGeneration == generation, !target.isTerminated else { return }
            if outcome != .pressed { self.postPasteShortcut(to: pid) }
            completion()
        }
    }

    /// Runs `deliver` when the target application can take the paste, following
    /// `SuxClipboardPasteHandoff`.
    ///
    /// The target's frontmost status is the condition that matters: the paste
    /// must go to the application the person is working in. The panel's own
    /// window state is polled alongside it so the panel is off the screen before
    /// its paste lands, and so the fallback keystroke follows the panel's own
    /// close. Both are polled, and the handoff stops waiting at the rule's
    /// timeout and delivers anyway, so a paste is never lost to a target that
    /// never reports itself ready.
    private func pasteToTarget(_ target: NSRunningApplication,
                               generation: Int,
                               _ deliver: @escaping () -> Void) {
        pasteHandoffStep(target: target, generation: generation, started: Date(), deliver: deliver)
    }

    private func pasteHandoffStep(target: NSRunningApplication,
                                  generation: Int,
                                  started: Date,
                                  deliver: @escaping () -> Void) {
        guard generation == pasteGeneration else { return }
        let panelHoldsFocus = panel?.isVisible == true || panel?.isKeyWindow == true
        let frontmost = NSWorkspace.shared.frontmostApplication
        let targetIsFrontmost = frontmost?.processIdentifier == target.processIdentifier
            || target.isActive
        switch SuxClipboardPasteHandoff.step(panelHoldsFocus: panelHoldsFocus,
                                             targetIsFrontmost: targetIsFrontmost,
                                             elapsed: Date().timeIntervalSince(started)) {
        case .wait:
            DispatchQueue.main.asyncAfter(
                deadline: .now() + SuxClipboardPasteHandoff.pollInterval) { [weak self] in
                self?.pasteHandoffStep(target: target, generation: generation,
                                       started: started, deliver: deliver)
            }
        case .post, .postAfterTimeout:
            // `deliver` is a delivery, not a bare keystroke: see `deliverPaste`.
            DispatchQueue.main.asyncAfter(
                deadline: .now() + SuxClipboardPasteHandoff.settleDelay) { [weak self] in
                guard let self, self.pasteGeneration == generation else { return }
                deliver()
            }
        }
    }

    private func paste(_ list: [Entry], pathsOnly: Bool = false) {
        guard !list.isEmpty, let first = list.first else { return }
        // Match sux-mac's all-or-nothing validation for path batches: do not
        // start pasting a range and discover halfway through that an image path
        // has disappeared or a text entry has no payload.
        if pathsOnly {
            let valid = list.allSatisfy { entry in
                if entry.type == Entry.textKind { return entry.content != nil }
                if entry.type == Entry.imageKind { return imagePathForPathPaste(entry) != nil }
                return false
            }
            guard valid else { NSSound.beep(); return }
        }
        pasteGeneration += 1
        let generation = pasteGeneration
        let target = targetApplication
        model.clearSelection()
        closePanel()

        // A text batch has one unambiguous result: the entries in the requested
        // order, separated by the same newlines the multi-step path inserts.
        // Paste it once instead of racing several pasteboard rewrites and
        // synthetic Cmd+V events (the first item could otherwise be repeated
        // by a target that had not observed the intermediate clipboard change).
        if !pathsOnly, let combined = SuxClipboardHistoryPastePlan.textBatch(list) {
            let batch = Entry(id: UUID().uuidString, type: Entry.textKind, timestamp: Date(), content: combined)
            guard setPasteboard(batch) else { NSSound.beep(); return }
            guard let target, !target.isTerminated else { return }
            guard AXIsProcessTrusted() else { Permissions.shared.requestAccessibility(); return }
            activatePasteTarget(target)
            pasteToTarget(target, generation: generation) { [weak self] in
                self?.deliverPaste(to: target, generation: generation) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                        guard let self, self.pasteGeneration == generation, let newest = self.entries.first else { return }
                        _ = self.setPasteboard(newest)
                    }
                }
            }
            return
        }

        // Do not pre-write the first item here. pasteStep owns each item write
        // immediately before its one delivery, and the handoff puts that first
        // delivery behind the panel's own close.
        guard let target, !target.isTerminated else {
            guard setPasteboard(first, pathsOnly: pathsOnly) else { NSSound.beep(); return }
            return
        }
        guard AXIsProcessTrusted() else {
            _ = setPasteboard(first, pathsOnly: pathsOnly)
            Permissions.shared.requestAccessibility()
            return
        }
        activatePasteTarget(target)
        pasteToTarget(target, generation: generation) { [weak self] in
            guard let self, self.pasteGeneration == generation else { return }
            self.pasteStep(list, index: 0, target: target, generation: generation, pathsOnly: pathsOnly)
        }
    }

    private func pasteStep(_ list: [Entry], index: Int, target: NSRunningApplication,
                           generation: Int, pathsOnly: Bool) {
        guard generation == pasteGeneration, index < list.count else {
            if let newest = entries.first { _ = setPasteboard(newest) }
            return
        }
        let entry = list[index]
        // Text and path payloads carry a trailing newline so the *next* item
        // lands on its own line. The final item must not: the panel should
        // never simulate a Return keypress in the target after the last paste.
        let isLast = index == list.count - 1
        let appendNewline = !isLast && (entry.type == Entry.textKind || pathsOnly)
        guard setPasteboard(entry, pathsOnly: pathsOnly, appendNewline: appendNewline) else {
            pasteStep(list, index: index + 1, target: target, generation: generation, pathsOnly: pathsOnly)
            return
        }
        // Deliver first, advance second: the target reads the payload at the
        // moment it is pasted, so the next item's write must not overtake a
        // target that has not taken this one yet.
        deliverPaste(to: target, generation: generation) { [weak self] in
            guard let self, self.pasteGeneration == generation else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + self.pasteStepDelay) { [weak self] in
                guard let self, self.pasteGeneration == generation else { return }
                let advance = {
                    self.pasteStep(list, index: index + 1, target: target,
                                   generation: generation, pathsOnly: pathsOnly)
                }
                // The separate newline after an image only separates it from the
                // next item; the last image pastes with no trailing newline.
                guard !isLast, entry.type == Entry.imageKind, !pathsOnly else {
                    advance()
                    return
                }
                guard self.setPasteboardText("\n") else {
                    advance()
                    return
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + self.pasteNewlineDelay) { [weak self] in
                    guard let self, self.pasteGeneration == generation else { return }
                    self.deliverPaste(to: target, generation: generation, completion: advance)
                }
            }
        }
    }

    private func copy(_ entry: Entry) {
        guard setPasteboard(entry) else { NSSound.beep(); return }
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
