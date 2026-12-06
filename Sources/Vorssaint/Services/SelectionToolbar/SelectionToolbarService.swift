// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import Combine
import CoreGraphics
import Foundation

/// What the AI surface shows, in the order the user walks through it.
enum SelectionToolbarAIModel: Equatable {
    /// Which provider to ask.
    case providers([SelectionToolbarSupport.Provider])
    /// Which prompt to send to that provider.
    case prompts(provider: SelectionToolbarSupport.Provider, prompts: [SelectionToolbarSupport.Prompt])
    /// A request is in flight. The name is the provider's, never its key.
    case working(providerName: String)
    /// An answer, the provider and model that produced it, and whether the
    /// user's clipboard was put back after the capture. The words are the page's
    /// and the panel's, in `SelectionToolbarStrings`: this carries the fact.
    case result(answer: String, providerName: String, modelName: String, restored: Bool)
    /// A failure, in words with no endpoint detail and no credential.
    case failed(reason: String)
    /// The prompt went to a web page instead, the rule for a provider that is
    /// not configured or did not answer: `destination` is the page's host, and
    /// `reason` is the provider's own failure in words. `pasted` is true once
    /// the keystrokes that send the prompt have been posted; until then the
    /// page is opening and the user may have to paste it themselves.
    case handedOff(destination: String, reason: String, pasted: Bool)
}

/// The floating text-selection toolbar.
///
/// A left drag of at least four points ends, and 0.12 seconds later a pill
/// appears at the pointer. It stays three seconds, the countdown pausing while
/// the pointer is on it. It is a 48 by 49.6 window drawn as a 41.6 pill, and it
/// grows into its bar of buttons after 0.6 seconds of hover. Every action asks
/// the app that owns the selection for the text, by copying, and the panel is
/// gone before that keystroke is posted.
///
/// Two taps, no more: one listening tap on the left mouse button, which is the
/// only way to see a drag in another app (a local monitor sees this app's own
/// events and nothing else), and one filter tap on key down for the replace
/// mode's Ctrl+V, which has to be able to stop that keystroke reaching the app
/// underneath. Both are refused, and said, when Accessibility is missing, and
/// both are torn down by `suspend()`.
///
/// Nothing here is on screen without a reason: the pill reports an empty result
/// as empty, a copy that produced nothing as nothing, a refusal of a secret as
/// a refusal, and a provider that did not answer as a provider that did not
/// answer.
final class SelectionToolbarService: ObservableObject {
    static let shared = SelectionToolbarService()

    // MARK: - Published state

    /// True while the taps are in the event chain.
    @Published private(set) var isRunning = false
    /// Set when the feature wants its taps and Accessibility is not granted, so
    /// the page can say what is missing instead of leaving a switch that
    /// appears to do nothing.
    @Published private(set) var accessibilityMissing = false
    /// Set when a drag ended, the settings allow a panel, and the panel was
    /// refused: secure input, Cleaning Mode, a switched-away session.
    @Published private(set) var refusal = SelectionToolbarRefusal.none
    @Published private(set) var content = SelectionToolbarSupport.Content()
    @Published private(set) var pillVisible = false
    @Published private(set) var ai: SelectionToolbarAIModel?
    @Published private(set) var replacementModel = SelectionToolbarReplacement.Model()
    @Published private(set) var testState: [UUID: SelectionToolbarTestOutcome] = [:]
    @Published private(set) var testingID: UUID?
    /// The last capture's outcome, in words, for the page's own status line.
    @Published private(set) var captureNote = ""

    // MARK: - Parts

    private let pill = SelectionToolbarPanelController()
    private let answerPanel = SelectionToolbarPanelController()
    private let replacementPanel = SelectionToolbarPanelController()
    private let capture = SelectionToolbarCapture()
    private let replacement = SelectionToolbarReplacement()
    private let client = SelectionToolbarAIClient()
    private let testClient = SelectionToolbarAIClient()

    private var mouseTap: CFMachPort?
    private var mouseSource: CFRunLoopSource?
    private var keyTap: CFMachPort?
    private var keySource: CFRunLoopSource?
    private var observers: [NSObjectProtocol] = []
    private var cancellables: Set<AnyCancellable> = []

    /// The drag being watched. Read on the tap's thread, so it is guarded.
    private var dragOrigin: CGPoint?
    private var dragDistance: CGFloat = 0
    private var originPID: pid_t = 0
    private var tapLock = NSLock()

    private var expiryWork: DispatchWorkItem?
    private var expandWork: DispatchWorkItem?
    private var showWork: DispatchWorkItem?
    private var shownAt: TimeInterval = 0
    private var elapsedBeforeHover: TimeInterval = 0
    private var hovering = false
    private var lastFrame = CGRect.zero

    /// The request the answer panel is showing, so Retry can send it again.
    private var lastRequest: (provider: SelectionToolbarSupport.Provider, prompt: String)?
    /// The bar action the panel is answering for, so Retry can ask the same
    /// question of the selection, the provider, and the page all over again.
    private var lastAction: String?
    /// Whether the last capture put the user's clipboard back, for the answer
    /// panel's own line about the clipboard.
    private var lastCaptureRestored = true

    private init() {}

    // MARK: - Lifecycle

    /// Puts the feature in the state the settings describe: taps in, taps out,
    /// panel contents rebuilt. Called at launch, on every change to the
    /// feature's own keys, and when a login session comes back.
    func syncWithPreferences() {
        let defaults = UserDefaults.standard
        let enabled = AppFeature.selectionToolbar.isAvailable
            && defaults.bool(forKey: DefaultsKey.selectionToolbarEnabled)
        content = Self.buildContent(defaults: defaults)
        guard enabled else {
            suspend()
            accessibilityMissing = false
            refusal = .none
            return
        }
        guard AXIsProcessTrusted() else {
            // A tap cannot be created without Accessibility. Refuse and say so:
            // never poll for a grant, and never create a tap that the system
            // will disable on the first event it cannot deliver.
            suspend()
            accessibilityMissing = true
            return
        }
        accessibilityMissing = false
        installMouseTap()
        syncReplaceModeTap(defaults: defaults)
        installObservers()
        observeReplacement()
        isRunning = mouseTap != nil
    }

