// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Combine
import CoreGraphics
import Foundation
import SwiftUI

/// Native implementation of sux-mac's floating selection toolbar and its
/// Ctrl+V AI replacement workflow. The shared `AIEngine` owns the provider,
/// the endpoint, the secrets, the web-site list and the prompt library;
/// this file only consumes them (ADR 0029).
final class SelectionToolbarService: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = SelectionToolbarService()

    struct AIResult: Identifiable {
        let id: String
        let title: String
        let icon: String
        var status: String
        var text: String
        var error: String
    }

    @Published private(set) var replacementResults: [AIResult] = []

    // The prompt library lives in `AIEngine.shared.selectionPrompts`; the
    // toolbar's AI group and the Ctrl+V replacement picker both render it.
    // Captured-action ids keep the historic "custom-<id>" scheme, so the
    // dispatch and the Accessibility capture path are unchanged.

    private var didImportLegacySettings = false
    private var eventTap: CFMachPort?
    private var eventTapSource: CFRunLoopSource?
    private var permissionRetryTimer: Timer?
    private var mouseDownPoint: CGPoint?
    private var mouseDragDistance: CGFloat = 0
    private var selectionOriginApp: NSRunningApplication?
    private var toolbarPanel: FloatingActionPanel?
    private var toolbarHost: NSHostingController<SelectionToolbarView>?
    private var toolbarExpanded = false
    private var toolbarAnchor = CGPoint.zero
    private var toolbarScreenFrame = CGRect.zero
    private var toolbarExpiry: DispatchWorkItem?
    private var toolbarExpand: DispatchWorkItem?
    private var toolbarHoverExit: DispatchWorkItem?
    private var toolbarHovering = false
    private var dragGeneration = 0
    private var toolbarCapturePending = false
    private var resultPanel: NSPanel?
    private var resultModel: SelectionResultModel?
    private var replacementApp: NSRunningApplication?
    private var replacementClipboard: [[(String, Data)]] = []
    private var replacementOriginalChangeCount = 0
    private var replacementSourceText = ""
    private var replacementPendingChoice: String?
    private var replacementGeneration = 0
    private let pasteboard = NSPasteboard.general

    private var enabled: Bool {
        Self.wantsRunning()
    }

    /// The single start/stop decision the settings page, the launch sync and
    /// the permission retry share: the clipboard feature is installed AND the
    /// "Floating text-selection toolbar" toggle is on. `bool(forKey:)` honors
    /// the registered on-by-default and reads a non-Boolean stored value as
    /// off, so a damaged toggle leaves the compact trigger stopped. The old
    /// `object(forKey:) as? Bool` read treated a non-Boolean value as nil and
    /// fell back to "on", so a non-Boolean stored toggle left the compact
    /// trigger arming and working while the Settings switch displayed it as
    /// off, which is the reported bug.
    static func wantsRunning(
        clipboardFeatureInstalled: Bool = AppFeature.clipboardHistory.isAvailable,
        enabled: Bool = UserDefaults.standard.bool(forKey: DefaultsKey.selectionToolbarEnabled)
    ) -> Bool {
        clipboardFeatureInstalled && enabled
    }

    private override init() { super.init() }

    func syncWithPreferences() {
        if Self.wantsRunning() {
            start()
        } else {
            stop()
        }
    }

    func start() {
        // A disabled toggle can never arm the event tap. This closes the
        // permission-retry race: the retry timer calls start() directly, so
        // a toggle-off whose stop() already ran must not have a fresh tap
        // created under it by the timer's next fire.
        guard Self.wantsRunning() else {
            stop()
            return
        }
        importLegacyLocalAISettingsIfNeeded()
        guard eventTap == nil else { return }
        guard AXIsProcessTrusted() else {
            Permissions.shared.requestAccessibility()
            permissionRetryTimer?.invalidate()
            permissionRetryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
                guard let self else { timer.invalidate(); return }
                guard AXIsProcessTrusted() else { return }
                timer.invalidate()
                self.permissionRetryTimer = nil
                self.start()
            }
            return
        }
        permissionRetryTimer?.invalidate()
        permissionRetryTimer = nil
        let mask = (CGEventMask(1) << Int(CGEventType.leftMouseDown.rawValue))
            | (CGEventMask(1) << Int(CGEventType.leftMouseDragged.rawValue))
            | (CGEventMask(1) << Int(CGEventType.leftMouseUp.rawValue))
            | (CGEventMask(1) << Int(CGEventType.keyDown.rawValue))
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap,
                                          place: .headInsertEventTap,
                                          options: .defaultTap,
                                          eventsOfInterest: CGEventMask(mask),
                                          callback: { proxy, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let service = Unmanaged<SelectionToolbarService>.fromOpaque(context).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = service.eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
                return Unmanaged.passUnretained(event)
            }
            if type == .keyDown,
               service.enabled,
               event.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_ANSI_V),
               event.flags.contains(.maskControl),
               !event.flags.contains(.maskCommand),
               NSWorkspace.shared.frontmostApplication?.bundleIdentifier != Bundle.main.bundleIdentifier,
               service.focusedElementIsEditable() {
                DispatchQueue.main.async { service.beginReplacementSession() }
                return nil
            }
            switch type {
            case .leftMouseDown:
                let point = service.cocoaLocation(for: event)
                service.dragGeneration += 1
                SuxClipboardHistoryService.shared.dismissIfOutside(point)
                // The toggle is authoritative at event time: while it is off
                // the tap must not track a drag, even if a lifecycle race
                // left the tap alive after the feature stopped. The clipboard
                // panel dismissal above belongs to the clipboard feature and
                // keeps running.
                if !service.enabled {
                    service.mouseDownPoint = nil
                    service.mouseDragDistance = 0
                    return Unmanaged.passUnretained(event)
                }
                // Only panels that are on screen own the pointer. Testing a
                // panel that is ordered out keeps its last frame, and that stale
                // frame suppressed the whole region the clipboard panel had
                // covered: drags on the primary display never armed the drag
                // tracker, while secondary displays were unaffected.
                let insideToolbar = service.toolbarPanel.map { $0.isVisible && $0.frame.contains(point) } ?? false
                if insideToolbar
                    || SuxClipboardHistoryService.shared.isPointInsidePanel(point) {
                    service.mouseDownPoint = nil
                    service.mouseDragDistance = 0
                    return Unmanaged.passUnretained(event)
                }
                service.mouseDownPoint = point
                service.mouseDragDistance = 0
                service.selectionOriginApp = NSWorkspace.shared.frontmostApplication
            case .leftMouseDragged:
                let point = service.cocoaLocation(for: event)
                if let start = service.mouseDownPoint {
                    let dx = point.x - start.x
                    let dy = point.y - start.y
                    service.mouseDragDistance = max(service.mouseDragDistance, sqrt(dx * dx + dy * dy))
                }
            case .leftMouseUp:
                let point = service.cocoaLocation(for: event)
                let didDrag = service.mouseDragDistance >= 4
                let generation = service.dragGeneration
                service.mouseDownPoint = nil
                service.mouseDragDistance = 0
                if didDrag {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                        guard service.dragGeneration == generation else { return }
                        service.showToolbar(at: point)
                    }
                }
            default: break
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: refcon) else {
            NSLog("[SelectionToolbar] Unable to create event tap")
            return
        }
        eventTap = tap
        eventTapSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        if let eventTapSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), eventTapSource, .commonModes)
        }
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func stop() {
        toolbarExpiry?.cancel()
        toolbarExpand?.cancel()
        toolbarHoverExit?.cancel()
        toolbarExpiry = nil
        toolbarExpand = nil
        toolbarHoverExit = nil
        permissionRetryTimer?.invalidate()
        permissionRetryTimer = nil
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            CFMachPortInvalidate(eventTap)
        }
        if let eventTapSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), eventTapSource, .commonModes)
            self.eventTapSource = nil
        }
        eventTap = nil
        hideToolbar()
        closeResultPanel()
        cancelReplacement()
    }

    private func importLegacyLocalAISettingsIfNeeded() {
        guard !didImportLegacySettings else { return }
        didImportLegacySettings = true
        let legacyURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".hammerspoon/Spoons/xSelectionToolbar.spoon/local_ai_settings.lua")
        guard let source = try? String(contentsOf: legacyURL, encoding: .utf8) else { return }
        let domainName = Bundle.main.bundleIdentifier ?? "com.sadoyo.app"
        let stored = UserDefaults.standard.persistentDomain(forName: domainName) ?? [:]

        func value(for key: String) -> String? {
            for line in source.split(whereSeparator: \.isNewline) {
                let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                guard parts.count == 2,
                      String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines) == key else { continue }
                var raw = String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
                if raw.hasSuffix(",") { raw.removeLast(); raw = raw.trimmingCharacters(in: .whitespacesAndNewlines) }
                guard raw.count >= 2, raw.first == "\"", raw.last == "\"" else { return nil }
                raw.removeFirst()
                raw.removeLast()
                return raw.replacingOccurrences(of: "\\\"", with: "\"")
                    .replacingOccurrences(of: "\\\\", with: "\\")
                    .replacingOccurrences(of: "\\n", with: "\n")
            }
            return nil
        }

        if stored[DefaultsKey.selectionToolbarLocalAIBaseURL] == nil,
           let value = value(for: "baseURL"), !value.isEmpty {
            UserDefaults.standard.set(value, forKey: DefaultsKey.selectionToolbarLocalAIBaseURL)
            // The engine seeds from UserDefaults at launch; a first import
            // after that update must reach the live engine too.
            AIEngine.shared.baseURL = value
        }
        if stored[DefaultsKey.selectionToolbarLocalAIModel] == nil,
           let value = value(for: "model"), !value.isEmpty {
            UserDefaults.standard.set(value, forKey: DefaultsKey.selectionToolbarLocalAIModel)
            AIEngine.shared.model = value
        }
        // The key goes to the engine's preferences-backed store, and the
        // launch migration deletes the old Keychain item. A key that lived
        // solely in the legacy file reaches the store here.
        if let value = value(for: "apiKey"), !value.isEmpty,
           AIKeyStore.secret(account: AIKeyStore.customEndpointKeyAccount).isEmpty {
            AIKeyStore.setSecret(value, account: AIKeyStore.customEndpointKeyAccount)
        }
    }

    /// Event taps expose CGEvent.location in the CoreGraphics coordinate
    /// space (top-left origin on the primary display). NSPanel and NSScreen
    /// frames use Cocoa coordinates (bottom-left origin). Convert the actual
    /// event point once, instead of sampling NSEvent.mouseLocation later on a
    /// different run-loop turn; this is especially important on the primary
    /// display, whose origin is the coordinate-space anchor.
    private func cocoaLocation(for event: CGEvent) -> CGPoint {
        let primaryFrame = NSScreen.screens.first?.frame ?? .zero
        return CGPoint(x: event.location.x, y: primaryFrame.maxY - event.location.y)
    }

    private func showToolbar(at point: CGPoint) {
        // Match the original drag-triggered behavior: any real drag in a
        // frontmost application may show the compact affordance. The native
        // panel is non-activating, so the source app remains the selection owner;
        // excluding Bundle.main here incorrectly suppresses drags in Sadoyo's
        // own text controls as well as other legitimate selection surfaces.
        guard enabled else { return }
        // A later drag may happen on a different display from the one that
        // first created the panel. Refresh the screen bounds before reusing it,
        // or the compact button can be positioned against a stale display frame.
        let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main
        // Keep the affordance out of the primary display's menu bar and Dock.
        // The visible frame also gives the same safe placement on displays with
        // a side-mounted Dock.
        toolbarScreenFrame = screen?.visibleFrame ?? screen?.frame ?? .zero
        if let toolbarPanel, toolbarPanel.isVisible {
            // A new drag is a new selection, not a request to dismiss the
            // previous toolbar. Reuse the panel, return it to compact mode and
            // anchor it to this drag so repeated selections always get a button.
            toolbarHoverExit?.cancel()
            toolbarHoverExit = nil
            toolbarExpand?.cancel()
            toolbarExpand = nil
            toolbarExpiry?.cancel()
            toolbarExpiry = nil
            toolbarAnchor = point
            toolbarExpanded = false
            toolbarHovering = false
            positionToolbar(expanded: false)
            refreshToolbarView()
            scheduleToolbarExpiry()
            return
        }
        toolbarAnchor = point
        toolbarExpanded = false
        toolbarHovering = false
        let panel = FloatingActionPanel(contentRect: CGRect(x: 0, y: 0, width: 48, height: 50),
                                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        let host = NSHostingController(rootView: makeToolbarView())
        panel.contentViewController = host
        toolbarPanel = panel
        toolbarHost = host
        positionToolbar(expanded: false)
        panel.orderFrontRegardless()
        scheduleToolbarExpiry()
    }

    private func makeToolbarView() -> SelectionToolbarView {
        SelectionToolbarView(
            expanded: toolbarExpanded,
            aiPrompts: AIEngine.shared.selectionPrompts,
            onHover: { [weak self] hovering in self?.toolbarHoverChanged(hovering) },
            onDismiss: { [weak self] in self?.hideToolbar() },
            onAction: { [weak self] action in self?.runToolbarAction(action) }
        )
    }

    private func refreshToolbarView() {
        toolbarHost?.rootView = makeToolbarView()
    }

    private func positionToolbar(expanded: Bool) {
        guard let panel = toolbarPanel else { return }
        let width: CGFloat = expanded ? min(500, max(480, toolbarScreenFrame.width - 24)) : 48
        let height: CGFloat = 50
        let x = min(max(toolbarScreenFrame.minX + 8, toolbarAnchor.x - width / 2),
                    toolbarScreenFrame.maxX - width - 8)
        let y = toolbarAnchor.y + height + 12 <= toolbarScreenFrame.maxY
            ? toolbarAnchor.y + 12
            : toolbarAnchor.y - height - 12
        // Avoid animating the panel frame: AppKit/SwiftUI can briefly report a
        // pointer exit while the content is being resized, which used to dismiss it.
        panel.setFrame(CGRect(x: x, y: y, width: width, height: height), display: true, animate: false)
    }

    private func toolbarHoverChanged(_ hovering: Bool) {
        toolbarHoverExit?.cancel()
        toolbarHoverExit = nil
        if hovering {
            toolbarHovering = true
            toolbarExpand?.cancel()
            toolbarExpand = nil
            toolbarExpiry?.cancel()
            toolbarExpiry = nil
            if !toolbarExpanded {
                let work = DispatchWorkItem { [weak self] in
                    guard let self, self.toolbarHovering else { return }
                    self.setToolbarExpanded(true)
                }
                toolbarExpand = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
            }
            return
        }

        // Hover can momentarily exit during an NSPanel resize. Verify the
        // pointer against the final panel frame before deciding to dismiss.
        let work = DispatchWorkItem { [weak self] in
            guard let self, let panel = self.toolbarPanel, panel.isVisible else { return }
            if panel.frame.contains(NSEvent.mouseLocation) {
                self.toolbarHovering = true
                return
            }
            self.toolbarHovering = false
            self.toolbarExpand?.cancel()
            self.toolbarExpand = nil
            if self.toolbarExpanded {
                self.hideToolbar()
            } else {
                self.scheduleToolbarExpiry()
            }
        }
        toolbarHoverExit = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func setToolbarExpanded(_ expanded: Bool) {
        guard toolbarPanel?.isVisible == true else { return }
        toolbarExpanded = expanded
        positionToolbar(expanded: expanded)
        refreshToolbarView()
        if expanded { toolbarExpiry?.cancel() }
    }

    private func scheduleToolbarExpiry() {
        toolbarExpiry?.cancel()
        guard toolbarPanel?.isVisible == true, !toolbarHovering else { return }
        let work = DispatchWorkItem { [weak self] in self?.hideToolbar() }
        toolbarExpiry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    private func hideToolbar() {
        toolbarExpiry?.cancel()
        toolbarExpand?.cancel()
        toolbarHoverExit?.cancel()
        toolbarExpiry = nil
        toolbarExpand = nil
        toolbarHoverExit = nil
        toolbarPanel?.orderOut(nil)
        toolbarPanel = nil
        toolbarHost = nil
        toolbarExpanded = false
        toolbarHovering = false
    }

    private func runToolbarAction(_ action: String) {
        guard action != "translation-provider" else {
            showProviderMenu()
            return
        }
        if action.hasPrefix("custom-") || action.hasPrefix("web-") || action == "copy" || action == "cut" || action == "open-link" {
            captureSelection(for: action)
        }
    }

    private func captureSelection(for action: String) {
        guard !toolbarCapturePending else { return }
        toolbarCapturePending = true
        hideToolbar()
        let origin = selectionOriginApp
        // The probe keystroke is posted to the app that owns the selection.
        // The toolbar panel is non-activating, so normally that app is still
        // frontmost; when it is not (a click elsewhere, a slow cooperative
        // activation), a global keystroke would follow focus to the wrong
        // app and the copy would silently fail. Posting to the pid delivers
        // it regardless of which app is frontmost.
        let targetPid: pid_t? = (origin?.isTerminated == false) ? origin?.processIdentifier : nil
        // Read the selection through Accessibility first. It asks the owning
        // app directly, so no keystroke is routed, no activation race exists,
        // and the pasteboard is not borrowed. The synthetic Cmd+C below is
        // the fallback for apps that do not expose AXSelectedText (some
        // Chromium builds, no Accessibility permission, timed-out apps).
        if action != "cut", let pid = targetPid,
           let text = capturedTextViaAccessibility(pid: pid) {
            toolbarCapturePending = false
            if action == "copy" {
                // The copy's whole point is the pasteboard write; the history
                // service records it like a hand-made Cmd+C (decision 0020).
                pasteboard.clearContents()
                pasteboard.setString(text, forType: .string)
                return
            }
            dispatchCapturedAction(action, text: text)
            return
        }
        let original: [[(String, Data)]] = snapshotPasteboard()
        let originalCount = pasteboard.changeCount

        let sendCopy = { [weak self] in
            guard let self else { return }
            // Copy and cut are the two actions whose whole point is a real
            // clipboard write, so their pasteboard change is recorded like any
            // copy the user makes by hand. Every other action only borrows the
            // pasteboard to read the selection and then puts the user's
            // clipboard back, and that detour must not land in the history.
            if action != "copy", action != "cut" {
                // A web-site fill borrows the pasteboard once more for the
                // prompt itself, so its capture budget is one change larger.
                let expectedChanges = action.hasPrefix("custom-") && AIEngine.shared.providerKind == .web ? 3 : 2
                self.suppressClipboardCapture(expectedChanges: expectedChanges)
            }
            self.postKey(CGKeyCode(kVK_ANSI_C), modifiers: .maskCommand, to: targetPid)
            self.readCapturedSelection(action: action, original: original, originalCount: originalCount, targetPid: targetPid, attempt: 1)
        }
        if let origin, !origin.isTerminated,
           NSWorkspace.shared.frontmostApplication?.processIdentifier != origin.processIdentifier {
            origin.activate(options: [])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: sendCopy)
        } else {
            sendCopy()
        }
    }

    private func readCapturedSelection(action: String, original: [[(String, Data)]], originalCount: Int, targetPid: pid_t?, attempt: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + (attempt == 1 ? 0.18 : 0.12)) { [weak self] in
            guard let self else { return }
            let count = self.pasteboard.changeCount
            let text = (self.pasteboard.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if count != originalCount {
                // For copy and cut the new pasteboard content is the result the
                // user asked for: it stays, and the history service records it.
                // Restoring the previous clipboard there would both undo the
                // action and hide it from the history.
                if action != "copy", action != "cut", self.pasteboard.changeCount == count {
                    self.restorePasteboard(original)
                }
                self.toolbarCapturePending = false
                let looksLikeFilePath = text.hasPrefix("/") && !text.contains(" ")
                guard !text.isEmpty, !text.hasPrefix("file://"), !looksLikeFilePath else { return }
                self.dispatchCapturedAction(action, text: text)
                return
            }
            if attempt < 4 {
                // The app may not have been ready for the keystroke (activating,
                // busy); re-post the probe to its pid and poll again. A copy of
                // the same selection is idempotent, so an extra delivery is
                // harmless.
                self.postKey(CGKeyCode(kVK_ANSI_C), modifiers: .maskCommand, to: targetPid)
                self.readCapturedSelection(action: action, original: original, originalCount: originalCount, targetPid: targetPid, attempt: attempt + 1)
            } else {
                self.toolbarCapturePending = false
            }
        }
    }

    private func dispatchCapturedAction(_ action: String, text: String) {
        if action == "copy" { return }
        if action == "cut" {
            guard let origin = selectionOriginApp, !origin.isTerminated else { NSSound.beep(); return }
            origin.activate(options: [])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                // No `ignoreNextChange` here: the cut's own clipboard write is
                // meant to be recorded. The history service deduplicates the
                // identical text the probe copy already put in the clipboard.
                self.postKey(CGKeyCode(kVK_ANSI_X), modifiers: .maskCommand, to: origin.processIdentifier)
            }
        } else if action == "open-link" {
            let destination = text.contains("://") ? text : "https://" + text
            if let url = URL(string: destination) { NSWorkspace.shared.open(url) }
        } else if action.hasPrefix("web-") {
            let id = String(action.dropFirst(4))
            let base: String
            switch id {
            case "google": base = "https://www.google.com/search?q="
            case "youdaonew": base = "https://dict.youdao.com/result?word="
            case "youdaoold": base = "https://dict.youdao.com/w/"
            case "xiaohonghsu": base = "https://www.xiaohongshu.com/search_result_ai?keyword="
            case "youtube": base = "https://www.youtube.com/results?search_query="
            default: return
            }
            let suffix = id == "youdaonew" ? "&lang=en" : id == "xiaohonghsu" ? "&source=web_explore_feed" : ""
            let safeQuery = text.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? ""
            if let url = URL(string: base + safeQuery + suffix) {
                NSWorkspace.shared.open(url)
            }
        } else if action.hasPrefix("custom-") {
            replacementSourceText = text
            let id = String(action.dropFirst(7))
            let engine = AIEngine.shared
            guard let config = engine.selectionPrompts.first(where: { $0.id == id }) else { return }
            // The gate is the provider's own reason: AI off, a server without
            // a URL, an on-device model that cannot answer. The status line
            // shows the same sentence Settings shows, never a silent no-op.
            if let reason = engine.providerUnavailabilityReason() {
                showResult(title: config.name, text: reason)
                return
            }
            if engine.providerKind == .web {
                guard let site = engine.selectedWebProvider else {
                    showResult(title: config.name, text: "No AI website is selected. Choose one in Settings under General, AI.")
                    return
                }
                // The engine's fill borrows the pasteboard for the prompt;
                // those writes stay out of the clipboard history, as before.
                engine.fillWebProvider(site, prompt: config.filled(with: text))
                ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
            } else {
                requestEngineAnswer(prompt: config.filled(with: text), title: config.name)
            }
        }
    }

    // MARK: - Provider quick-switch

    /// The "AI Provider" row: the engine kinds and every configured web
    /// site, plus a deep link to the AI card in Settings. Configuration
    /// itself left this file with the shared engine - Settings owns it
    /// (ADR 0029) - and a menu popup keeps the panel non-activating in a
    /// way an NSAlert never was.
    private func showProviderMenu() {
        hideToolbar()
        let engine = AIEngine.shared
        let menu = NSMenu()
        let onDevice = NSMenuItem(title: "Apple on-device", action: #selector(selectOnDeviceProvider), keyEquivalent: "")
        onDevice.target = self
        onDevice.state = engine.providerKind == .onDevice ? .on : .off
        let server = NSMenuItem(title: "AI server", action: #selector(selectEndpointProvider), keyEquivalent: "")
        server.target = self
        server.state = engine.providerKind == .customEndpoint ? .on : .off
        menu.addItem(onDevice)
        menu.addItem(server)
        if !engine.webProviders.isEmpty {
            menu.addItem(.separator())
            for site in engine.webProviders {
                let item = NSMenuItem(title: "\(site.icon) \(site.name)", action: #selector(selectWebProviderItem(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = site.id
                item.state = engine.providerKind == .web && engine.selectedWebProviderID == site.id ? .on : .off
                menu.addItem(item)
            }
        }
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Open AI Settings…", action: #selector(openAISettings), keyEquivalent: "")
        settings.target = self
        menu.addItem(settings)
        // Screen coordinates with `in: nil`; the toolbar panel is already gone.
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc private func selectOnDeviceProvider() {
        AIEngine.shared.selectEngine(.onDevice)
    }

    @objc private func selectEndpointProvider() {
        AIEngine.shared.selectEngine(.customEndpoint)
    }

    @objc private func selectWebProviderItem(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        AIEngine.shared.selectWebProvider(id: id)
    }

    @objc private func openAISettings() {
        // The same deep-link mechanism every other surface uses: request the
        // destination, then show the Settings window. The anchor lands the
        // window on the AI card of the General page.
        SettingsRouter.shared.request(FeatureSettingsDestination(.general, sectionAnchor: .aiConfiguration))
        appDelegate()?.openSettingsWindow()
    }

    /// One answer through the engine on the result panel: "Working…" then
    /// the text, the follow-up field, or the failure's own sentence.
    private func requestEngineAnswer(prompt: String, title: String) {
        showResult(title: title, text: "Working…")
        let engine = AIEngine.shared
        Task {
            do {
                let result = try await engine.complete(user: prompt, timeout: 120)
                await MainActor.run {
                    self.updateResult(result.isEmpty ? "The AI server returned no result." : result)
                }
            } catch {
                await MainActor.run { self.updateResult(error.localizedDescription) }
            }
        }
    }

    private func showResult(title: String, text: String) {
        closeResultPanel()
        let model = SelectionResultModel(title: title, text: text)
        resultModel = model
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 620, height: 520),
                            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        panel.title = title
        panel.delegate = self
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentViewController = NSHostingController(rootView: SelectionAIResultView(model: model, onCopy: { [weak self] in
            self?.pasteboard.clearContents()
            self?.pasteboard.setString(model.text, forType: .string)
            self?.closeResultPanel()
        }, onFollowup: { [weak self] followup in
            guard let self else { return }
            let nextPrompt = "Continue working on the previous response according to this follow-up instruction:\n\(followup)\n\nPrevious response:\n\(model.text)\n\nOriginal text:\n\(self.replacementSourceText)"
            self.requestEngineAnswer(prompt: nextPrompt, title: title)
        }, onClose: { [weak self] in self?.closeResultPanel() }))
        let screen = NSScreen.main?.visibleFrame ?? .zero
        panel.setFrameOrigin(NSPoint(x: screen.midX - 310, y: screen.midY - 260))
        panel.makeKeyAndOrderFront(nil)
        resultPanel = panel
    }

    private func updateResult(_ text: String) { resultModel?.text = text }

    private func closeResultPanel() {
        resultPanel?.orderOut(nil)
        resultPanel = nil
        resultModel = nil
    }

    private func suppressClipboardCapture(expectedChanges: Int = 2) {
        SuxClipboardHistoryService.shared.suppressSyntheticCapture(for: 0.8, expectedPasteboardChanges: expectedChanges)
    }

    private func snapshotPasteboard() -> [[(String, Data)]] {
        pasteboard.pasteboardItems?.map { item in
            item.types.compactMap { type in item.data(forType: type).map { (type.rawValue, $0) } }
        } ?? []
    }

    private func restorePasteboard(_ snapshot: [[(String, Data)]]) {
        pasteboard.clearContents()
        ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
        guard !snapshot.isEmpty else { return }
        let items: [NSPasteboardItem] = snapshot.map { types in
            let item = NSPasteboardItem()
            for (type, data) in types {
                item.setData(data, forType: NSPasteboard.PasteboardType(rawValue: type))
            }
            return item
        }
        let objects: [NSPasteboardWriting] = items
        pasteboard.writeObjects(objects)
        ClipboardHistoryService.shared.ignoreNextChange(upTo: pasteboard.changeCount)
    }

    private func postKey(_ keyCode: CGKeyCode, modifiers: CGEventFlags, to pid: pid_t? = nil) {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else { return }
        down.flags = modifiers
        up.flags = modifiers
        if let pid, pid > 0 {
            down.postToPid(pid)
            up.postToPid(pid)
        } else {
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }

    // MARK: - Ctrl+V replacement mode

    private func focusedElementIsEditable() -> Bool {
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return false }
        let element = unsafeBitCast(focused, to: AXUIElement.self)
        var roleValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleValue) == .success,
              let role = roleValue as? String else { return false }
        let accepted = ["AXTextField", "AXTextArea", "AXTextView", "AXComboBox", "AXSearchField"]
        guard accepted.contains(role) else { return false }
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &settable)
            == .success && settable.boolValue
    }

    /// The current selection of the focused element of `pid`, read over the
    /// Accessibility API. Bounded messaging timeouts keep an unresponsive
    /// app from freezing the main queue. Nil when the app exposes no
    /// selectable focused element, the read fails, or nothing is selected.
    private func capturedTextViaAccessibility(pid: pid_t) -> String? {
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 0.4)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeBitCast(focused, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, 0.4)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &value) == .success,
              let selected = value as? String else { return nil }
        let trimmed = selected.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func beginReplacementSession() {
        guard replacementApp == nil else { return }
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier != Bundle.main.bundleIdentifier, !app.isTerminated else { return }
        replacementApp = app
        replacementClipboard = snapshotPasteboard()
        replacementOriginalChangeCount = pasteboard.changeCount
        replacementSourceText = ""
        replacementGeneration += 1
        let generation = replacementGeneration
        suppressClipboardCapture(expectedChanges: 2)
        postKey(CGKeyCode(kVK_ANSI_A), modifiers: .maskCommand)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            guard self.replacementGeneration == generation,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
                self.cancelReplacement()
                return
            }
            self.postKey(CGKeyCode(kVK_ANSI_C), modifiers: .maskCommand)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                guard self.replacementGeneration == generation else { return }
                let capturedChangeCount = self.pasteboard.changeCount
                let text = (self.pasteboard.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                self.restorePasteboard(self.replacementClipboard)
                guard capturedChangeCount != self.replacementOriginalChangeCount, !text.isEmpty else {
                    self.cancelReplacement()
                    return
                }
                self.replacementSourceText = text
                self.prefetchReplacementResults(text, generation: generation)
                self.showReplacementPicker()
            }
        }
    }

    private func prefetchReplacementResults(_ text: String, generation: Int) {
        let engine = AIEngine.shared
        let prompts = engine.selectionPrompts
        replacementResults = prompts.map { AIResult(id: $0.id, title: $0.name, icon: $0.icon, status: "pending", text: "", error: "") }
        // The picker answers on the engine's answering provider - never a
        // web site - so its gate is the answering provider's own reason.
        // An unavailable provider shows the sentence in every card instead
        // of prefetching into failures the user cannot read.
        if let reason = engine.answeringUnavailabilityReason() {
            for prompt in prompts {
                updateReplacementResult(prompt.id, status: "error", text: "", error: reason)
            }
            return
        }
        for prompt in prompts {
            Task {
                do {
                    let result = try await engine.complete(user: prompt.filled(with: text), timeout: 120)
                    await MainActor.run {
                        guard self.replacementGeneration == generation else { return }
                        self.updateReplacementResult(prompt.id, status: result.isEmpty ? "error" : "ready", text: result,
                                                     error: result.isEmpty ? "No result returned" : "")
                    }
                } catch {
                    await MainActor.run {
                        guard self.replacementGeneration == generation else { return }
                        self.updateReplacementResult(prompt.id, status: "error", text: "", error: error.localizedDescription)
                    }
                }
            }
        }
    }

    private func updateReplacementResult(_ id: String, status: String, text: String, error: String) {
        guard let index = replacementResults.firstIndex(where: { $0.id == id }) else { return }
        replacementResults[index].status = status
        replacementResults[index].text = text
        replacementResults[index].error = error
        syncReplacementModel()
        if replacementPendingChoice == id, status == "ready" { applyReplacement(text) }
    }

    private func showReplacementPicker() {
        closeResultPanel()
        let model = SelectionReplacementModel(results: replacementResults)
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 760, height: 540),
                            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = "Choose AI Replacement"
        panel.delegate = self
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentViewController = NSHostingController(rootView: SelectionReplacementView(model: model,
            onChoose: { [weak self] id in self?.chooseReplacement(id) },
            onCancel: { [weak self] in self?.cancelReplacement() }))
        replacementPickerModel = model
        replacementPickerPanel = panel
        let screen = NSScreen.main?.visibleFrame ?? .zero
        panel.setFrameOrigin(NSPoint(x: screen.midX - 380, y: screen.midY - 270))
        panel.makeKeyAndOrderFront(nil)
        syncReplacementModel()
    }

    private var replacementPickerPanel: NSPanel? {
        get { replacementPanelStorage }
        set { replacementPanelStorage = newValue }
    }
    private var replacementPanelStorage: NSPanel?
    private var replacementPickerModel: SelectionReplacementModel?

    private func syncReplacementModel() {
        replacementPickerModel?.results = replacementResults
    }

    private func chooseReplacement(_ id: String) {
        guard let result = replacementResults.first(where: { $0.id == id }) else { return }
        if result.status == "ready" { applyReplacement(result.text) }
        else if result.status == "pending" { replacementPendingChoice = id }
        else { NSSound.beep() }
    }

    private func applyReplacement(_ text: String) {
        guard let app = replacementApp, !app.isTerminated else { cancelReplacement(); return }
        replacementPickerPanel?.orderOut(nil)
        app.activate(options: [])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
                self.cancelReplacement()
                return
            }
            self.pasteboard.clearContents()
            ClipboardHistoryService.shared.ignoreNextChange(upTo: self.pasteboard.changeCount)
            self.pasteboard.setString(text, forType: .string)
            ClipboardHistoryService.shared.ignoreNextChange(upTo: self.pasteboard.changeCount)
            self.postKey(CGKeyCode(kVK_ANSI_A), modifiers: .maskCommand)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                self.postKey(CGKeyCode(kVK_ANSI_V), modifiers: .maskCommand)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.restorePasteboard(self.replacementClipboard)
                self.cancelReplacement()
            }
        }
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === replacementPickerPanel {
            cancelReplacement()
        } else if let window = notification.object as? NSWindow, window === resultPanel {
            resultPanel = nil
            resultModel = nil
        }
    }

    private func cancelReplacement() {
        replacementGeneration += 1
        replacementPendingChoice = nil
        replacementApp = nil
        replacementSourceText = ""
        replacementPickerPanel?.orderOut(nil)
        replacementPickerPanel = nil
        replacementPickerModel = nil
    }
}

