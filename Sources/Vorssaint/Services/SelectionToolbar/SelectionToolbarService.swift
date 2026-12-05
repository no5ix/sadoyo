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
        replacement.cancel()
        lastRequest = nil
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
        guard let placement = frames() else {
            refusal = .noScreen
            return
        }
        refusal = .none
        lastFrame = placement.compact
        content.expanded = false
        content.selectedText = ""
        content.hovered = false
        hovering = false
        elapsedBeforeHover = 0
        pillVisible = true
        pill.show(pillView(), frame: placement.compact)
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

    /// The pill's two frames, on the pointer's screen, in AppKit coordinates.
    ///
    /// The drag is measured in a top-left space, which is how a downward drag
    /// reads as a positive distance; AppKit counts from the bottom. The pointer
    /// is converted into the top-left space whose zero is the top of the
    /// highest screen, the pure geometry runs there, and both answers are
    /// converted back. The bar's width is the width of the buttons the user
    /// switched on, so the window is exactly as wide as the drawn bar.
    private func frames() -> (compact: CGRect, expanded: CGRect, barWidth: CGFloat)? {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else {
            return nil
        }
        let top = NSScreen.screens.map { $0.frame.maxY }.max() ?? screen.frame.maxY
        let pointerTopLeft = CGPoint(x: pointer.x, y: top - pointer.y)
        let screenTopLeft = CGRect(x: screen.frame.minX,
                                   y: top - screen.frame.maxY,
                                   width: screen.frame.width,
                                   height: screen.frame.height)
        let barWidth = SelectionToolbarSupport.barWidth(groups: content.groups.map { group in
            group.map { $0.id }
        })
        let compact = SelectionToolbarSupport.compactFrame(pointer: pointerTopLeft, screen: screenTopLeft)
        let expanded = SelectionToolbarSupport.expandedFrame(compact: compact, barWidth: barWidth,
                                                             screen: screenTopLeft)
        return (SelectionToolbarSupport.cocoaFrame(compact, screenMaxY: top),
                SelectionToolbarSupport.cocoaFrame(expanded, screenMaxY: top),
                barWidth)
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

    /// Grows the window around the compact pill's centre, to the width the bar
    /// needs, already clamped to the screen by the pure geometry.
    private func expand() {
        guard let placement = frames() else { return }
        content.expanded = true
        pill.setFrame(placement.expanded)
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
            captureSelected(keepsPasteboard: false) { [weak self] _, _ in
                self?.showProviders()
            }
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
                captureSelected(keepsPasteboard: false) { [weak self] result, _ in
                    guard let prompt = SelectionToolbarSupport.prompt(forAction: id) else { return }
                    self?.run(prompt: prompt, text: result)
                }
                return
            }
        }
    }

    /// The capture, with its honest outcome written to the page's line.
    private func captureSelected(keepsPasteboard: Bool,
                                 then: @escaping (String, SelectionToolbarCapture.Route) -> Void) {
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
    private static func writeToPasteboard(_ text: String) {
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
            ai = .failed(reason: SelectionToolbarSupport.failureReason(.noProvider))
            presentAnswerPanel()
            return
        }
        ai = .providers(enabled)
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
    func choose(prompt id: String) {
        guard case .prompts(let provider, _) = ai,
              let prompt = SelectionToolbarSupport.prompt(id: id) else { return }
        run(provider: provider, prompt: prompt, text: content.selectedText)
    }

    private func run(prompt: SelectionToolbarSupport.Prompt, text: String) {
        guard let provider = enabledProviders().first else {
            ai = .failed(reason: SelectionToolbarSupport.failureReason(.noProvider))
            presentAnswerPanel()
            return
        }
        run(provider: provider, prompt: prompt, text: text)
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
                self.ai = .failed(reason: SelectionToolbarSupport.failureReason(failure))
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
        lastRequest = nil
        ai = nil
        answerPanel.dismiss()
    }

    func retry() {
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
    func replaceWithAnswer() {
        guard case .result(let answer, _, _, _) = ai, !answer.isEmpty else { return }
        closeAI()
        _ = TransientPaste.shared.paste(answer, willPostShortcut: {
            SelectionToolbarKeystrokes.command(SelectionToolbarKeystrokes.selectAllKey, duration: 0.04)
        })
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
        replacement.applySelected()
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

/// The result of the settings page's test button.
enum SelectionToolbarTestOutcome: Equatable {
    case running
    case succeeded(String)
    case failed(String)
}
