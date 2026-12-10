// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import Combine
import CoreGraphics
import Foundation

/// Middle-click emulation for trackpads: a three-finger PHYSICAL click (four
/// while macOS three-finger drag owns three fingers) becomes a middle click
/// (mouse wheel click), and an opt-in tap mode fires
/// it from a light three or four finger tap (issue #161). By default taps,
/// swipes and resting fingers never click. Contact data comes from the
/// MultitouchSupport private framework (the only source; every middle-click
/// utility uses it), loaded via dlopen/dlsym so a macOS that changes it
/// degrades to the feature simply staying off. Requires Accessibility for
/// the event tap. The same tap recognizer also opens the radial menu from a
/// four-finger tap, so the service runs for either feature.
///
/// The contacts come from `MultitouchContactRelay`, the app's one
/// MultitouchSupport listener: the finger-count double taps read the same
/// stream, and two listeners of that private framework would stop each other.
/// A single-tap mode of this service stands down while a trackpad double tap
/// owns the same finger count, because the double tap is built out of two of
/// those single taps and its first one would fire this feature.
final class MiddleClickService: ObservableObject, MultitouchContactListener {
    static let shared = MiddleClickService()

    @Published private(set) var isRunning = false
    /// The system's own three-finger drag gesture (Accessibility) is enabled:
    /// it owns three-finger touches and synthesizes clicks from unpressed
    /// contact, so the press moves to four fingers and Settings shows why.
    @Published private(set) var systemDragGestureConflict = false
    /// Middle click started but MultitouchSupport gave it no touch device, so
    /// no contact can ever arrive. A pause or session switch clears it.
    @Published private(set) var touchDeviceMissing = false
    /// Finger counts whose single tap this service leaves to a trackpad double
    /// tap, for Settings to say so. `yieldedTapFingers` is the copy the
    /// contact thread reads.
    @Published private(set) var tapYieldedFingers: Set<Int> = []

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    /// Guards the tap port above and the press state below: the callback runs
    /// on the pointer thread while the main thread arms and tears the feature
    /// down.
    private let tapStateLock = NSLock()
    /// Guards the cached system gesture setting, read on the tap callback and
    /// written on the main thread.
    private let dragLock = NSLock()
    private var dragGestureRefreshScheduled = false
    /// The frames this service listens to, and the mirror of the relay's "no
    /// touch device" answer. The relay owns the device list, the
    /// registrations, the wake observer and the hotplug observers.
    private var relayObservation: AnyCancellable?
    /// Whether presses are turned into middle clicks. Off while the service
    /// runs only for the radial menu's tap. Guarded by `tapStateLock`.
    private var middleClickOn = false
    /// A physical primary or secondary press is currently being relayed as a
    /// middle button, so its drag and release must transform too.
    private var middleButtonHeld = false
    /// A duplicate native down was dropped; its drag and up must be dropped as
    /// well instead of leaking an orphan event or ending the real held click.
    private var suppressedButtonSequence = false
    /// The process that received the transformed down. A recovery up targets
    /// the same process even while this app is terminating.
    private var middleButtonTargetPID: pid_t?
    /// When the hold began; a hold without its release for far too long means
    /// the up was lost (tap briefly disabled), and the flag must not keep
    /// swallowing clicks forever.
    private var middleButtonHeldSince: TimeInterval = 0
    /// When the last transformed click finished, for the bounce guard.
    private var lastTransformEnd: TimeInterval?
    /// Cached three-finger drag system setting; re-read at most every 2 s,
    /// always on the main thread, never from the event path.
    private var dragGestureCache: (enabled: Bool, readAt: TimeInterval) = (false, -10)

    /// Contact state shared between the multitouch callback thread and the
    /// main thread; every access goes through `stateLock`.
    private let stateLock = NSLock()
    private var fingerCount = 0
    private var lastFrameUptime: TimeInterval = 0
    /// When the contact count last changed, for the press settle guard.
    private var fingerCountSince: TimeInterval = 0