/// Clicks on this panel must not activate Sadoyo. The toolbar sits over a
/// selection made in another app, and WebKit-class views drop their selection
/// the moment the app is deactivated: an activating panel erased the very
/// selection its buttons act on, so Copy and the read actions saw nothing.
/// This is the Radial Menu's arrangement: an OverlayPanel with
/// `.nonactivatingPanel`, key-capable for its own controls, focus-neutral.
private final class FloatingActionPanel: OverlayPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private struct SelectionToolbarView: View {
    let expanded: Bool
    /// The engine's prompt library, rendered as the toolbar's AI group.
    let aiPrompts: [AISelectionPrompt]
    let onHover: (Bool) -> Void
    let onDismiss: () -> Void
    let onAction: (String) -> Void

    @State private var hoveredActions: Set<String> = []
    @State private var compactButtonHovered = false

    private struct ToolbarButton: Identifiable { let icon: String; let title: String; let action: String; var id: String { action } }
    private var groups: [[ToolbarButton]] {
        [
            [
                ToolbarButton(icon: "📋", title: "Copy", action: "copy"),
                ToolbarButton(icon: "✂️", title: "Cut", action: "cut"),
                ToolbarButton(icon: "↗️", title: "Open Link", action: "open-link")
            ],
            [
                ToolbarButton(icon: "🔀", title: "AI Provider", action: "translation-provider")
            ] + aiPrompts.map {
                ToolbarButton(icon: $0.icon, title: $0.name, action: "custom-\($0.id)")
            },
            [
                ToolbarButton(icon: "🔍", title: "Google", action: "web-google"),
                ToolbarButton(icon: "📚", title: "Youdao", action: "web-youdaonew"),
                ToolbarButton(icon: "📕", title: "Xiaohongshu", action: "web-xiaohonghsu"),
                ToolbarButton(icon: "▶️", title: "YouTube", action: "web-youtube"),
                ToolbarButton(icon: "📔", title: "Youdao Legacy", action: "web-youdaoold")
            ]
        ]
    }

