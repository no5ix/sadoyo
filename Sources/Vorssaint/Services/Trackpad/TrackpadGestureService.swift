// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// The trackpad gestures: a two-finger double-tap middle-clicks, a clockwise
/// two-finger circle closes the current window, a counterclockwise circle quits
/// the current application, and a three- or four-finger double tap sends a
/// shortcut the user recorded. The system-stream gestures are read from ONE
/// event tap on the trackpad's gesture stream, which is the whole point of
/// keeping them in one feature: a second tap in the same stream would make every
/// gesture depend on which of two callbacks sees the event first.
///
/// The two double taps are the exceptions to "macOS's own gestures": the system
/// stream has nothing that counts fingers, so their contacts come from
/// `MultitouchContactRelay`, the app's one MultitouchSupport listener, and
/// `TrackpadGestureSupport.DoubleTapAccumulator` assembles a tap out of the
/// frames. A four-finger radial-menu single tap is delayed while a possible
/// double tap is being recognized, so neither gesture steals the other's first tap.
///
/// The gestures are macOS's own, not imitations: System Settings → Trackpad →
/// More Gestures decides when the system reports a `smartMagnify` (the
/// two-finger double-tap behind "Look Up & Data Detectors") and when it
/// reports a `rotate` (two fingers circling). The tap reads what the system
/// recognized and answers it; nothing here counts fingers.
///
/// A circle is swallowed while it is being drawn. That is deliberate and it is
/// what makes the gesture usable: an application that saw the first 30 degrees
/// would rotate a map, a PDF page, or a Canvas item halfway through a command
/// meant for the window. The event stream is only given back for gestures this
/// feature does not handle.
///
/// The middle click is MiddleClickService's, posted through it, so the pointer
/// exception list, the bounce guard and the three- and four-finger press paths
/// stay in one place. Requires Accessibility.
final class TrackpadGestureService: ObservableObject, MultitouchContactListener {
    static let shared = TrackpadGestureService()

    @Published private(set) var isRunning = false

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    /// Guards the tap and the recognizer state: the callback runs on the
    /// pointer thread while the main thread arms and tears the feature down.
    private let stateLock = NSLock()
    private var gestures: Set<TrackpadGesture> = []
    private var rotation = TrackpadGestureSupport.RotationAccumulator()
    /// The finger counts a double tap is switched on for, and the recognizer
    /// state of each. Guarded by `stateLock`: frames arrive on the
    /// multitouch callback thread while the main thread arms and tears down.
    private var doubleTapFingers: Set<Int> = []
    private var doubleTapAccumulators: [Int: TrackpadGestureSupport.DoubleTapAccumulator] = [:]
    /// Listening to `MultitouchContactRelay` for the double taps' contacts.
    private var contactsSubscribed = false
    /// Full frames of every screen in the coordinate space
    /// `CGEvent.location` arrives in. Screen changes are rare and a
    /// per-frame `NSScreen` walk does not belong in an event callback.
    private var screenFrames: [CGRect] = []
    private var observers: [Any] = []

    private init() {
        // Multitouch and pointer features belong to the session on screen.
        SessionActivity.shared.onChange { [weak self] _ in
            self?.syncWithPreferences()
        }
    }

    /// The gestures the user switched on. The feature's own switch gates all
    /// three, and a feature uninstalled from the Features hub never runs, so
    /// the tap exists only with the master switch on and at least one gesture
    /// chosen: an installed feature with no gesture on installs no tap at all.
    static func enabledGestures(available: Bool, defaults: UserDefaults = .standard) -> Set<TrackpadGesture> {
        guard available, defaults.bool(forKey: DefaultsKey.trackpadGesturesEnabled) else { return [] }
        var enabled = Set<TrackpadGesture>()
        if defaults.bool(forKey: DefaultsKey.trackpadGesturesMiddleClickEnabled) {
            enabled.insert(.middleClick)
        }
        if defaults.bool(forKey: DefaultsKey.trackpadGesturesCloseWindowEnabled) {
            enabled.insert(.closeWindow)
        }
        if defaults.bool(forKey: DefaultsKey.trackpadGesturesQuitAppEnabled) {
            enabled.insert(.quitApplication)
        }
        if defaults.bool(forKey: DefaultsKey.trackpadGesturesThreeFingerDoubleTapEnabled) {
            enabled.insert(.threeFingerDoubleTap)
        }
        if defaults.bool(forKey: DefaultsKey.trackpadGesturesFourFingerDoubleTapEnabled) {
            enabled.insert(.fourFingerDoubleTap)
        }
        return enabled
    }

