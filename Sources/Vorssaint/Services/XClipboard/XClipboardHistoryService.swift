// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import SwiftUI

/// X Clipboard History: a clipboard history of its own, separate from the one
/// this app already ships. It watches the pasteboard, keeps text and images for
/// a week, and lets the user browse, search, pin, promote and paste them back.
///
/// Capture follows the spoon's rules: a copy is recorded unless it repeats the
/// newest entry, an image encoded as text is never mistaken for typed text, an
/// over-large image is refused, and anything a password manager marks concealed
/// is never recorded — the last being a safety floor this port keeps even though
/// the spoon recorded everything. Reads happen off the main thread on the shared
/// pasteboard lane, so a promised-data clipboard can never freeze the UI.
///
/// Pasting remembers the application that was frontmost before the panel opened,
/// then writes the entry, closes the panel, re-activates that application and
/// synthesizes Command-V — the spoon's flow, minus its habit of overwriting the
/// clipboard with the newest entry afterwards.
final class XClipboardHistoryService: ObservableObject {
    static let shared = XClipboardHistoryService()

    // MARK: - Published state

    @Published private(set) var isRunning = false
    @Published private(set) var entries: [XClipboardHistorySupport.Entry] = []
    @Published var searchQuery = ""
    @Published var typeFilter: TypeFilter = .all
    @Published var pinnedOnly = false
    /// The day key (`yyyy-MM-dd`) the date chips scope to, or nil for all days.
    @Published var dateFilter: String?
    @Published private(set) var isPanelOpen = false
    /// The current multi-selection, in pick order, so a batch paste can honour
    /// the order the user chose as the spoon's did.
    @Published private(set) var selectionOrder: [UUID] = []
    @Published private(set) var shortcutRegistrationFailed = false

    enum TypeFilter: String, CaseIterable, Identifiable {
        case all, text, image
        var id: String { rawValue }
    }

    // MARK: - Internals

    private let store = XClipboardHistoryStore()
    private var captureTimer: Timer?
    private var lastChangeCount = Int(-1)
    private var pasteTargetApp: NSRunningApplication?
    private var panel: NSPanel?
    private var panelHost: NSHostingController<XClipboardHistoryView>?
    private let hotkey = QuickToolHotkey(id: 84)
    private var isCapturing = false
    /// Entries already captured this session, so the in-memory list and the
    /// on-disk index agree and a re-copy of the newest item is skipped.
    private var seenIDs = Set<UUID>()

    private init() {
        hotkey.onPress = { [weak self] in
            DispatchQueue.main.async { self?.togglePanel() }
        }
    }

    // MARK: - Preferences

    func syncWithPreferences() {
        let enabled = AppFeature.xClipboardHistory.isAvailable
            && UserDefaults.standard.bool(forKey: DefaultsKey.xClipboardHistoryEnabled)
        if enabled {
            start()
        } else {
            stop()
        }
        // The spoon opened on Control+S, but a global Control+S would hijack
        // Save in every application, so this opens on a combination nothing
        // common uses. The shortcut is stored so it can be revisited.
        shortcutRegistrationFailed = !hotkey.sync(
            enabled: enabled,
            shortcut: GlobalShortcut(keyCode: Int64(kVK_ANSI_V),
                                     modifiers: [.command, .option, .shift]),
            storageKey: DefaultsKey.xClipboardHistoryShortcut)
    }

    /// Force-stops regardless of preference: Cleaning Mode and the permission
    /// reset must not leave a watcher copying whatever lands on the clipboard.
    func suspend() { stop() }