    // Tap-to-middle-click (issue #161), all under `stateLock`. A candidate
    // starts when the chosen finger count lands, collects movement, and is
    // judged when every finger lifts.
    private var tapFingers = 0
    private var radialMenuTapFingers = 0
    /// The finger counts whose single tap belongs to a trackpad double tap, so
    /// this feature's own single tap stands down for them.
    private var yieldedTapFingers: Set<Int> = []
    /// The finger count the current candidate started with: the larger count
    /// takes over when both taps are on and a fourth finger lands.
    private var tapCandidateFingers = 0
    private var tapDragConflict = false
    private var tapStartUptime: TimeInterval?
    private var tapStartPosition: (x: Float, y: Float)?
    private var tapStartSpread: Float?
    private var tapMaxMovement: Float = 0
    private var tapMaxHorizontalMovement: Float = 0
    private var tapMaxVerticalMovement: Float = 0
    private var tapSwipeDismissed = false
    private var tapMaxSpreadChange: Float = 0
    private var tapExceededCount = false
    private var tapSawButton = false
    private var tapPositionUnavailable = false
    /// A four-finger radial-menu tap waits briefly so a second tap can claim it.
    private var radialMenuTapGeneration = 0
    /// Until when a claimed four-finger double tap keeps the wheel closed, so
    /// the taps that made up the double tap cannot open it. Main thread only,
    /// like `radialMenuTapGeneration`.
    private var radialMenuTapClaimedUntil: TimeInterval?
    /// How long a four-finger wheel opening waits while a double tap is possible.
    private static let radialMenuTapDoubleTapDelay = TrackpadGestureSupport.doubleTapMaxGap + 0.08
    /// How long a claimed double tap keeps the wheel closed: the longest second
    /// tap, plus the wheel's own deferral, plus a margin for the two services'
    /// main-thread handoff. The second tap of a double tap is a clean single tap
    /// as far as this service's own judge is concerned, and it schedules its own
    /// opening, so the claim has to outlive it.
    private static let radialMenuTapClaimWindow = TrackpadGestureSupport.doubleTapMaxTapDuration
        + TrackpadGestureSupport.doubleTapMaxGap + 0.08 + 0.07

    private init() {
        // Multitouch callbacks and the filter tap belong only to the login
        // session on screen. A switched-away process must own neither.
        SessionActivity.shared.onChange { [weak self] _ in
            self?.syncWithPreferences()
        }
    }

    func syncWithPreferences() {
        let defaults = UserDefaults.standard
        let enabled = AppFeature.middleClick.isAvailable
            && defaults.bool(forKey: DefaultsKey.middleClickEnabled)
        let tap = enabled ? Defaults.sanitizedMiddleClickTapFingers(
            defaults.integer(forKey: DefaultsKey.middleClickTapFingers)) : 0
        let doubleTapFingers = TrackpadGestureService.doubleTapArmedFingers(
            available: AppFeature.trackpadGestures.isAvailable, defaults: defaults)
        let radialMenuTap = MiddleClickSupport.radialMenuTapFingers(
            radialMenuWantsTap: AppFeature.radialMenu.isAvailable
                && defaults.bool(forKey: DefaultsKey.radialMenuEnabled)
                && RadialMenuSupport.decodeProfiles(defaults.data(forKey: DefaultsKey.radialMenuProfiles),
                                                    defaults: defaults).contains(where: \.trackpadTap),
            middleClickTapFingers: tap,
            trackpadDoubleTapFingers: doubleTapFingers)
        let yielded = MiddleClickSupport.yieldedTapFingers(middleClickTapFingers: tap,
                                                            radialMenuTapFingers: radialMenuTap,
                                                            trackpadDoubleTapFingers: doubleTapFingers)
        tapStateLock.withLock { middleClickOn = enabled }
        stateLock.lock()
        tapFingers = tap
        radialMenuTapFingers = radialMenuTap
        yieldedTapFingers = yielded
        resetTapCandidateLocked()
        stateLock.unlock()
        tapYieldedFingers = yielded
        refreshDragGestureConflict()
        if SessionActivitySupport.tapShouldRun(
            featureWanted: enabled || radialMenuTap > 0,
            accessibilityGranted: AXIsProcessTrusted(),
            sessionIsActive: SessionActivity.shared.isActive
        ) {
            start()
        } else {
            stop()
        }
    }