    /// The finger counts a double tap is armed for. The middle click's tap mode
    /// and the radial menu's tap ask this before they fire, because a double tap
    /// is made of two of their single taps: the first tap of every pair would
    /// middle-click or open the wheel in the middle of a gesture the user aimed
    /// at a shortcut.
    static func doubleTapArmedFingers(available: Bool,
                                      defaults: UserDefaults = .standard) -> Set<Int> {
        Set(enabledGestures(available: available, defaults: defaults).compactMap(\.doubleTapFingerCount))
    }

    /// The defaults key holding the shortcut one double tap sends.
    static func doubleTapShortcutKey(fingers: Int) -> String {
        fingers == 4 ? DefaultsKey.trackpadGesturesFourFingerDoubleTapShortcut
                     : DefaultsKey.trackpadGesturesThreeFingerDoubleTapShortcut
    }

    /// The shortcut recorded for a double tap, or nil when it has none. Bare
    /// keys are allowed here, unlike a global hotkey: nothing is registered,
    /// the combination is only ever typed at the trackpad's command, so a plain
    /// `w` is a legitimate thing to type on a four-finger double tap.
    static func doubleTapShortcut(fingers: Int, defaults: UserDefaults = .standard) -> GlobalShortcut? {
        let stored = defaults.string(forKey: doubleTapShortcutKey(fingers: fingers)) ?? ""
        return GlobalShortcut(storageValue: stored, requiringModifier: false)
    }

    func syncWithPreferences() {
        let gestures = Self.enabledGestures(available: AppFeature.trackpadGestures.isAvailable)
        let doubleTapFingers = Set(gestures.compactMap(\.doubleTapFingerCount))
        stateLock.lock()
        self.gestures = gestures
        self.doubleTapFingers = doubleTapFingers
        doubleTapAccumulators.removeAll()
        rotation.reset()
        stateLock.unlock()
        let accessibilityGranted = AXIsProcessTrusted()
        let sessionIsActive = SessionActivity.shared.isActive
        if SessionActivitySupport.tapShouldRun(
            featureWanted: !gestures.isEmpty,
            accessibilityGranted: accessibilityGranted,
            sessionIsActive: sessionIsActive
        ) {
            start()
        } else {
            stop()
        }
        // The double taps live on the contacts, not on the gesture stream, so
        // they are subscribed to separately: they need the relay, Accessibility
        // (the shortcut is a synthesized keystroke) and the active session.
        syncContacts(wanted: !doubleTapFingers.isEmpty,
                     accessibilityGranted: accessibilityGranted,
                     sessionIsActive: sessionIsActive)
        // A single tap whose count this feature's double tap now owns has to
        // stand down, and it can only learn that here.
        MiddleClickService.shared.syncWithPreferences()
    }

    private func syncContacts(wanted: Bool,
                              accessibilityGranted: Bool,
                              sessionIsActive: Bool) {
        let shouldRun = SessionActivitySupport.tapShouldRun(
            featureWanted: wanted,
            accessibilityGranted: accessibilityGranted,
            sessionIsActive: sessionIsActive
        )
        stateLock.lock()
        let changed = contactsSubscribed != shouldRun
        contactsSubscribed = shouldRun
        stateLock.unlock()
        guard changed else { return }
        if shouldRun {
            MultitouchContactRelay.shared.subscribe(self)
        } else {
            MultitouchContactRelay.shared.unsubscribe(self)
        }
    }