    /// Tears everything down: taps, timers, panels, requests. Called when the
    /// feature is switched off, when Cleaning Mode starts, when the app is
    /// torn down, and when the login session is switched away.
    func suspend() {
        removeMouseTap()
        removeKeyTap()
        removeObservers()
        cancelTimers()
        pill.removeImmediately()
        answerPanel.removeImmediately()
        replacementPanel.removeImmediately()
        client.invalidate()
        testClient.invalidate()
        capture.stop()
        SelectionToolbarWebHandoff.shared.cancel()
        replacement.cancel()
        lastRequest = nil
        lastAction = nil
        pillVisible = false
        hovering = false
        content.expanded = false
        content.selectedText = ""
        ai = nil
        isRunning = false
    }

    // MARK: - Contents

    private static func buildContent(defaults: UserDefaults) -> SelectionToolbarSupport.Content {
        let layout = SelectionToolbarSupport.layout(
            cutEnabled: defaults.object(forKey: DefaultsKey.selectionToolbarCutEnabled) as? Bool ?? true,
            openLinkEnabled: defaults.object(forKey: DefaultsKey.selectionToolbarOpenLinkEnabled) as? Bool ?? true,
            aiMenuEnabled: defaults.object(forKey: DefaultsKey.selectionToolbarAIMenuEnabled) as? Bool ?? true,
            customAIEnabled: defaults.object(forKey: DefaultsKey.selectionToolbarCustomAIEnabled) as? Bool ?? true,
            webSearchEnabled: defaults.object(forKey: DefaultsKey.selectionToolbarWebSearchEnabled) as? Bool ?? true,
            prompts: SelectionToolbarSupport.customPrompts
        )
        var built = SelectionToolbarSupport.Content()
        built.groups = layout.groups
        built.actions = layout.actions
        return built
    }

    /// The providers the user listed, with the defaults' first-run entry added
    /// when nothing is stored yet. The stored string is one JSON list, and a
    /// provider's key is one field of it: see the page's own copy on where a key
    /// lives.
    func providers() -> [SelectionToolbarSupport.Provider] {
        let stored = UserDefaults.standard.string(forKey: DefaultsKey.selectionToolbarProviders) ?? ""
        let decoded = SelectionToolbarSupport.providers(json: stored)
        if !decoded.isEmpty { return decoded }
        return [SelectionToolbarSupport.defaultProvider()]
    }

    private func enabledProviders() -> [SelectionToolbarSupport.Provider] {
        providers().filter { $0.enabled }
    }

    // MARK: - Mouse tap