    var body: some View {
        HStack(spacing: 3) {
            if expanded {
                ForEach(groups.indices, id: \.self) { groupIndex in
                    if groupIndex > 0 {
                        RoundedRectangle(cornerRadius: 1)
                            .fill(.primary.opacity(0.16))
                            .frame(width: 1, height: 22)
                            .padding(.horizontal, 3)
                    }
                    ForEach(groups[groupIndex]) { item in
                        Button { onAction(item.action) } label: {
                            Text(item.icon)
                                .font(.system(size: 18))
                                .frame(width: 30, height: 31)
                                .background(hoveredActions.contains(item.action) ? Color.primary.opacity(0.14) : .clear,
                                            in: RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                        .onHover { hovering in
                            if hovering { hoveredActions.insert(item.action) }
                            else { hoveredActions.remove(item.action) }
                        }
                        .help(item.title)
                    }
                }
            } else {
                Button(action: onDismiss) {
                    Text("🧩")
                        .font(.system(size: 20))
                        .frame(width: 38, height: 38)
                        .background(compactButtonHovered ? Color.primary.opacity(0.14) : .clear,
                                    in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .onHover { compactButtonHovered = $0 }
                .help("Show selection actions")
            }
        }
        .padding(5)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.primary.opacity(0.12), lineWidth: 1))
        .onHover(perform: onHover)
        .fixedSize()
    }
}

private final class SelectionResultModel: ObservableObject {
    @Published var title: String
    @Published var text: String
    init(title: String, text: String) { self.title = title; self.text = text }
}

private struct SelectionAIResultView: View {
    @ObservedObject var model: SelectionResultModel
    let onCopy: () -> Void
    let onFollowup: (String) -> Void
    let onClose: () -> Void
    @State private var followup = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(model.title).font(.headline)
                Spacer()
                Button("Copy") { onCopy() }
                Button("Close", action: onClose)
            }
            ScrollView {
                Text(model.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                TextField("Follow-up instruction", text: $followup)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { sendFollowup() }
                Button("Send") { sendFollowup() }.disabled(followup.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .frame(minWidth: 580, minHeight: 460)
    }

    private func sendFollowup() {
        let value = followup.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        followup = ""
        onFollowup(value)
    }
}

private final class SelectionReplacementModel: ObservableObject {
    @Published var results: [SelectionToolbarService.AIResult]
    init(results: [SelectionToolbarService.AIResult]) { self.results = results }
}

private struct SelectionReplacementView: View {
    @ObservedObject var model: SelectionReplacementModel
    let onChoose: (String) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Choose an AI replacement").font(.headline)
                Spacer()
                Button("Cancel", action: onCancel)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(model.results) { result in
                    Button { onChoose(result.id) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(result.icon).font(.title2)
                                Text(result.title).font(.headline)
                                Spacer()
                                Text(result.status == "ready" ? "Ready" : result.status == "pending" ? "Working…" : "Error")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Text(result.text.isEmpty ? (result.error.isEmpty ? "Generating preview…" : result.error) : result.text)
                                .font(.system(size: 12))
                                .lineLimit(5)
                                .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
                        }
                        .padding(12)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .disabled(result.status == "error")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(minWidth: 720, minHeight: 500)
        .onExitCommand(perform: onCancel)
    }
}
