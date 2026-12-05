// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import SwiftUI

/// The floating text-selection toolbar: drag to select, and a small bar appears
/// by the pointer offering Copy, Cut, Open Link, web search and AI actions on
/// the selection.
///
/// The drag is watched with a listen-only mouse tap on the shared pointer run
/// loop, reading each event's own coordinates: asking the system for the mouse
/// position from inside a tap lags behind the event, which misclassifies a fast
/// or short selection drag as an ordinary click. A drag of at least four points
/// shows the bar a short beat after the mouse comes up, so a double-click's
/// second press never flashes it. Showing the bar never touches the pasteboard;
/// the selection is captured only when a button is actually pressed, by a
/// synthetic Copy in the application that owns the selection, with the user's
/// clipboard put back afterwards.
///
/// The bar is a non-activating panel, so pressing one of its buttons does not
/// pull focus out of the application the selection lives in. That application is
/// recorded at mouse-down and re-activated before any captured keystroke, for
/// the same reason the original did it.
final class SelectionToolbarService: ObservableObject {
    static let shared = SelectionToolbarService()

    @Published private(set) var isRunning = false
    /// Set while a capture is in flight, so a second button press cannot start
    /// a competing Copy against the same selection.
    @Published private(set) var isCapturing = false
    /// The AI action's answer, shown in the bar's panel while the user reads or
    /// copies it. Nil when the bar is showing its buttons.
    @Published var presentedResult: PresentedAIResult?
    /// Whether the bar is showing its full row instead of the compact trigger.
    /// Owned by the service so hiding the bar can fold it back up; the view's
    /// own state could not be reset from outside a struct.
    @Published var isBarExpanded = false

    struct PresentedAIResult: Equatable {
        let label: String
        let text: String?
        let error: String?
    }

    // The drag tap.
    private let lifecycleLock = NSLock()
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    // Drag state, touched only on the pointer thread.
    private var mouseDownPoint: CGPoint?
    private var mouseDragDistance: CGFloat = 0
    private var originApp: NSRunningApplication?

    // The panel.
    private var panel: OverlayPanel?
    private var panelHost: NSHostingController<SelectionToolbarView>?
    private var autoHideWork: DispatchWorkItem?
    private var showWork: DispatchWorkItem?
    private var capturePending = false

    // AI settings come from preferences.
    private let aiQueue = DispatchQueue(label: "com.vorssaint.selection-toolbar-ai", qos: .userInitiated)

    private init() {}

    // MARK: - Preferences

    func syncWithPreferences() {
        let enabled = AppFeature.selectionToolbar.isAvailable
            && UserDefaults.standard.bool(forKey: DefaultsKey.selectionToolbarEnabled)
        if enabled {
            start()
        } else {
            stop()
        }
    }

    /// Force-stops regardless of preference: Cleaning Mode and the permission
    /// reset must not leave a tap watching every drag on the machine.
    func suspend() { stop() }

    private func start() {
        lifecycleLock.withLock {
            guard tap == nil else { return }
        }
        let mask = CGEventMask(1 << CGEventType.leftMouseDown.rawValue)
            | CGEventMask(1 << CGEventType.leftMouseDragged.rawValue)
            | CGEventMask(1 << CGEventType.leftMouseUp.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let service = Unmanaged<SelectionToolbarService>.fromOpaque(userInfo).takeUnretainedValue()
                return service.handleMouse(type: type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            return
        }
        lifecycleLock.withLock {
            self.tap = tap
            self.runLoopSource = source
        }
        PointerTapRunLoop.add(source)
        CGEvent.tapEnable(tap: tap, enable: true)
        isRunning = true
    }

    private func stop() {
        let (port, source) = lifecycleLock.withLock { () -> (CFMachPort?, CFRunLoopSource?) in
            let current = (tap, runLoopSource)
            tap = nil
            runLoopSource = nil
            mouseDownPoint = nil
            mouseDragDistance = 0
            return current
        }
        if let port { CGEvent.tapEnable(tap: port, enable: false) }
        if let source { PointerTapRunLoop.remove(source, invalidating: port) }
        showWork?.cancel()
        showWork = nil
        autoHideWork?.cancel()
        autoHideWork = nil
        hideToolbar()
        isRunning = false
    }

    // MARK: - The drag (pointer thread)

    private func handleMouse(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            let current = lifecycleLock.withLock { tap }
            if current != nil, AXIsProcessTrusted() {
                CGEvent.tapEnable(tap: current!, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }
        let point = event.location
        switch type {
        case .leftMouseDown:
            mouseDownPoint = point
            mouseDragDistance = 0
            originApp = NSWorkspace.shared.frontmostApplication
        case .leftMouseDragged:
            if let start = mouseDownPoint {
                let dx = point.x - start.x
                let dy = point.y - start.y
                mouseDragDistance = max(mouseDragDistance, (dx * dx + dy * dy).squareRoot())
            }
        case .leftMouseUp:
            let didDrag = mouseDragDistance >= SelectionToolbarSupport.dragThreshold
            mouseDownPoint = nil
            mouseDragDistance = 0
            if didDrag {
                let showPoint = point
                DispatchQueue.main.async { [weak self] in
                    self?.scheduleShow(at: showPoint)
                }
            }
        default:
            break
        }
        // A listen-only tap never swallows: the selection happens as usual.
        return Unmanaged.passUnretained(event)
    }

    // MARK: - Showing and hiding the bar

    private func scheduleShow(at point: CGPoint) {
        showWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isRunning else { return }
            // Never show over Sadoyo itself, and never if a capture is running.
            guard let front = NSWorkspace.shared.frontmostApplication,
                  front.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
            guard !self.capturePending else { return }
            self.showToolbar(at: point)
        }
        showWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + SelectionToolbarSupport.showDelay, execute: work)
    }