    private static let mouseMask: CGEventMask = [
        CGEventType.leftMouseDown, CGEventType.leftMouseDragged, CGEventType.leftMouseUp,
    ].reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }

    private static let keyMask: CGEventMask = CGEventMask(1 << CGEventType.keyDown.rawValue)

    private func installMouseTap() {
        guard mouseTap == nil else { return }
        guard let tap = CGEvent.tapCreate(tap: .cghidEventTap,
                                          place: .headInsertEventTap,
                                          options: .listenOnly,
                                          eventsOfInterest: Self.mouseMask,
                                          callback: { _, type, event, userInfo in
                                              guard let userInfo else { return Unmanaged.passUnretained(event) }
                                              let service = Unmanaged<SelectionToolbarService>
                                                  .fromOpaque(userInfo).takeUnretainedValue()
                                              service.handleMouse(type: type, event: event)
                                              return Unmanaged.passUnretained(event)
                                          },
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            accessibilityMissing = true
            isRunning = false
            return
        }
        mouseTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        mouseSource = source
        if let source { PointerTapRunLoop.add(source) }
        CGEvent.tapEnable(tap: tap, enable: true)
        isRunning = true
    }

    private func removeMouseTap() {
        if let source = mouseSource {
            PointerTapRunLoop.remove(source, invalidating: mouseTap)
        } else if let tap = mouseTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        mouseSource = nil
        mouseTap = nil
    }

    private func handleMouse(type: CGEventType, event: CGEvent) {
        let point = event.location
        switch type {
        case .leftMouseDown:
            tapLock.lock()
            dragOrigin = point
            dragDistance = 0
            let front = NSWorkspace.shared.frontmostApplication
            originPID = front?.processIdentifier ?? 0
            tapLock.unlock()
            DispatchQueue.main.async { [weak self] in
                self?.handlePointerDown(at: point)
            }
        case .leftMouseDragged:
            tapLock.lock()
            if let origin = dragOrigin {
                dragDistance = max(dragDistance, SelectionToolbarSupport.dragDistance(from: origin, to: point))
            }
            tapLock.unlock()
        case .leftMouseUp:
            tapLock.lock()
            let didDrag = SelectionToolbarSupport.dragDidTrigger(distance: dragDistance)
            dragOrigin = nil
            dragDistance = 0
            tapLock.unlock()
            guard didDrag else { return }
            DispatchQueue.main.async { [weak self] in
                self?.scheduleShow()
            }
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // The system stopped delivering to this tap. Say so, and let the
            // next preference sync put it back; never spin trying to re-arm it.
            DispatchQueue.main.async { [weak self] in
                self?.isRunning = false
                self?.accessibilityMissing = true
            }
        default:
            break
        }
    }

    /// A click outside the pill is the end of the pill, the same way the
    /// spoon's pointer polling hid it on leaving. A click on it is handled by
    /// the panel's own buttons.
    ///
    /// The tap reports the point in the top-left space the drag is measured in;
    /// the panel's frame is AppKit's, counted from the bottom. The point is
    /// converted here, on the main thread, where the screen list is read.
    private func handlePointerDown(at pointer: CGPoint) {
        guard pillVisible else { return }
        let top = NSScreen.screens.map { $0.frame.maxY }.max() ?? 0
        let point = CGPoint(x: pointer.x, y: top - pointer.y)
        guard !pill.frame.contains(point) else { return }
        hidePill()
    }

    // MARK: - Keyboard tap, replace mode

    private func syncReplaceModeTap(defaults: UserDefaults) {
        let wanted = defaults.object(forKey: DefaultsKey.selectionToolbarReplaceModeEnabled) as? Bool ?? false
        if wanted {
            installKeyTap()
        } else {
            removeKeyTap()
            replacement.cancel()
            replacementPanel.removeImmediately()
        }
    }

    private func installKeyTap() {
        guard keyTap == nil else { return }
        guard let tap = CGEvent.tapCreate(tap: .cghidEventTap,
                                          place: .headInsertEventTap,
                                          options: .defaultTap,
                                          eventsOfInterest: Self.keyMask,
                                          callback: { _, type, event, userInfo in
                                              guard let userInfo else { return Unmanaged.passUnretained(event) }
                                              let service = Unmanaged<SelectionToolbarService>
                                                  .fromOpaque(userInfo).takeUnretainedValue()
                                              return service.handleKey(type: type, event: event)
                                          },
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            accessibilityMissing = true
            return
        }
        keyTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        keySource = source
        if let source { PointerTapRunLoop.add(source) }
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func removeKeyTap() {
        if let source = keySource {
            PointerTapRunLoop.remove(source, invalidating: keyTap)
        } else if let tap = keyTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        keySource = nil
        keyTap = nil
    }

    /// Ctrl+V, and only Ctrl+V: the control key held, no command, no alternate,
    /// no shift, the V key. Anything else travels on untouched, and so does
    /// Ctrl+V while a session is already running, while input is secure, while
    /// Cleaning Mode is up, or with no provider: the keystroke belongs to the
    /// app underneath.
    private func handleKey(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        guard type == .keyDown else { return Unmanaged.passUnretained(event) }
        let flags = event.flags.intersection([.maskCommand, .maskAlternate, .maskShift, .maskControl])
        guard flags == .maskControl,
              event.getIntegerValueField(.keyboardEventKeycode) == Int(CGKeyCode(kVK_ANSI_V)) else {
            return Unmanaged.passUnretained(event)
        }
        let wantReplace = UserDefaults.standard
            .object(forKey: DefaultsKey.selectionToolbarReplaceModeEnabled) as? Bool ?? false
        guard wantReplace,
              !replacement.isActive,
              !IsSecureEventInputEnabled(),
              !CleaningModeManager.shared.isActive,
              !enabledProviders().isEmpty else { return Unmanaged.passUnretained(event) }
        DispatchQueue.main.async { [weak self] in
            self?.startReplacement()
        }
        // Swallow it: the field under the pointer must not also paste.
        return nil
    }

    private func startReplacement() {
        guard let provider = enabledProviders().first else { return }
        let prompts = UserDefaults.standard
            .object(forKey: DefaultsKey.selectionToolbarCustomAIEnabled) as? Bool ?? true
            ? SelectionToolbarSupport.customPrompts : []
        guard !prompts.isEmpty else { return }
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        hidePill()
        replacement.begin(originPID: pid, provider: provider, prompts: prompts)
    }

    // MARK: - Panel show and hide

    private func scheduleShow() {
        cancelShow()
        let work = DispatchWorkItem { [weak self] in
            self?.showPill()
        }
        showWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + SelectionToolbarSupport.showDelay, execute: work)
    }

    private func showPill() {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: DefaultsKey.selectionToolbarEnabled) as? Bool ?? false,
              !content.isEmpty else { return }
        if IsSecureEventInputEnabled() {
            refusal = .secureInput
            return
        }
        if CleaningModeManager.shared.isActive {
            refusal = .cleaningMode
            return
        }
        guard let placement = compactPillFrame() else {
            refusal = .noScreen
            return
        }
        refusal = .none
        lastFrame = placement
        content.expanded = false
        content.selectedText = ""
        content.hovered = false
        hovering = false
        elapsedBeforeHover = 0
        pillVisible = true
        pill.onHover = { [weak self] hovering in self?.setHovered(hovering) }
        pill.show(pillView(), frame: placement)
        startExpiry()
    }

    private func pillView() -> SelectionToolbarPillView {
        SelectionToolbarPillView(
            content: content,
            text: FeatureStrings.selectionToolbar(L10n.shared.language),
            onHover: { [weak self] hovering in self?.setHovered(hovering) },
            onAction: { [weak self] id in self?.perform(action: id) },
            onCompactTap: { [weak self] in self?.hidePill() }
        )
    }

    /// The compact pill's frame, on the pointer's screen, in AppKit coordinates.
    ///
    /// The drag is measured in a top-left space, which is how a downward drag
    /// reads as a positive distance; AppKit counts from the bottom. The pointer
    /// is converted into the top-left space whose zero is the top of the
    /// highest screen, the pure geometry runs there, and the answer is converted
    /// back. Only the compact pill is computed here: the bar is grown from the
    /// frame the pill is showing, not from a pointer that has moved onto it.
    private func compactPillFrame() -> CGRect? {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else {
            return nil
        }
        let top = NSScreen.screens.map { $0.frame.maxY }.max() ?? screen.frame.maxY
        let pointerTopLeft = CGPoint(x: pointer.x, y: top - pointer.y)
        let compact = SelectionToolbarSupport.compactFrame(pointer: pointerTopLeft,
                                                           screen: Self.topLeftSpace(screen, top: top))
        return SelectionToolbarSupport.cocoaFrame(compact, screenMaxY: top)
    }

    /// A screen's rect in the top-left space whose zero is `top`.
    private static func topLeftSpace(_ screen: NSScreen, top: CGFloat) -> CGRect {
        CGRect(x: screen.frame.minX,
               y: top - screen.frame.maxY,
               width: screen.frame.width,
               height: screen.frame.height)
    }

    private func setHovered(_ hovered: Bool) {
        guard pillVisible else { return }
        content.hovered = hovered
        if hovered == self.hovering { return }
        self.hovering = hovered
        let now = ProcessInfo.processInfo.systemUptime
        if hovered {
            // Pause the countdown, bank what the pill has spent, and start the
            // expansion timer.
            elapsedBeforeHover += max(0, now - shownAt)
            expiryWork?.cancel()
            expiryWork = nil
            expandWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.pillVisible, self.hovering, !self.content.expanded else { return }
                self.expand()
            }
            expandWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + SelectionToolbarSupport.expandHoverDelay,
                                          execute: work)
            return
        }
        // The pointer left. The expanded bar goes with it, as the spoon's
        // polling did: the window is ordered out, not shrunk back under a
        // pointer that is already somewhere else.
        expandWork?.cancel()
        expandWork = nil
        if content.expanded {
            hidePill()
            return
        }
        shownAt = ProcessInfo.processInfo.systemUptime
        startExpiry()
    }

    /// Grows the pill into the bar of actions, in place.
    ///
    /// The pointer is never consulted here. The expansion fires because the
    /// pointer is *on* the pill, so a frame recomputed from it would move the
    /// window out from under the pointer, the hover would end on the spot, and
    /// the bar would close in the moment it opened. The compact frame the pill
    /// was shown at is the anchor: the bar grows around its centre and keeps its
    /// top edge, so the pointer stays on the pill it is resting on.
    ///
    /// The content is rebuilt as well as the frame moved. `Content` is a value,
    /// so setting `expanded` publishes on the service and changes nothing else:
    /// the panel's SwiftUI tree is the one built when the pill was ordered out,
    /// and a window that grows around a compact trigger draws a compact trigger
    /// in a wide window, which is the pill with nowhere to go.
    private func expand() {
        guard let frame = expandedBarFrame() else { return }
        content.expanded = true
        pill.updateContent(pillView())
        pill.setFrame(frame)
    }

    /// The bar's window frame, grown from the compact frame the pill is showing:
    /// as wide as the buttons the user switched on, and clamped to the screen the
    /// pill is on, in the same top-left space `compactPillFrame()` runs in.
    private func expandedBarFrame() -> CGRect? {
        let compact = lastFrame
        guard compact.width > 1, compact.height > 1 else { return nil }
        guard let screen = screenFor(point: CGPoint(x: compact.midX, y: compact.midY)) else { return nil }
        let top = NSScreen.screens.map { $0.frame.maxY }.max() ?? screen.frame.maxY
        let barWidth = SelectionToolbarSupport.barWidth(groups: content.groups.map { group in
            group.map { $0.id }
        })
        let expanded = SelectionToolbarSupport.expandedFrame(compact: SelectionToolbarSupport.cocoaFrame(compact, screenMaxY: top),
                                                             barWidth: barWidth,
                                                             screen: Self.topLeftSpace(screen, top: top))
        return SelectionToolbarSupport.cocoaFrame(expanded, screenMaxY: top)
    }

    private func screenFor(point: CGPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
    }

    private func startExpiry() {
        expiryWork?.cancel()
        let remaining = SelectionToolbarSupport.remainingVisibleTime(
            elapsedBeforeHover: elapsedBeforeHover,
            sinceShow: 0
        )
        shownAt = ProcessInfo.processInfo.systemUptime
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.pillVisible, !self.hovering else { return }
            let spent = self.elapsedBeforeHover
                + max(0, ProcessInfo.processInfo.systemUptime - self.shownAt)
            if spent >= SelectionToolbarSupport.visibleTimeout {
                self.hidePill()
            } else {
                self.startExpiry()
            }
        }
        expiryWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining, execute: work)
    }

    private func hidePill() {
        cancelShow()
        expiryWork?.cancel()
        expiryWork = nil
        expandWork?.cancel()
        expandWork = nil
        guard pillVisible || pill.isVisible else { return }
        pillVisible = false
        hovering = false
        content.expanded = false
        content.hovered = false
        pill.dismiss()
    }

    private func cancelTimers() {
        cancelShow()
        expiryWork?.cancel()
        expiryWork = nil
        expandWork?.cancel()
        expandWork = nil
    }

    private func cancelShow() {
        showWork?.cancel()
        showWork = nil
    }

    // MARK: - Actions

    /// A button on the bar. The pill goes first, always: the synthetic copy
    /// must not land in this app's own window, and a button must not be
    /// clickable twice while a capture runs.
    func perform(action id: String) {
        let text = FeatureStrings.selectionToolbar(L10n.shared.language)
        hidePill()
        lastAction = id
        guard !capture.isRunning else {
            captureNote = text.emptyResultText
            return
        }
        switch id {
        case SelectionToolbarSupport.copyActionID:
            captureSelected(keepsPasteboard: true) { [weak self] result, route in
                if route == .accessibility {
                    Self.writeToPasteboard(result)
                }
                self?.captureNote = text.clipboardRestoreFooter
            }
        case SelectionToolbarSupport.cutActionID:
            captureSelected(keepsPasteboard: false) { [weak self] _, _ in
                self?.cutInOriginApp()
            }
        case SelectionToolbarSupport.openLinkActionID:
            captureSelected(keepsPasteboard: false) { result, _ in
                guard let url = SelectionToolbarSupport.linkURL(from: result) else { return }
                NSWorkspace.shared.open(url)
            }
        case SelectionToolbarSupport.aiMenuActionID:
            // The AI button opens its own panel at once. It is the one button
            // on the bar that does not need the selection to answer: the
            // provider list and the prompt list are this app's own, and the
            // text is asked for when a prompt is chosen. Gating it on the copy
            // made a failed capture swallow the whole AI flow, so the button
            // looked dead.
            showProviders()
        default:
            if SelectionToolbarSupport.isWebAction(id) {
                let sourceID = String(id.dropFirst("web.".count))
                captureSelected(keepsPasteboard: false) { result, _ in
                    guard let url = SelectionToolbarSupport.searchURL(sourceID: sourceID, text: result) else { return }
                    NSWorkspace.shared.open(url)
                }
                return
            }
            if SelectionToolbarSupport.isPromptAction(id) {
                let text = FeatureStrings.selectionToolbar(L10n.shared.language)
                captureSelected(keepsPasteboard: false) { [weak self] result, _ in
                    guard let self,
                          let prompt = SelectionToolbarSupport.prompt(forAction: id) else { return }
                    self.run(prompt: prompt, text: result)
                } onFail: { [weak self] reason in
                    // The prompt asked for text and none came. Say it in the
                    // panel, where the button's own surface is, rather than
                    // writing a line on a page the pointer has already left.
                    self?.ai = .failed(reason: Self.refusalWords(reason, text: text))
                    self?.presentAnswerPanel()
                }
                return
            }
        }
    }

    /// The capture, with its honest outcome written to the page's line.
    private func captureSelected(keepsPasteboard: Bool,
                                 then: @escaping (String, SelectionToolbarCapture.Route) -> Void) {
        captureSelected(keepsPasteboard: keepsPasteboard, then: then, onFail: nil)
    }

    /// The capture, with its honest outcome written to the page's line, and an
    /// optional answer for the capture that produced nothing.
    private func captureSelected(keepsPasteboard: Bool,
                                 then: @escaping (String, SelectionToolbarCapture.Route) -> Void,
                                 onFail: ((SelectionToolbarCapture.Reason) -> Void)?) {
        let text = FeatureStrings.selectionToolbar(L10n.shared.language)
        capture.run(originPID: originPID, keepsPasteboard: keepsPasteboard,
                    onText: { [weak self] result in
                        guard let self else { return }
                        // The text the panel acts on, kept for the steps that
                        // follow a capture: the provider, then the prompt.
                        self.content.selectedText = result.text
                        self.lastCaptureRestored = result.restored
                        self.captureNote = Self.captureWords(result, text: text)
                        then(result.text, result.route)
                    },
                    onFail: { [weak self] reason in
                        self?.captureNote = Self.refusalWords(reason, text: text)
                        onFail?(reason)
                    })
    }

    /// The capture's outcome in the page's own words. A copy that left the
    /// clipboard alone is said as the copy it is, not as a restore.
    private static func captureWords(_ result: SelectionToolbarCapture.Result,
                                     text: SelectionToolbarStrings) -> String {
        if result.route == .accessibility { return text.accessibility }
        return result.restored ? text.clipboardRestoreFooter : text.emptyResultText
    }

    /// Why a capture produced nothing, in the page's own words. Nothing here
    /// claims a selection that was never read.
    private static func refusalWords(_ reason: SelectionToolbarCapture.Reason,
                                     text: SelectionToolbarStrings) -> String {
        switch reason {
        case .noKeystroke: return text.accessibility
        case .concealed: return text.privacyFooter
        case .noChange, .noSelection, .cancelled, .busy, .notText: return text.noSelectionText
        }
    }

    /// The cut, sent to the app that owns the selection: the pill is gone, so
    /// the keystroke has an app to land in.
    private func cutInOriginApp() {
        guard let app = NSRunningApplication(processIdentifier: originPID) else { return }
        app.activate(options: [])
        DispatchQueue.main.asyncAfter(deadline: .now() + SelectionToolbarSupport.captureKeystrokeDelay) {
            SelectionToolbarKeystrokes.command(SelectionToolbarKeystrokes.cutKey, duration: 0.08)
        }
    }

    /// Text the user asked to be copied, written by this app. The source mark
    /// is the app's own, so its clipboard history can attribute the copy.
    static func writeToPasteboard(_ text: String) {
        GeneralPasteboardAccess.shared.async {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.declareVorssaintSource()
            pasteboard.setString(text, forType: .string)
        }
    }

    // MARK: - AI flow

    private func showProviders() {
        let enabled = enabledProviders()
        guard !enabled.isEmpty else {
            // The rule: a provider that is not configured is not an answer. The
            // prompt the user is reaching for is sent to the web page instead.
            showProvidersMissing()
            return
        }
        ai = .providers(enabled)
        presentAnswerPanel()
    }

    /// The AI panel with no provider to list. The panel is shown rather than
    /// suppressed, so the ✨ button always has a surface, and the words on it
    /// say what is missing.
    private func showProvidersMissing() {
        ai = .failed(reason: SelectionToolbarSupport.failureReason(.noProvider))
        presentAnswerPanel()
    }

    /// A provider chosen: the prompts that can be sent to it.
    ///
    /// The prompt switch governs the prompt buttons on the bar, not this list:
    /// a user who reached the AI panel by its own button has asked for a prompt,
    /// and a list with nothing in it would be a dead end.
    func choose(provider id: UUID) {
        guard let provider = providers().first(where: { $0.id == id }), provider.enabled else { return }
        ai = .prompts(provider: provider, prompts: SelectionToolbarSupport.customPrompts)
        presentAnswerPanel()
    }

    /// A prompt chosen: the request. A new request cancels the one in flight,
    /// so two answers never land on one panel.
    ///
    /// The text is asked for here when the panel was reached without a capture,
    /// which is the normal path from the ✨ button: the provider list and the
    /// prompt list need no text, so the selection is collected the moment a
    /// prompt is pressed. The capture hands the keyboard back to the app that
    /// owns the selection, so the panel can stay open while it asks.
    func choose(prompt id: String) {
        guard case .prompts(let provider, _) = ai,
              let prompt = SelectionToolbarSupport.prompt(id: id) else { return }
        let text = FeatureStrings.selectionToolbar(L10n.shared.language)
        let held = SelectionToolbarSupport.sanitizedSelectedText(content.selectedText)
        guard held.isEmpty else {
            run(provider: provider, prompt: prompt, text: held)
            return
        }
        captureSelected(keepsPasteboard: false) { [weak self] captured, _ in
            self?.run(provider: provider, prompt: prompt, text: captured)
        } onFail: { [weak self] reason in
            self?.ai = .failed(reason: Self.refusalWords(reason, text: text))
            self?.presentAnswerPanel()
        }
    }

    private func run(prompt: SelectionToolbarSupport.Prompt, text: String) {
        let clean = SelectionToolbarSupport.sanitizedSelectedText(text)
        let rendered = SelectionToolbarSupport.renderPrompt(template: prompt.template, text: clean)
        guard let provider = enabledProviders().first else {
            // No provider at all: the web page answers the prompt instead.
            handOffToWeb(rendered: rendered, reason: .noProvider)
            return
        }
        run(provider: provider, prompt: prompt, text: clean)
    }

    private func run(provider: SelectionToolbarSupport.Provider,
                     prompt: SelectionToolbarSupport.Prompt,
                     text: String) {
        let clean = SelectionToolbarSupport.sanitizedSelectedText(text)
        guard !clean.isEmpty else {
            ai = .failed(reason: SelectionToolbarSupport.failureReason(.noContent))
            presentAnswerPanel()
            return
        }
        // The privacy line: text that reads like a credential, to a server that
        // is not this machine, is not sent. Nothing is trimmed, masked or
        // guessed at: the request is refused.
        if !SelectionToolbarSupport.isLoopback(endpoint: provider.endpoint),
           ClipboardHistorySensitiveText.looksSensitive(clean) {
            ai = .failed(reason: FeatureStrings.selectionToolbar(L10n.shared.language).privacyFooter)
            presentAnswerPanel()
            return
        }
        let rendered = SelectionToolbarSupport.renderPrompt(template: prompt.template, text: clean)
        content.selectedText = clean
        lastRequest = (provider, rendered)
        ai = .working(providerName: provider.name)
        presentAnswerPanel()
        client.request(provider: provider, prompt: rendered) { [weak self] outcome in
            guard let self else { return }
            switch outcome {
            case .text(let answer):
                self.ai = .result(answer: answer,
                                  providerName: provider.name,
                                  modelName: provider.model,
                                  restored: self.lastCaptureRestored)
            case .failure(let failure):
                // The rule: a provider that is not there, is not an address,
                // is disconnected, answered with an error, or answered with
                // something that is not a reply does not get the last word.
                // The prompt goes to the web page instead. A request the user
                // cancelled is theirs, and nothing is opened for it.
                if SelectionToolbarSupport.fallsBackToWeb(failure) {
                    self.handOffToWeb(rendered: rendered, reason: failure)
                    return
                }
                self.ai = .failed(reason: SelectionToolbarSupport.failureReason(failure))
            }
            self.presentAnswerPanel()
        }
    }

    // MARK: - The web handoff
    //
    // The spoon kept its web route beside its local model, and used it without
    // being asked. This app applies the same rule as the answer to a provider
    // that is missing or failing: the same prompt, on the pasteboard, in the
    // user's own browser, pasted and sent for them.

    /// True when the handoff is switched on. It is on by default, because the
    /// rule is the point of the AI buttons for a user with no local server.
    private static func webFallbackEnabled() -> Bool {
        UserDefaults.standard.object(forKey: DefaultsKey.selectionToolbarWebFallbackEnabled) as? Bool ?? true
    }

    /// The address the handoff opens, as the user typed it. Empty means the
    /// built-in page.
    private static func webFallbackAddress() -> String {
        UserDefaults.standard.string(forKey: DefaultsKey.selectionToolbarWebFallbackURL) ?? ""
    }

    /// Sends the finished prompt `rendered` to the web page, because `reason`
    /// says the provider could not.
    ///
    /// The privacy line is the same one the provider request carries: the page
    /// is not this Mac, so text that reads like a credential is refused, not
    /// sent. A handoff that is switched off, refused, or has no address to open
    /// reports the provider's own failure, which is the true thing to say.
    private func handOffToWeb(rendered: String, reason: SelectionToolbarSupport.Failure) {
        let strings = FeatureStrings.selectionToolbar(L10n.shared.language)
        let clean = SelectionToolbarSupport.sanitizedSelectedText(rendered)
        guard !clean.isEmpty else {
            ai = .failed(reason: SelectionToolbarSupport.failureReason(.noContent))
            presentAnswerPanel()
            return
        }
        guard Self.webFallbackEnabled() else {
            ai = .failed(reason: SelectionToolbarSupport.failureReason(reason))
            presentAnswerPanel()
            return
        }
        guard let url = SelectionToolbarSupport.webFallbackURL(Self.webFallbackAddress()) else {
            ai = .failed(reason: SelectionToolbarSupport.failureReason(.invalidEndpoint))
            presentAnswerPanel()
            return
        }
        if ClipboardHistorySensitiveText.looksSensitive(clean) {
            ai = .failed(reason: strings.privacyFooter)
            presentAnswerPanel()
            return
        }
        let destination = url.host ?? url.absoluteString
        let words = SelectionToolbarSupport.failureReason(reason)
        // Say it is opening before it opens: the page is a browser, and a
        // browser takes seconds. The line changes when the paste is posted.
        ai = .handedOff(destination: destination, reason: words, pasted: false)
        presentAnswerPanel()
        SelectionToolbarWebHandoff.shared.open(url: url, text: clean) { [weak self] posted in
            guard let self else { return }
            if case .handedOff(let held, let reason, _) = self.ai, held == destination, reason == words {
                self.ai = .handedOff(destination: held, reason: reason, pasted: posted)
            }
            self.presentAnswerPanel()
        }
    }

    private func presentAnswerPanel() {
        guard let model = ai else {
            answerPanel.dismiss()
            return
        }
        let text = FeatureStrings.selectionToolbar(L10n.shared.language)
        let view = SelectionToolbarAIView(
            model: model,
            text: text,
            onProvider: { [weak self] id in self?.choose(provider: id) },
            onPrompt: { [weak self] id in self?.choose(prompt: id) },
            onCopy: { [weak self] in self?.copyAnswer() },
            onReplace: { [weak self] in self?.replaceWithAnswer() },
            onRetry: { [weak self] in self?.retry() },
            onClose: { [weak self] in self?.closeAI() }
        )
        if answerPanel.isVisible {
            answerPanel.update(view)
            return
        }
        let size = CGSize(width: 448, height: 320)
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else {
            answerPanel.show(view, frame: CGRect(origin: pointer, size: size), animated: false)
            return
        }
        let visible = screen.visibleFrame
        var origin = CGPoint(x: pointer.x - size.width / 2, y: pointer.y - size.height - 16)
        origin.x = min(max(origin.x, visible.minX + 12), visible.maxX - size.width - 12)
        origin.y = min(max(origin.y, visible.minY + 12), visible.maxY - size.height - 12)
        answerPanel.show(view, frame: CGRect(origin: origin, size: size))
        answerPanel.refit()
    }

    func closeAI() {
        client.cancel()
        SelectionToolbarWebHandoff.shared.cancel()
        lastRequest = nil
        ai = nil
        answerPanel.dismiss()
    }

    /// The panel's own “try again”: the same bar action asked over, from the
    /// selection to the provider to the page, and the one request the panel is
    /// showing when no bar action is behind it.
    func retry() {
        if let id = lastAction {
            perform(action: id)
            return
        }
        guard let last = lastRequest else { return }
        ai = .working(providerName: last.provider.name)
        presentAnswerPanel()
        client.request(provider: last.provider, prompt: last.prompt) { [weak self] outcome in
            guard let self else { return }
            switch outcome {
            case .text(let answer):
                self.ai = .result(answer: answer,
                                  providerName: last.provider.name,
                                  modelName: last.provider.model,
                                  restored: self.lastCaptureRestored)
            case .failure(let failure):
                if SelectionToolbarSupport.fallsBackToWeb(failure) {
                    self.handOffToWeb(rendered: last.prompt, reason: failure)
                    return
                }
                self.ai = .failed(reason: SelectionToolbarSupport.failureReason(failure))
            }
            self.presentAnswerPanel()
        }
    }

    /// The answer, copied as an ordinary user copy: the history may record it,
    /// because the user asked for it.
    func copyAnswer() {
        guard case .result(let answer, _, _, _) = ai, !answer.isEmpty else { return }
        Self.writeToPasteboard(answer)
        closeAI()
    }

    /// The answer, pasted over the field that is focused, replacing what is in
    /// it. The transient paste owns the snapshot, the restore and the history
    /// suppression, and the select-all goes in just before its keystroke so the
    /// field's own text is what is replaced.
    ///
    /// The panel is ordered out with no fade, and the app that owns the text is
    /// put back in front, before the paste is asked for: this panel can become
    /// key, so a window still fading out at the top of the screen is a window
    /// the synthetic keystrokes could land in.
    func replaceWithAnswer() {
        guard case .result(let answer, _, _, _) = ai, !answer.isEmpty else { return }
        closeAI()
        answerPanel.removeImmediately()
        handFocusToOriginApp()
        _ = TransientPaste.shared.paste(answer, willPostShortcut: {
            SelectionToolbarKeystrokes.command(SelectionToolbarKeystrokes.selectAllKey, duration: 0.04)
        })
    }

    /// Gives the keyboard to the application that owned the selection, when this
    /// app is the one standing in front of it. Every synthetic keystroke this
    /// feature sends needs an app to land in, and a bar that can become key is
    /// an app that can be in the way.
    private func handFocusToOriginApp() {
        let own = ProcessInfo.processInfo.processIdentifier
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        guard originPID > 0, originPID != own, front == own,
              let app = NSRunningApplication(processIdentifier: originPID) else { return }
        app.activate(options: [])
    }

    // MARK: - Replace mode, the panel side

    private func observeReplacement() {
        guard cancellables.isEmpty else { return }
        replacement.$model
            .receive(on: DispatchQueue.main)
            .sink { [weak self] model in
                self?.replacementModel = model
                self?.presentReplacementPanel(model)
            }
            .store(in: &cancellables)
    }

    private func presentReplacementPanel(_ model: SelectionToolbarReplacement.Model) {
        let text = FeatureStrings.selectionToolbar(L10n.shared.language)
        let view = SelectionToolbarReplacementView(
            model: model,
            text: text,
            onSelect: { [weak self] index in self?.replacement.select(index: index) },
            onApply: { [weak self] in self?.applyReplacement() },
            onClose: { [weak self] in self?.closeReplacement() }
        )
        guard model.isActive || !model.message.isEmpty else {
            replacementPanel.dismiss()
            return
        }
        if replacementPanel.isVisible {
            replacementPanel.update(view)
            return
        }
        guard let screen = screenFor(point: NSEvent.mouseLocation) else { return }
        let visible = screen.visibleFrame
        let size = CGSize(width: min(visible.width * 0.72, 1_100), height: visible.height * 0.62)
        let origin = CGPoint(x: visible.minX + (visible.width - size.width) / 2,
                             y: visible.minY + (visible.height - size.height) / 2)
        replacementPanel.show(view, frame: CGRect(origin: origin, size: size))
    }

    func applyReplacement() {
        // The chooser is ordered out with no fade for the same reason the answer
        // panel is: its keystrokes are about to go to the app underneath, and a
        // window still fading out at the top of the screen is a window they can
        // land in. The session itself is applied first, so it is not cancelled
        // out from under the answer being pasted.
        handFocusToOriginApp()
        replacement.applySelected()
        replacementPanel.removeImmediately()
    }

    func closeReplacement() {
        replacement.cancel()
        replacementPanel.dismiss()
    }

    // MARK: - Provider tests

    /// One request to one provider, with a fixed prompt. The key travels in the
    /// request's header and appears in no result: an outcome is an enum, and
    /// the words the page shows come from `failureReason`, which quotes no part
    /// of a request.
    func test(provider: SelectionToolbarSupport.Provider) {
        let id = provider.id
        testState[id] = .running
        testingID = id
        testClient.test(provider: provider) { [weak self] outcome in
            guard let self else { return }
            self.testingID = nil
            switch outcome {
            case .text(let answer):
                self.testState[id] = .succeeded(String(answer.prefix(120)))
            case .failure(let failure):
                self.testState[id] = .failed(SelectionToolbarSupport.failureReason(failure))
            }
        }
    }

    /// Drops a row's test result, and its request when that row is the one
    /// being tested. Called when the row is removed, so a result never points
    /// at a provider that is gone.
    func clearTest(_ id: UUID) {
        if testingID == id {
            testClient.cancel()
            testingID = nil
        }
        testState[id] = nil
    }

    func cancelTest() {
        testClient.cancel()
        if let id = testingID { testState[id] = nil }
        testingID = nil
    }

    // MARK: - Observers

    private func installObservers() {
        guard observers.isEmpty else { return }
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append(workspace.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            // Focus moved to another application: the pill goes away, as the
            // spoon hid its window when focus moved. The answer panels stay:
            // they carry a request the user is waiting on, and each has its own
            // close.
            self?.hidePill()
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.hidePill()
        })
    }

    private func removeObservers() {
        let workspace = NSWorkspace.shared.notificationCenter
        for observer in observers {
            workspace.removeObserver(observer)
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
        cancellables.removeAll()
    }
}