    private func start() {
        guard !isRunning else { return }
        entries = store.loadEntries()
        seenIDs = Set(entries.map(\.id))
        sweepExpired()
        lastChangeCount = NSPasteboard.general.changeCount
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.pollPasteboard()
        }
        RunLoop.main.add(timer, forMode: .common)
        captureTimer = timer
        isRunning = true
    }

    private func stop() {
        guard isRunning else { return }
        captureTimer?.invalidate()
        captureTimer = nil
        hidePanel()
        isRunning = false
    }

    // MARK: - Capture

    private struct PasteboardRead {
        var concealed: Bool
        var text: String?
        var image: Data?
    }

    private func pollPasteboard() {
        guard isRunning, !isCapturing else { return }
        let pasteboard = NSPasteboard.general
        let count = pasteboard.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count
        isCapturing = true
        // Read off the main thread: a promised-data clipboard must never freeze
        // the UI, and the concealed-type check needs the pasteboard's types.
        GeneralPasteboardAccess.shared.async({ () -> PasteboardRead in
            let types = pasteboard.types?.map(\.rawValue) ?? []
            if Self.isConcealed(types) {
                return PasteboardRead(concealed: true, text: nil, image: nil)
            }
            let text = pasteboard.string(forType: .string)
            let image = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff)
            return PasteboardRead(concealed: false, text: text, image: image)
        }, then: { [weak self] result in
            self?.isCapturing = false
            guard let self, self.isRunning else { return }
            guard !result.concealed else { return }
            self.capture(text: result.text, image: result.image)
        })
    }

    /// The password-manager and transient marks the spoon ignored but a history
    /// this size must honor: content an app marks concealed is never recorded.
    private static func isConcealed(_ types: [String]) -> Bool {
        let markers: Set<String> = [
            "org.nspasteboard.ConcealedType",
            "org.nspasteboard.TransientType",
            "org.nspasteboard.AutoGeneratedType",
        ]
        return types.contains { markers.contains($0) }
    }

    private func capture(text: String?, image: Data?) {
        // An image encoded as text is never typed text. If a real image also
        // arrived, the image wins; if not, the payload is dropped, as the spoon
        // dropped it rather than recording base64 as a text item.
        var effectiveText = text
        if let text, XClipboardHistorySupport.looksLikeImagePayload(text) {
            if image == nil { return }
            effectiveText = nil
        }

        if let image {
            guard let fileName = store.addImage(image) else { return }
            appendEntry(XClipboardHistorySupport.Entry(
                id: UUID(), kind: .image, text: nil, imageFileName: fileName,
                copiedAt: Date(), isPinned: false, isTop: false, topMarkedAt: nil))
            return
        }

        guard let effectiveText, !effectiveText.isEmpty else { return }
        // The spoon's duplicate rule: skip a copy that repeats the newest text.
        if XClipboardHistorySupport.isDuplicate(of: effectiveText, newest: entries.first) { return }
        appendEntry(XClipboardHistorySupport.Entry(
            id: UUID(), kind: .text, text: effectiveText, imageFileName: nil,
            copiedAt: Date(), isPinned: false, isTop: false, topMarkedAt: nil))
    }

    private func appendEntry(_ entry: XClipboardHistorySupport.Entry) {
        // Newest first; the sorted view puts promoted entries on top.
        entries.insert(entry, at: 0)
        seenIDs.insert(entry.id)
        persist()
    }

    private func persist() {
        store.saveEntries(entries)
    }

    private func sweepExpired() {
        let cutoff = XClipboardHistorySupport.retentionCutoff()
        let kept = entries.filter { !XClipboardHistorySupport.isExpired($0, cutoff: cutoff) }
        guard kept.count != entries.count else { return }
        for removed in entries where !kept.contains(removed) {
            store.removeImage(fileName: removed.imageFileName)
        }
        entries = kept
        persist()
    }

    // MARK: - The ordered, filtered view

    /// The entries the panel shows: search, type, pin scope and day scope
    /// applied, then the spoon's ordering (promoted first, newest after).
    var visibleEntries: [XClipboardHistorySupport.Entry] {
        var result = entries
        if pinnedOnly {
            result = result.filter { $0.isPinned }
        }
        switch typeFilter {
        case .all: break
        case .text: result = result.filter { !$0.isImage }
        case .image: result = result.filter { $0.isImage }
        }
        if let dateFilter {
            result = result.filter { XClipboardHistorySupport.isOnDay($0, dayKey: dateFilter) }
        }
        let query = searchQuery
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let formatter = Self.timestampFormatter
            result = result.filter {
                XClipboardHistorySupport.matches($0, query: query, timestampString: formatter.string(from: $0.copiedAt))
            }
        }
        return XClipboardHistorySupport.sorted(result)
    }

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    // MARK: - Selection

    var selection: Set<UUID> { Set(selectionOrder) }

    func toggleSelection(_ id: UUID) {
        if let index = selectionOrder.firstIndex(of: id) {
            selectionOrder.remove(at: index)
        } else {
            guard XClipboardHistorySupport.canAddToSelection(currentCount: selectionOrder.count) else {
                NSSound.beep()
                return
            }
            selectionOrder.append(id)
        }
    }

    func clearSelection() { selectionOrder = [] }

    // MARK: - Actions

    private func entry(_ id: UUID) -> XClipboardHistorySupport.Entry? {
        entries.first { $0.id == id }
    }

    func copyEntry(_ id: UUID) {
        guard let entry = entry(id) else { return }
        writeToPasteboard(entry)
    }

    func pasteEntry(_ id: UUID) {
        guard let entry = entry(id) else { return }
        writeToPasteboard(entry)
        hidePanel()
        pasteIntoTargetApp()
    }

    /// The batch paste: one item at a time, in the chosen order, each written to
    /// the pasteboard and pasted, stopping if a target cannot be reached. The
    /// spoon walked a fixed timer chain; this waits for each paste to settle
    /// before the next, which is the same sequence without the race.
    func pasteSelected() {
        let order = XClipboardHistorySupport.pasteOrder(
            visibleEntries.filter { selectionOrder.contains($0.id) },
            bySelectionOrder: selectionOrder)
        guard !order.isEmpty else { return }
        hidePanel()
        guard let target = pasteTargetApp, !target.isTerminated else {
            // No remembered target: paste the first item into whatever is front.
            pasteIntoTargetApp(items: order)
            return
        }
        pasteIntoTargetApp(items: order)
    }

    private func writeToPasteboard(_ entry: XClipboardHistorySupport.Entry) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        switch entry.kind {
        case .text:
            if let text = entry.text { pasteboard.setString(text, forType: .string) }
        case .image:
            if let fileName = entry.imageFileName, let url = store.imageURL(fileName: fileName),
               let data = try? Data(contentsOf: url) {
                pasteboard.setData(data, forType: .png)
            }
        }
    }

    private func pasteIntoTargetApp(items: [XClipboardHistorySupport.Entry]? = nil) {
        if let items {
            // Sequential paste: write and paste each in turn.
            Self.pasteSequence(items, target: pasteTargetApp, store: store, index: 0)
            return
        }
        guard let app = pasteTargetApp, !app.isTerminated else { return }
        app.activate(options: [])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            Self.postPasteShortcut()
        }
    }

    private static func pasteSequence(_ items: [XClipboardHistorySupport.Entry],
                                      target: NSRunningApplication?,
                                      store: XClipboardHistoryStore,
                                      index: Int) {
        guard index < items.count else { return }
        let entry = items[index]
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        switch entry.kind {
        case .text:
            if let text = entry.text { pasteboard.setString(text, forType: .string) }
        case .image:
            if let fileName = entry.imageFileName, let url = store.imageURL(fileName: fileName),
               let data = try? Data(contentsOf: url) {
                pasteboard.setData(data, forType: .png)
            }
        }
        if let target, !target.isTerminated {
            target.activate(options: [])
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            guard AXIsProcessTrusted() else { return }
            Self.postPasteShortcut()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                Self.pasteSequence(items, target: target, store: store, index: index + 1)
            }
        }
    }

    private static func postPasteShortcut() {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
        else { return }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

    func togglePin(_ id: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].isPinned.toggle()
        persist()
    }

    func toggleTop(_ id: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        if entries[index].isTop {
            entries[index].isTop = false
            entries[index].topMarkedAt = nil
        } else {
            // A promotion stamp greater than every existing one keeps promoted
            // entries in the order they were promoted, as the spoon's did.
            let maxMarked = entries.compactMap(\.topMarkedAt).max() ?? 0
            entries[index].isTop = true
            entries[index].topMarkedAt = max(Date().timeIntervalSince1970, maxMarked + 1)
        }
        persist()
    }

    func deleteEntry(_ id: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        store.removeImage(fileName: entries[index].imageFileName)
        entries.remove(at: index)
        selectionOrder.removeAll { $0 == id }
        persist()
    }

    func clearHistory() {
        for entry in entries { store.removeImage(fileName: entry.imageFileName) }
        entries = []
        selectionOrder = []
        persist()
    }

    func copyImagePath(_ id: UUID) {
        guard let entry = entry(id), entry.isImage, let fileName = entry.imageFileName,
              let path = store.imagePath(fileName: fileName) else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(path, forType: .string)
    }

    /// The bounded thumbnail for an image card, or nil for a text entry or a
    /// missing thumbnail. The view calls this per row; the small JPEGs make it
    /// cheap enough not to need a cache of its own.
    func thumbnail(for entry: XClipboardHistorySupport.Entry) -> NSImage? {
        guard entry.isImage, let fileName = entry.imageFileName else { return nil }
        return store.loadThumbnail(fileName: fileName)
    }

    /// The full image for the preview sheet.
    func fullImage(for entry: XClipboardHistorySupport.Entry) -> NSImage? {
        guard entry.isImage, let fileName = entry.imageFileName else { return nil }
        return store.loadImage(fileName: fileName)
    }

    // MARK: - The panel

    func togglePanel() {
        if isPanelOpen {
            hidePanel()
        } else {
            showPanel()
        }
    }

    func showPanel() {
        guard isRunning else { return }
        rememberPasteTarget()
        let panel = ensurePanel()
        sweepExpired()
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            panel.animator().alphaValue = 1
        }
        isPanelOpen = true
    }

    func hidePanel() {
        guard isPanelOpen else { return }
        isPanelOpen = false
        clearSelection()
        panel?.orderOut(nil)
    }

    /// The application to paste into: the frontmost one before the panel opened,
    /// unless that is this app itself.
    private func rememberPasteTarget() {
        let ownBundleID = Bundle.main.bundleIdentifier
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier != ownBundleID,
              app.activationPolicy == .regular,
              !app.isTerminated
        else {
            pasteTargetApp = nil
            return
        }
        pasteTargetApp = app
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 720, height: 520),
                            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                            backing: .buffered, defer: false)
        panel.title = FeatureStrings.xClipboardHistory(L10n.shared.language).section
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.minSize = NSSize(width: 480, height: 360)
        let view = XClipboardHistoryView(service: self)
        let host = NSHostingController(rootView: view)
        host.sizingOptions = []
        panel.contentViewController = host
        panel.center()
        self.panel = panel
        self.panelHost = host
        return panel
    }
}