    private func showToolbar(at point: CGPoint) {
        let panel = ensurePanel()
        position(panel, near: point)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            panel.animator().alphaValue = 1
        }
        scheduleAutoHide()
    }

    func hideToolbar() {
        autoHideWork?.cancel()
        autoHideWork = nil
        guard let panel else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.12
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            panel.orderOut(nil)
            self?.isBarExpanded = false
        })
    }

    private func scheduleAutoHide() {
        autoHideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            // The bar stays while the pointer is over it.
            guard let self, let panel = self.panel, panel.isVisible else { return }
            let mouse = NSEvent.mouseLocation
            if panel.frame.contains(mouse) {
                self.scheduleAutoHide()
            } else {
                self.hideToolbar()
            }
        }
        autoHideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + SelectionToolbarSupport.autoHideDelay, execute: work)
    }

    /// Called by the view when the pointer enters or leaves the bar, so the
    /// auto-hide pauses while the user is about to press something.
    func setHovering(_ hovering: Bool) {
        if hovering {
            autoHideWork?.cancel()
            autoHideWork = nil
        } else {
            scheduleAutoHide()
        }
    }

    /// Grows or shrinks the panel to the bar's current laid-out size, keeping
    /// it anchored to the pointer it appeared beside. Called after the compact
    /// trigger opens, when SwiftUI has placed the wider row.
    func resizeToFit() {
        guard let panel, let panelHost, panel.isVisible else { return }
        let size = panelHost.view.fittingSize
        var frame = panel.frame
        let centerX = frame.midX
        frame.size = size
        frame.origin.x = centerX - size.width / 2
        panel.setFrame(frame, display: true, animate: true)
    }

    private func ensurePanel() -> OverlayPanel {
        if let panel { return panel }
        let panel = OverlayPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: SelectionToolbarSupport.barHeight),
                                 styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered,
                                 defer: false)
        panel.title = "Vorssaint"
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        let view = SelectionToolbarView(service: self)
        let host = NSHostingController(rootView: view)
        host.sizingOptions = []
        panel.contentViewController = host
        panel.setContentSize(host.view.fittingSize)
        self.panel = panel
        self.panelHost = host
        return panel
    }

    /// The bar sits above the pointer, or below it when there is not room.
    private func position(_ panel: OverlayPanel, near point: CGPoint) {
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
        guard let screen else { return }
        let size = panel.frame.size
        let x = min(max(point.x - size.width / 2, screen.visibleFrame.minX + 8),
                    screen.visibleFrame.maxX - size.width - 8)
        // NSPoint is bottom-left origin; the mouse point from the tap is
        // CoreGraphics (top-left origin). Convert.
        let mouseCocoaY = screen.frame.maxY - point.y
        let aboveY = mouseCocoaY + SelectionToolbarSupport.aboveCursorGap
        let fitsAbove = aboveY + size.height <= screen.visibleFrame.maxY
        let y = fitsAbove ? aboveY : mouseCocoaY - size.height - SelectionToolbarSupport.belowCursorGap
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    // MARK: - Actions

    /// Whether an action consumes the selected text and therefore needs the
    /// capture. Only the AI-provider chooser would not, and this port has no
    /// chooser: every button here works on the selection.
    private func actionNeedsText(_ action: SelectionToolbarSupport.Action) -> Bool {
        switch action {
        case .copy, .cut, .openLink, .web, .ai: return true
        }
    }

    func perform(_ action: SelectionToolbarSupport.Action) {
        hideToolbar()
        guard actionNeedsText(action) else { return }
        captureSelectionThen(action: action)
    }

    private func dispatch(_ action: SelectionToolbarSupport.Action, text: String) {
        switch action {
        case .copy:
            // The capture already put the selection on the pasteboard; leaving
            // it there is the copy.
            break
        case .cut:
            cutInOriginApp()
        case .openLink:
            openLink(text)
        case .web(let provider):
            openWeb(provider, text: text)
        case .ai(let preset):
            runAIPreset(preset, text: text)
        }
    }

    private func openLink(_ text: String) {
        let destination = SelectionToolbarSupport.normalizedLink(text)
        guard let url = URL(string: destination) else { return }
        NSWorkspace.shared.open(url)
    }

    private func openWeb(_ provider: SelectionToolbarSupport.WebProvider, text: String) {
        guard let url = SelectionToolbarSupport.webSearchURL(provider: provider, text: text) else { return }
        NSWorkspace.shared.open(url)
    }

    /// Cut runs in the application that owns the selection, re-activated first,
    /// exactly as the original did: at button-click time the frontmost
    /// application is often Sadoyo, because the bar is Sadoyo's.
    private func cutInOriginApp() {
        guard let origin = originApp,
              let current = NSRunningApplication(processIdentifier: origin.processIdentifier),
              !current.isTerminated else { return }
        current.activate(options: [])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            Self.postKey(CGKeyCode(kVK_ANSI_X), modifiers: .maskCommand)
        }
    }

    // MARK: - The capture

    /// Synthesizes Copy in the application that owns the selection, reads the
    /// result, puts the user's clipboard back, then runs the action. If the
    /// copy produced nothing, the action is dropped silently, as in the original.
    ///
    /// The Copy action keeps the selection on the pasteboard, which is the whole
    /// point of it; every other action restores the user's clipboard, because
    /// the Copy was only ever a means of reading the selection.
    private func captureSelectionThen(action: SelectionToolbarSupport.Action) {
        guard !capturePending else { return }
        capturePending = true
        isCapturing = true
        let keepPasteboard = (action == .copy)

        let pasteboard = NSPasteboard.general
        let oldChangeCount = pasteboard.changeCount
        let oldItems = pasteboard.pasteboardItems?.map { item -> [NSPasteboard.PasteboardType: Data] in
            var types: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) { types[type] = data }
            }
            return types
        } ?? []

        // Bring the owning application back to the front so the keystroke lands
        // in it, not in the bar or in Sadoyo.
        if let origin = originApp,
           let current = NSRunningApplication(processIdentifier: origin.processIdentifier),
           !current.isTerminated {
            current.activate(options: [])
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            Self.postKey(CGKeyCode(kVK_ANSI_C), modifiers: .maskCommand)
            self.pollCapture(action: action,
                             keepPasteboard: keepPasteboard,
                             attempt: 1,
                             oldChangeCount: oldChangeCount,
                             oldItems: oldItems)
        }
    }

    private func pollCapture(action: SelectionToolbarSupport.Action,
                             keepPasteboard: Bool,
                             attempt: Int,
                             oldChangeCount: Int,
                             oldItems: [[NSPasteboard.PasteboardType: Data]]) {
        let delay = attempt == 1 ? 0.18 : 0.12
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            let pasteboard = NSPasteboard.general
            let newCount = pasteboard.changeCount
            if newCount != oldChangeCount {
                let copied = (pasteboard.string(forType: .string) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                // Suppress the temporary capture from clipboard history, so a
                // quick action does not churn the user's history.
                ClipboardHistoryService.shared.ignoreNextChange(upTo: newCount)
                self.finishCapture(action: action,
                                   keepPasteboard: keepPasteboard,
                                   captured: copied,
                                   oldChangeCount: oldChangeCount,
                                   oldItems: oldItems)
                return
            }
            if attempt < 3 {
                self.pollCapture(action: action,
                                 keepPasteboard: keepPasteboard,
                                 attempt: attempt + 1,
                                 oldChangeCount: oldChangeCount,
                                 oldItems: oldItems)
            } else {
                self.finishCapture(action: action,
                                   keepPasteboard: keepPasteboard,
                                   captured: "",
                                   oldChangeCount: oldChangeCount,
                                   oldItems: oldItems)
            }
        }
    }

    private func finishCapture(action: SelectionToolbarSupport.Action,
                               keepPasteboard: Bool,
                               captured: String,
                               oldChangeCount: Int,
                               oldItems: [[NSPasteboard.PasteboardType: Data]]) {
        capturePending = false
        isCapturing = false
        guard !captured.isEmpty else {
            // Nothing was copied; the action is dropped, as in the original.
            return
        }
        if !keepPasteboard {
            let pasteboard = NSPasteboard.general
            // Restore only while the pasteboard still holds this capture's
            // result, so a later clipboard owner is never overwritten.
            if pasteboard.changeCount != oldChangeCount {
                restore(pasteboard: pasteboard, items: oldItems)
                ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
            }
        }
        dispatch(action, text: captured)
    }

    private func restore(pasteboard: NSPasteboard, items: [[NSPasteboard.PasteboardType: Data]]) {
        pasteboard.clearContents()
        let rebuilt = items.map { types -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in types { item.setData(data, forType: type) }
            return item
        }
        if !rebuilt.isEmpty {
            pasteboard.writeObjects(rebuilt)
        }
    }

    // MARK: - The AI action

    private func runAIPreset(_ preset: SelectionToolbarSupport.AIPreset, text: String) {
        let endpoint = UserDefaults.standard.string(forKey: DefaultsKey.selectionToolbarAIEndpoint)
            ?? SelectionToolbarDefaults.defaultEndpoint
        let model = UserDefaults.standard.string(forKey: DefaultsKey.selectionToolbarAIModel)
            ?? SelectionToolbarDefaults.defaultModel
        let apiKey = UserDefaults.standard.string(forKey: DefaultsKey.selectionToolbarAIAPIKey) ?? ""
        guard let url = URL(string: endpoint.hasSuffix("/") ? endpoint + "chat/completions" : endpoint + "/chat/completions"),
              let body = SelectionToolbarSupport.aiRequestBody(model: model, promptTemplate: preset.prompt, text: text)
        else { return }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        request.timeoutInterval = 120
        if !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        aiQueue.async { [weak self] in
            let task = URLSession.shared.dataTask(with: request) { data, response, error in
                guard let self else { return }
                DispatchQueue.main.async {
                    self.isCapturing = false
                    guard error == nil, let data,
                          let result = SelectionToolbarSupport.aiResult(from: data) else {
                        let message = SelectionToolbarSupport.aiErrorMessage(from: data ?? Data())
                            ?? error?.localizedDescription ?? "No result returned."
                        self.presentAIResult(nil, error: message, label: preset.label)
                        return
                    }
                    self.presentAIResult(result, error: nil, label: preset.label)
                }
            }
            task.resume()
        }
    }

    /// The AI result is shown in the bar's panel, the closest native equivalent
    /// of the original's result window: a non-activating surface the user can
    /// read and copy from without focus leaving the selection's application.
    private func presentAIResult(_ result: String?, error: String?, label: String) {
        presentedResult = PresentedAIResult(label: label, text: result, error: error)
        guard panel != nil else { return }
        // Position beside the current pointer. NSEvent.mouseLocation is Cocoa
        // (bottom-left origin); the positioning works in CoreGraphics points.
        let mouseCocoa = NSEvent.mouseLocation
        let screen = NSScreen.main
        let mouseCG = CGPoint(x: mouseCocoa.x, y: (screen?.frame.maxY ?? 0) - mouseCocoa.y)
        // Let SwiftUI lay the result out, then size the panel to it and show it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self, let panel = self.panel, let panelHost = self.panelHost else { return }
            panel.setContentSize(panelHost.view.fittingSize)
            self.position(panel, near: mouseCG)
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        }
    }

    /// Dismisses an AI result and returns the bar to its buttons.
    func dismissResult() {
        presentedResult = nil
        hideToolbar()
    }

    /// Copies an AI result to the pasteboard without disturbing the bar.
    func copyResult(_ text: String) {
        let pasteboard = NSPasteboard.general
        let count = pasteboard.changeCount
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        pasteboard.declareVorssaintSource()
        ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
        _ = count
    }

    // MARK: - Posting keystrokes

    static func postKey(_ keyCode: CGKeyCode, modifiers: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else { return }
        down.flags = modifiers
        up.flags = modifiers
        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)
    }
}