    /// Re-reads the conflicting system gesture; Settings calls this when the
    /// Mouse tab appears so the warning reflects reality.
    func refreshDragGestureConflict() {
        let enabled = Self.systemThreeFingerDragEnabled()
        dragLock.lock()
        dragGestureCache = (enabled, ProcessInfo.processInfo.systemUptime)
        dragGestureRefreshScheduled = false
        dragLock.unlock()
        if systemDragGestureConflict != enabled {
            systemDragGestureConflict = enabled
        }
        stateLock.lock()
        tapDragConflict = enabled
        stateLock.unlock()
    }

    /// Answers from the cache: reading a system preference and publishing the
    /// conflict belong on the main thread, never in the path of a click. A
    /// stale answer refreshes behind the press and applies to the next one.
    private func dragGestureEnabled(now: TimeInterval) -> Bool {
        dragLock.lock()
        let cache = dragGestureCache
        let needsRefresh = now - cache.readAt > 2 && !dragGestureRefreshScheduled
        if needsRefresh { dragGestureRefreshScheduled = true }
        dragLock.unlock()
        if needsRefresh {
            DispatchQueue.main.async { [weak self] in self?.refreshDragGestureConflict() }
        }
        return cache.enabled
    }

    private static func systemThreeFingerDragEnabled() -> Bool {
        boolPreference("TrackpadThreeFingerDrag", domain: "com.apple.AppleMultitouchTrackpad")
            || boolPreference("TrackpadThreeFingerDrag",
                              domain: "com.apple.driver.AppleBluetoothMultitouch.trackpad")
    }

    private static func boolPreference(_ key: String, domain: String) -> Bool {
        guard let value = CFPreferencesCopyAppValue(key as CFString, domain as CFString) else {
            return false
        }
        return (value as? NSNumber)?.boolValue ?? false
    }

    /// Force-stops everything regardless of the preference. Used by Cleaning
    /// Mode (wiping the trackpad is nothing but stray contacts) and before
    /// the app resets its own permissions.
    func suspend() { stop() }

    // MARK: - Lifecycle