/// Why a drag did not get a panel, said plainly.
enum SelectionToolbarRefusal: Equatable {
    case none
    case secureInput
    case cleaningMode
    case noScreen
}

/// The web half of the AI rule: open a chat page and send the prompt to it.
///
/// The spoon kept this route beside its local model and used it without being
/// asked: put the whole prompt on the pasteboard, open the page in the user's
/// own browser, and post Cmd+V and Return once the browser has come forward.
/// The waits are the spoon's, and they are long because a browser cold-starts;
/// a page that opens slower than the paste is the ordinary reason the automatic
/// paste misses, which is why the prompt stays on the clipboard for the user to
/// paste themselves.
///
/// Three things the spoon learned the hard way are kept here. The timers are
/// held until the handoff ends, so a paste scheduled for a page the user has
/// already left is not fired at whatever window is in front. A newer handoff,
/// a closed panel, and a feature switched off all cancel the one in flight, and
/// a cancelled handoff's keystrokes are dropped by its generation. And the
/// prompt is the finished text: the app sends nothing to the page that the
/// provider was not also allowed to see.
final class SelectionToolbarWebHandoff {
    static let shared = SelectionToolbarWebHandoff()

    private var work: [DispatchWorkItem] = []
    /// Bumped by every handoff and every cancel. A step that arrives after its
    /// own generation is dropped, which is what stops a stale paste landing in
    /// the user's new window.
    private var generation = 0