    /// Force-stops everything regardless of preference, for Cleaning Mode and
    /// the permission reset, which must not leave a tap in the gesture stream.
    func suspend() {
        stop()
        syncContacts(wanted: false, accessibilityGranted: false, sessionIsActive: false)
    }

    // MARK: - Lifecycle

    private func start() {
        guard stateLock.withLock({ tap }) == nil else { return }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(1 << Self.gestureEventType),
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let service = Unmanaged<TrackpadGestureService>.fromOpaque(userInfo).takeUnretainedValue()
                return service.handle(type: type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        stateLock.lock()
        self.tap = tap
        self.runLoopSource = source
        screenFrames = Self.coreGraphicsScreenFrames()
        stateLock.unlock()
        if let source {
            PointerTapRunLoop.add(source)
        }
        CGEvent.tapEnable(tap: tap, enable: true)
        installObservers()
        isRunning = true
    }

    private func stop() {
        let (port, source) = stateLock.withLock { () -> (CFMachPort?, CFRunLoopSource?) in
            let current = (tap, runLoopSource)
            tap = nil
            runLoopSource = nil
            gestures = []
            rotation.reset()
            doubleTapFingers = []
            doubleTapAccumulators.removeAll()
            return current
        }
        if let port {
            CGEvent.tapEnable(tap: port, enable: false)
        }
        if let source {
            PointerTapRunLoop.remove(source, invalidating: port)
        }
        removeObservers()
        isRunning = false
    }

    /// Displays come and go; the edge bands are cut from the frames, so a
    /// hot-plug has to refresh them.
    private func installObservers() {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification,
                     NSWorkspace.didActivateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refreshScreens()
            })
        }
    }

    private func removeObservers() {
        let center = NSWorkspace.shared.notificationCenter
        for observer in observers {
            center.removeObserver(observer)
        }
        observers = []
    }

    private func refreshScreens() {
        let frames = Self.coreGraphicsScreenFrames()
        stateLock.withLock { screenFrames = frames }
    }

    // MARK: - Gesture stream (pointer thread)

    /// The raw AppKit gesture event type. `CGEventType` has no case for it,
    /// which is why the subtypes have to be read off the bridged `NSEvent`:
    /// a plain `CGEventType` comparison can never tell a circle from a
    /// double-tap.
    private static let gestureEventType = 29

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            let enabled = stateLock.withLock { !gestures.isEmpty }
            let shouldRearm = SessionActivitySupport.tapShouldRun(
                featureWanted: enabled,
                accessibilityGranted: AXIsProcessTrusted(),
                sessionIsActive: SessionActivity.shared.isActive
            )
            let port = stateLock.withLock { tap }
            switch SessionActivitySupport.disabledTapRecovery(tapHeld: port != nil,
                                                              tapShouldRun: shouldRearm) {
            case .rearm:
                if let port { CGEvent.tapEnable(tap: port, enable: true) }
            case .tearDown:
                DispatchQueue.main.async { [weak self] in
                    self?.stop()
                    self?.syncWithPreferences()
                }
            case .leaveStopped:
                break
            }
            return Unmanaged.passUnretained(event)
        }

        guard type.rawValue == Self.gestureEventType, let gesture = NSEvent(cgEvent: event) else {
            return Unmanaged.passUnretained(event)
        }
        let switched = stateLock.withLock { gestures }
        guard !switched.isEmpty else { return Unmanaged.passUnretained(event) }

        switch gesture.type {
        case .smartMagnify:
            guard switched.contains(.middleClick) else { return Unmanaged.passUnretained(event) }
            // The double-tap means "middle click" only in the open middle of a
            // screen; near an edge the user is at the corners, not at a window.
            guard zone(for: event.location) == .open else { return Unmanaged.passUnretained(event) }
            useTrackpadDoubleTap(at: event.location)
            // The system's own Look Up popover must not open behind the click.
            return nil
        case .rotate:
            let handlesRotation = switched.contains(.closeWindow) || switched.contains(.quitApplication)
            guard handlesRotation else { return Unmanaged.passUnretained(event) }
            let recognized = stateLock.withLock {
                rotation.consume(degrees: Double(gesture.rotation),
                                 at: ProcessInfo.processInfo.systemUptime)
            }
            let decision = TrackpadGestureSupport.rotationDecision(recognized,
                                                                   zone: zone(for: event.location))
            switch decision {
            case .passThrough:
                return Unmanaged.passUnretained(event)
            case .accumulating:
                // Half a circle is not a command, and it is not the app's
                // rotation either.
                return nil
            case .ignored:
                return nil
            case .closeWindow:
                if switched.contains(.closeWindow) {
                    DispatchQueue.main.async { Self.closeCurrentWindow() }
                }
                return nil
            case .quitApplication:
                if switched.contains(.quitApplication) {
                    DispatchQueue.main.async { Self.quitCurrentApplication() }
                }
                return nil
            }
        default:
            // Magnify, swipe, and the plain "fingers are touching" event stay
            // with the application: two-finger scroll, zoom and Space swipes
            // are not this feature's to take.
            return Unmanaged.passUnretained(event)
        }
    }

    private func zone(for pointer: CGPoint) -> TrackpadGestureZone {
        stateLock.withLock {
            TrackpadGestureSupport.zone(pointer: pointer, screens: screenFrames)
        }
    }

    // MARK: - The finger-count double taps (multitouch callback thread)

    /// Every contact frame goes to each finger count that is switched on, and
    /// each count judges it on its own: a frame carrying three fingers is a
    /// four-finger gesture's disqualification, never a four-finger tap. The
    /// shortcut goes out on the main thread, away from the framework callback.
    func multitouchContactFrame(fingerCount: Int, touches: UnsafeMutableRawPointer?) {
        let armed = stateLock.withLock { doubleTapFingers }
        guard !armed.isEmpty else { return }
        let geometry = MultitouchBridge.touchGeometry(touches: touches, count: fingerCount)
        let now = ProcessInfo.processInfo.systemUptime
        var fired: Int?
        stateLock.lock()
        for fingers in armed.sorted() {
            var accumulator = doubleTapAccumulators[fingers]
                ?? TrackpadGestureSupport.DoubleTapAccumulator(fingers: fingers)
            let secondTapBegan = fingers == 4 && fingerCount == fingers
                && accumulator.hasPendingFirstTap(at: now)
            let outcome = accumulator.consume(fingerCount: fingerCount, geometry: geometry, at: now)
            doubleTapAccumulators[fingers] = accumulator
            if secondTapBegan {
                // The pending four-finger single tap must not open the wheel
                // underneath the second half of a double tap.
                DispatchQueue.main.async {
                    MiddleClickService.shared.cancelPendingRadialMenuTap()
                }
            }
            if outcome == .fired {
                if fingers == 4 {
                    // The second tap is a clean single tap as far as the
                    // radial menu's own judge is concerned, so it has its own
                    // deferred wheel opening in flight. Claim that window as
                    // the shortcut goes out, or the double tap fires and the
                    // wheel pops out behind it.
                    DispatchQueue.main.async {
                        MiddleClickService.shared.cancelPendingRadialMenuTap()
                    }
                }
                fired = fingers
                break
            }
        }
        stateLock.unlock()
        guard let fired else { return }
        DispatchQueue.main.async { Self.sendDoubleTapShortcut(fingers: fired) }
    }

    /// The double tap's job: type the shortcut the user recorded for it, into
    /// the application in front, exactly as the keyboard would. A shortcut is
    /// never registered as a hot key here, so the combination stays the
    /// application's own: the trackpad only presses it.
    static func sendDoubleTapShortcut(fingers: Int) {
        guard let shortcut = doubleTapShortcut(fingers: fingers) else { return }
        postShortcut(shortcut)
    }

    // MARK: - The double-tap

    /// A two-finger double-tap in an editor is not a middle click: there the
    /// middle button pastes at the caret (and closes a tab in some), so the
    /// same gesture does what an editor's "open this at the pointer" means,
    /// a click where the pointer is and then the Go to Definition key.
    /// Everywhere else it is MiddleClickService's middle click, posted through
    /// the service so the pointer exception list and the bounce guard apply to
    /// both middle-click paths.
    private func useTrackpadDoubleTap(at pointer: CGPoint) {
        let front = NSWorkspace.shared.frontmostApplication
        if TrackpadGestureSupport.isEditorApplication(bundleID: front?.bundleIdentifier,
                                                      displayName: front?.localizedName) {
            DispatchQueue.main.async {
                Self.postLeftClick(at: pointer)
                Self.postShortcut(keyCode: CGKeyCode(kVK_F12), flags: [])
            }
            return
        }
        MiddleClickService.shared.postMiddleClick(at: pointer)
    }

    // MARK: - Actions

    /// The current window, closed the way the app's own Close menu item does
    /// it. A keystroke, not a private window mutation, is what makes this work
    /// in an app that manages its own windows (a document with unsaved
    /// changes, a tab bar, an app that closes to a panel): the app runs its
    /// own save-and-close path, exactly as it would for the keyboard.
    static func closeCurrentWindow() {
        postShortcut(keyCode: CGKeyCode(kVK_ANSI_W), flags: [.maskCommand, .maskShift])
    }

    /// The current application, quitting the way its own Quit menu item does
    /// it. Going through the keystroke keeps every protection the user set on
    /// quitting in place, including Quit Protection's confirmation, which a
    /// direct process kill would walk straight over.
    static func quitCurrentApplication() {
        postShortcut(keyCode: CGKeyCode(kVK_ANSI_Q), flags: .maskCommand)
    }

    private static func postShortcut(keyCode: CGKeyCode, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else { return }
        // No forced Unicode string: it breaks menu key-equivalent dispatch in
        // the target app, so the shortcut would arrive and do nothing.
        down.flags = flags
        up.flags = flags
        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)
    }

    /// A recorded combination goes out as a virtual key plus every flag a real
    /// press of it carries: the arrows, the F row and the keypad reach the
    /// system with the function and numeric-pad flags on, and a synthesized
    /// press without them matches no system-wide shortcut at all (issue #401).
    /// It enters where the keyboard's own presses enter, so a shortcut
    /// belonging to the system or to another app answers as it does for a
    /// finger.
    private static func postShortcut(_ shortcut: GlobalShortcut) {
        guard shortcut.hasUsableKeyCode else { return }
        let source = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(keyboardEventSource: source,
                                 virtualKey: CGKeyCode(shortcut.keyCode),
                                 keyDown: true),
              let up = CGEvent(keyboardEventSource: source,
                               virtualKey: CGKeyCode(shortcut.keyCode),
                               keyDown: false) else { return }
        let flags = shortcut.syntheticEventFlags
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private static func postLeftClick(at pointer: CGPoint) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(mouseEventSource: source,
                                 mouseType: .leftMouseDown,
                                 mouseCursorPosition: pointer,
                                 mouseButton: .left),
              let up = CGEvent(mouseEventSource: source,
                               mouseType: .leftMouseUp,
                               mouseCursorPosition: pointer,
                               mouseButton: .left) else { return }
        down.setIntegerValueField(.mouseEventClickState, value: 1)
        up.setIntegerValueField(.mouseEventClickState, value: 1)
        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)
    }

    // MARK: - Coordinates

    /// `NSScreen` frames are Cocoa (primary screen's bottom-left is the
    /// origin, y grows up). `CGEvent.location` is CoreGraphics (primary
    /// screen's top-left, y grows down). The edge bands are cut in the space
    /// the events arrive in.
    static func coreGraphicsScreenFrames(screens: [NSScreen] = NSScreen.screens) -> [CGRect] {
        guard let primary = screens.first else { return [] }
        return screens.map { screen in
            let frame = screen.frame
            return CGRect(x: frame.minX,
                          y: primary.frame.maxY - frame.maxY,
                          width: frame.width,
                          height: frame.height)
        }
    }
}