    private func start() {
        guard tapStateLock.withLock({ tap }) == nil else { return }
        guard MultitouchContactRelay.isAvailable else {
            touchDeviceMissing = true
            return
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(1 << CGEventType.leftMouseDown.rawValue)
                | CGEventMask(1 << CGEventType.leftMouseUp.rawValue)
                | CGEventMask(1 << CGEventType.leftMouseDragged.rawValue)
                | CGEventMask(1 << CGEventType.rightMouseDown.rawValue)
                | CGEventMask(1 << CGEventType.rightMouseUp.rawValue)
                | CGEventMask(1 << CGEventType.rightMouseDragged.rawValue),
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let service = Unmanaged<MiddleClickService>.fromOpaque(userInfo).takeUnretainedValue()
                return service.handle(type: type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        tapStateLock.withLock {
            self.tap = tap
            runLoopSource = source
        }
        if let source {
            PointerTapRunLoop.add(source)
        }
        CGEvent.tapEnable(tap: tap, enable: true)

        // The wake and hotplug observers belong to the contact relay, which
        // installs them for its first listener: this service is one.
        startMultitouch()
        isRunning = true
    }

    private func stop() {
        // Close a transformed press while this process and its event tap are
        // still alive, before tearing down either source.
        releaseHeldMiddleButton()
        let (port, source) = tapStateLock.withLock { () -> (CFMachPort?, CFRunLoopSource?) in
            let current = (tap, runLoopSource)
            tap = nil
            runLoopSource = nil
            return current
        }
        if let port {
            CGEvent.tapEnable(tap: port, enable: false)
        }
        if let source {
            PointerTapRunLoop.remove(source, invalidating: port)
        }
        stopMultitouch()
        tapStateLock.withLock {
            lastTransformEnd = nil
            suppressedButtonSequence = false
        }
        stateLock.lock()
        fingerCount = 0
        lastFrameUptime = 0
        fingerCountSince = 0
        resetTapCandidateLocked()
        stateLock.unlock()
        isRunning = false
        touchDeviceMissing = false
    }

    /// The contacts are the shared relay's: subscribing starts the devices for
    /// this service (and for every other listener that wants them), and the
    /// published "no touch device" answer is mirrored here so the Mouse page
    /// keeps naming the trackpad it cannot read.
    private func startMultitouch() {
        let relay = MultitouchContactRelay.shared
        relay.subscribe(self)
        relayObservation = relay.$touchDeviceMissing
            .receive(on: DispatchQueue.main)
            .sink { [weak self] missing in
                self?.touchDeviceMissing = missing
            }
        touchDeviceMissing = relay.touchDeviceMissing
    }

    private func stopMultitouch() {
        relayObservation?.cancel()
        relayObservation = nil
        MultitouchContactRelay.shared.unsubscribe(self)
    }

    // MARK: - Contact frames (multitouch callback thread)

    func multitouchContactFrame(fingerCount count: Int,
                                touches: UnsafeMutableRawPointer?) {
        let now = ProcessInfo.processInfo.systemUptime
        var firedFingers: Int?
        stateLock.lock()
        if count != fingerCount { fingerCountSince = now }
        fingerCount = count
        lastFrameUptime = now
        if tapFingers > 0 || radialMenuTapFingers > 0 {
            // Touch geometry is read only while a tap option is on: with them
            // off (the default) the per-frame cost stays what it always was.
            let geometry = MultitouchBridge.touchGeometry(touches: touches, count: count)
            firedFingers = trackTapLocked(count: count, geometry: geometry, now: now)
        }
        let radialMenuFingers = radialMenuTapFingers
        stateLock.unlock()
        if let firedFingers {
            if firedFingers == radialMenuFingers {
                let doubleTapEnabled = TrackpadGestureService.doubleTapArmedFingers(
                    available: AppFeature.trackpadGestures.isAvailable
                ).contains(4)
                DispatchQueue.main.async { [weak self] in
                    self?.scheduleRadialMenuTap(doubleTapMayFollow: doubleTapEnabled)
                }
            } else {
                postMiddleTap()
            }
        }
    }

    /// The single tap remains available alongside the four-finger double tap.
    /// It waits only for the double-tap gap; a second tap cancels it before the
    /// recognizer sends its shortcut, and a claimed double tap closes the whole
    /// opening window, so neither of its taps opens the wheel.
    private func scheduleRadialMenuTap(doubleTapMayFollow: Bool) {
        radialMenuTapGeneration += 1
        let generation = radialMenuTapGeneration
        let delay = doubleTapMayFollow ? Self.radialMenuTapDoubleTapDelay : 0
        let opensAt = ProcessInfo.processInfo.systemUptime + delay
        guard opensAt >= (radialMenuTapClaimedUntil ?? 0) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.radialMenuTapGeneration == generation else { return }
            RadialMenuService.shared.toggleFromTrackpad()
        }
    }

    /// Called by the four-finger double tap when its second tap begins and when
    /// the pair fires: the wheel must not open underneath a double tap.
    func cancelPendingRadialMenuTap() {
        radialMenuTapGeneration += 1
        let claimedUntil = ProcessInfo.processInfo.systemUptime + Self.radialMenuTapClaimWindow
        radialMenuTapClaimedUntil = max(radialMenuTapClaimedUntil ?? 0, claimedUntil)
    }

    /// The tap candidate's life, under `stateLock`: born when the chosen
    /// finger count lands, cancelled by extra fingers, movement (a swipe), a
    /// physical click or unreadable positions, judged when the pad empties.
    /// Returns the finger count of a finished touch that should fire.
    private func trackTapLocked(count: Int,
                                geometry: (center: (x: Float, y: Float), spread: Float)?,
                                now: TimeInterval) -> Int? {
        if count == 0 {
            defer { resetTapCandidateLocked() }
            guard let startedAt = tapStartUptime else { return nil }
            let secondsSinceLastKeyDown = CGEventSource.secondsSinceLastEventType(
                .combinedSessionState,
                eventType: .keyDown
            )
            let fires = MiddleClickSupport.tapShouldFire(duration: now - startedAt,
                                                         maxMovement: tapMaxMovement,
                                                         maxSpreadChange: tapMaxSpreadChange,
                                                         exceededFingerCount: tapExceededCount,
                                                         buttonPressedDuring: tapSawButton,
                                                         positionUnavailable: tapPositionUnavailable,
                                                         systemDragGestureEnabled: tapDragConflict,
                                                         tapFingers: tapCandidateFingers,
                                                         doubleTapArmedFingers: yieldedTapFingers,
                                                         secondsSinceLastKeyDown: secondsSinceLastKeyDown)
            return fires ? tapCandidateFingers : nil
        }
        if count > max(tapFingers, radialMenuTapFingers) {
            tapExceededCount = true
            return nil
        }
        if count == tapFingers || count == radialMenuTapFingers {
            if tapStartUptime == nil || count > tapCandidateFingers {
                guard !tapExceededCount else { return nil }
                tapCandidateFingers = count
                tapStartUptime = now
                tapStartPosition = geometry?.center
                tapStartSpread = geometry?.spread
                tapMaxMovement = 0
                tapMaxHorizontalMovement = 0
                tapMaxVerticalMovement = 0
                tapSwipeDismissed = false
                tapMaxSpreadChange = 0
                tapSawButton = false
                tapPositionUnavailable = geometry == nil
            } else if count < tapCandidateFingers {
                // A finger lifting from a larger tap leaves the candidate alone.
            } else if let start = tapStartPosition, let geometry {
                let horizontalMovement = abs(geometry.center.x - start.x)
                let verticalMovement = abs(geometry.center.y - start.y)
                tapMaxHorizontalMovement = max(tapMaxHorizontalMovement, horizontalMovement)
                tapMaxVerticalMovement = max(tapMaxVerticalMovement, verticalMovement)
                tapMaxMovement = max(tapMaxMovement, max(horizontalMovement, verticalMovement))

                // A four-finger horizontal swipe is the native Spaces gesture.
                // Cancel the tap as soon as horizontal travel clearly wins, and
                // dismiss an already-open wheel before macOS starts sliding.
                if tapCandidateFingers == 4, !tapSwipeDismissed,
                   tapMaxHorizontalMovement > MiddleClickSupport.tapMovementLimit,
                   tapMaxHorizontalMovement > tapMaxVerticalMovement {
                    tapSwipeDismissed = true
                    tapExceededCount = true
                    DispatchQueue.main.async {
                        RadialMenuService.shared.dismissForTrackpadSpaceSwipe()
                    }
                }
                if let startSpread = tapStartSpread {
                    tapMaxSpreadChange = max(tapMaxSpreadChange,
                                             abs(geometry.spread - startSpread))
                }
            } else if geometry == nil {
                tapPositionUnavailable = true
            }
        }
        // Counts between 1 and tapFingers - 1 are fingers landing or lifting
        // mid-touch; the candidate stays as it is until the pad empties.
        return nil
    }

    private func resetTapCandidateLocked() {
        tapCandidateFingers = 0
        tapStartUptime = nil
        tapStartPosition = nil
        tapStartSpread = nil
        tapMaxMovement = 0
        tapMaxHorizontalMovement = 0
        tapMaxVerticalMovement = 0
        tapSwipeDismissed = false
        tapMaxSpreadChange = 0
        tapExceededCount = false
        tapSawButton = false
        tapPositionUnavailable = false
    }

    /// A judged tap becomes a full middle click at the current pointer. Runs
    /// on the main thread, away from the tap callback; also arms the bounce
    /// guard so a system-synthesized click right behind the tap is not
    /// transformed into a second one.
    private func postMiddleTap() {
        postMiddleClick()
    }

    /// The middle click every surface shares. The trackpad gesture feature
    /// posts through here so the pointer exception list, the pointer position
    /// and the bounce guard live in one place, and a synthesized click can
    /// never be transformed into a second one by the tap above. It works
    /// while this service runs for the press path and while it runs for
    /// nothing at all: a gesture is a middle click wherever it came from.
    func postMiddleClick(at pointer: CGPoint? = nil) {
        DispatchQueue.main.async { [weak self] in
            let position = pointer ?? CGEvent(source: nil)?.location ?? .zero
            // Nothing is synthesized over an app on the exception list.
            guard !MouseAppExceptions.shared.excludesPointerTarget(.middleClick, at: position) else { return }
            let source = CGEventSource(stateID: .hidSystemState)
            guard let down = CGEvent(mouseEventSource: source,
                                     mouseType: .otherMouseDown,
                                     mouseCursorPosition: position,
                                     mouseButton: .center),
                  let up = CGEvent(mouseEventSource: source,
                                   mouseType: .otherMouseUp,
                                   mouseCursorPosition: position,
                                   mouseButton: .center) else { return }
            down.setIntegerValueField(.mouseEventClickState, value: 1)
            up.setIntegerValueField(.mouseEventClickState, value: 1)
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
            self?.tapStateLock.withLock {
                self?.lastTransformEnd = ProcessInfo.processInfo.systemUptime
            }
        }
    }

    // MARK: - Event tap (pointer thread)

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            releaseHeldMiddleButton()
            let enabled = AppFeature.middleClick.isAvailable
                && UserDefaults.standard.bool(forKey: DefaultsKey.middleClickEnabled)
                || stateLock.withLock { radialMenuTapFingers > 0 }
            let shouldRearm = SessionActivitySupport.tapShouldRun(
                featureWanted: enabled,
                accessibilityGranted: AXIsProcessTrusted(),
                sessionIsActive: SessionActivity.shared.isActive
            )
            // stop() lets go of the port before it switches the tap off, and
            // that switch-off arrives here as well. A suspension has to
            // outlast it, so only a tap still held is recovered.
            let port = tapStateLock.withLock { tap }
            switch SessionActivitySupport.disabledTapRecovery(tapHeld: port != nil,
                                                              tapShouldRun: shouldRearm) {
            case .rearm:
                if let port { CGEvent.tapEnable(tap: port, enable: true) }
            case .tearDown:
                // The matching middle-up was sent above. Tear the disabled tap
                // down after its callback returns instead of resurrecting it.
                DispatchQueue.main.async { [weak self] in
                    self?.stop()
                    self?.syncWithPreferences()
                }
            case .leaveStopped:
                break
            }
            return Unmanaged.passUnretained(event)
        }