    /// Opens `url` with `text` on the clipboard, then posts Cmd+V and Return.
    /// `onPaste` reports whether the paste was posted, so the panel can say
    /// what it did and what is left for the user.
    func open(url: URL, text: String, onPaste: @escaping (Bool) -> Void) {
        cancel()
        generation &+= 1
        let started = generation
        SelectionToolbarService.writeToPasteboard(text)
        NSWorkspace.shared.open(url)
        schedule(SelectionToolbarSupport.webFallbackOpenDelay, started) { [weak self] in
            guard let self, self.generation == started else { return }
            let posted = SelectionToolbarKeystrokes.command(SelectionToolbarKeystrokes.pasteKey, duration: 0.08)
            onPaste(posted)
            guard posted else { return }
            self.schedule(SelectionToolbarSupport.webFallbackReturnDelay, started) {
                _ = SelectionToolbarKeystrokes.plain(SelectionToolbarKeystrokes.returnKey, duration: 0.08)
            }
        }
    }

    /// Ends the handoff in flight and drops its keystrokes. Called when the
    /// panel closes, when a newer handoff starts, and when the feature is torn
    /// down.
    func cancel() {
        generation &+= 1
        for item in work { item.cancel() }
        work.removeAll()
    }

    private func schedule(_ delay: TimeInterval, _ started: Int, _ action: @escaping () -> Void) {
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.generation == started else { return }
            action()
        }
        work.append(item)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private init() {}
}

/// The result of the settings page's test button.
enum SelectionToolbarTestOutcome: Equatable {
    case running
    case succeeded(String)
    case failed(String)
}