        let now = ProcessInfo.processInfo.systemUptime
        switch type {
        case .leftMouseDown, .rightMouseDown:
            stateLock.lock()
            if tapStartUptime != nil { tapSawButton = true }
            stateLock.unlock()
            tapStateLock.lock()
            guard middleClickOn else {
                tapStateLock.unlock()
                return Unmanaged.passUnretained(event)
            }
            if suppressedButtonSequence {
                tapStateLock.unlock()
                return nil
            }
            var releaseLostHold = false
            if middleButtonHeld {
                // A lost release must not swallow the user's clicks forever.
                if now - middleButtonHeldSince > 10 {
                    releaseLostHold = true
                } else {
                    // Duplicate synthesized press while the middle button is
                    // already being relayed: drop its whole sequence without
                    // ending the real held click.
                    suppressedButtonSequence = true
                    tapStateLock.unlock()
                    return nil
                }
            }
            tapStateLock.unlock()
            // The release posts an event and waits for it, so it happens with
            // no lock held. It also ends a transform, which the bounce guard
            // below reads back afterwards, exactly as it did inline.
            if releaseLostHold { releaseHeldMiddleButton() }
            // An app on the exception list keeps the plain native click, so a
            // three-finger click means to it what it always meant (issue #358).
            if MouseAppExceptions.shared.excludesPointerTarget(.middleClick, at: event.location) {
                return Unmanaged.passUnretained(event)
            }
            stateLock.lock()
            let count = fingerCount
            let age = now - lastFrameUptime
            let settledFor = now - fingerCountSince
            stateLock.unlock()
            let sinceLastTransformEnd = tapStateLock.withLock { lastTransformEnd }
            let action = MiddleClickSupport.actionForClick(
                fingerCount: count,
                frameAge: age,
                settledFor: settledFor,
                sinceLastTransformEnd: sinceLastTransformEnd.map { now - $0 },
                systemDragGestureEnabled: dragGestureEnabled(now: now)
            )
            switch action {
            case .passThrough:
                return Unmanaged.passUnretained(event)
            case .swallow:
                tapStateLock.withLock { suppressedButtonSequence = true }
                return nil
            case .transform:
                let targetPID = event.getIntegerValueField(.eventTargetUnixProcessID)
                tapStateLock.withLock {
                    middleButtonHeld = true
                    middleButtonHeldSince = now
                    middleButtonTargetPID = targetPID > 0 ? pid_t(targetPID) : nil
                }
                return Unmanaged.passUnretained(asMiddle(event, type: .otherMouseDown))
            }
        case .leftMouseDragged, .rightMouseDragged:
            let (held, suppressed) = tapStateLock.withLock {
                (middleButtonHeld, suppressedButtonSequence)
            }
            if held {
                return Unmanaged.passUnretained(asMiddle(event, type: .otherMouseDragged))
            }
            return suppressed ? nil : Unmanaged.passUnretained(event)
        case .leftMouseUp, .rightMouseUp:
            tapStateLock.lock()
            if suppressedButtonSequence {
                suppressedButtonSequence = false
                tapStateLock.unlock()
                return nil
            }
            guard middleButtonHeld else {
                tapStateLock.unlock()
                return Unmanaged.passUnretained(event)
            }
            middleButtonHeld = false
            middleButtonTargetPID = nil
            lastTransformEnd = now
            tapStateLock.unlock()
            return Unmanaged.passUnretained(asMiddle(event, type: .otherMouseUp))
        default:
            return Unmanaged.passUnretained(event)
        }
    }

    /// A transformed down must always get its matching middle-button up, even
    /// when the native release was lost or the event tap is being torn down.
    private func releaseHeldMiddleButton() {
        tapStateLock.lock()
        suppressedButtonSequence = false
        guard middleButtonHeld else {
            tapStateLock.unlock()
            return
        }
        middleButtonHeld = false
        let targetPID = middleButtonTargetPID
        middleButtonTargetPID = nil
        tapStateLock.unlock()
        let position = CGEvent(source: nil)?.location ?? .zero
        let event = CGEvent(mouseEventSource: CGEventSource(stateID: .hidSystemState),
                            mouseType: .otherMouseUp,
                            mouseCursorPosition: position,
                            mouseButton: .center)
        if let targetPID {
            event?.postToPid(targetPID)
        } else {
            event?.post(tap: .cghidEventTap)
        }
        // CGEvent posting is asynchronous. During app termination, keep this
        // process alive just long enough for WindowServer to deliver the up.
        Thread.sleep(forTimeInterval: 0.02)
        tapStateLock.withLock { lastTransformEnd = ProcessInfo.processInfo.systemUptime }
    }

    /// Rewrites the event in place: same position, timestamp and modifiers,
    /// but a middle-button event instead of its native button.
    private func asMiddle(_ event: CGEvent, type: CGEventType) -> CGEvent {
        event.type = type
        event.setIntegerValueField(.mouseEventButtonNumber, value: 2)
        return event
    }
}
