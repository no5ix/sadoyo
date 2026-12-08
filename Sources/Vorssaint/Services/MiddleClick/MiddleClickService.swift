// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import Combine
import CoreGraphics
import Foundation

/// Middle-click emulation for trackpads: a settled three-finger physical
/// click becomes a middle click (mouse wheel click), and an opt-in tap mode
/// fires it from a light three- or four-finger tap (issue #161). A moving
/// three-finger drag remains a drag. By default taps,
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
/// A single-tap mode of this service is deferred while a trackpad double tap
/// may follow on the same finger count. A second tap cancels the pending click
/// before the shortcut is sent.
final class MiddleClickService: ObservableObject, MultitouchContactListener {
    static let shared = MiddleClickService()

    @Published private(set) var isRunning = false
    /// Middle click started but MultitouchSupport gave it no touch device, so
    /// no contact can ever arrive. A pause or session switch clears it.
    @Published private(set) var touchDeviceMissing = false
    /// Finger counts whose single tap this service leaves to a trackpad double
    /// tap, for Settings to explain the short arbitration delay. `yieldedTapFingers`
    /// is the copy the contact thread reads.
    @Published private(set) var tapYieldedFingers: Set<Int> = []

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    /// Guards the tap port above and the press state below: the callback runs
    /// on the pointer thread while the main thread arms and tears the feature
    /// down.
    private let tapStateLock = NSLock()
    /// The frames this service listens to, and the mirror of the relay's "no
    /// touch device" answer. The relay owns the device list, the
    /// registrations, the wake observer and the hotplug observers.
    private var relayObservation: AnyCancellable?
    /// Whether presses are turned into middle clicks. Off while the service
    /// runs only for the radial menu's tap. Guarded by `tapStateLock`.
    private var middleClickOn = false
    /// Convert a primary-button sequence only after raw multitouch confirms
    /// a physical three-finger press. The HID-level tap intercepts it before
    /// WindowServer/application delivery, avoiding a second session-level click.
    private var transformedButtonSequence = false
    /// A duplicate primary sequence was dropped; its drag and up are dropped too.
    private var suppressedButtonSequence = false
    /// When the last transformed click finished, for the bounce guard.
    private var lastTransformEnd: TimeInterval?

    /// Contact state shared between the multitouch callback thread and the
    /// main thread; every access goes through `stateLock`.
    private let stateLock = NSLock()
    /// HID mouse-down can beat the next raw touch frame by a few milliseconds.
    /// Wait briefly for that frame before deciding whether to pass the click
    /// through; the event tap holds the original event, so a native drag is
    /// delayed slightly but never discarded or replayed out of order.
    private let physicalPressCondition = NSCondition()
    private var physicalPressSignalGeneration: UInt64 = 0
    private var fingerCount = 0
    private var lastFrameUptime: TimeInterval = 0
    /// When the contact count last changed, for the press settle guard.
    private var fingerCountSince: TimeInterval = 0
    /// Sticky for one contact chord: sampled from raw MTTouch pressure frames.
    private var threeFingerPhysicalPressDetected = false
    /// The last positive raw-pressure frame. A stale pressure spike must not
    /// turn a later three-finger drag into a middle-button drag.
    private var threeFingerPhysicalPressUptime: TimeInterval?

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
    /// A three-finger middle-click waits briefly when the same fingers may complete a shortcut.
    private var middleTapGeneration = 0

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
            tap: .cghidEventTap,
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
        // Discard an unresolved physical press before tearing down the event tap.
        cancelPendingPhysicalPress()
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
            transformedButtonSequence = false
            suppressedButtonSequence = false
        }
        stateLock.lock()
        fingerCount = 0
        lastFrameUptime = 0
        fingerCountSince = 0
        threeFingerPhysicalPressDetected = false
        threeFingerPhysicalPressUptime = nil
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
        if count != 3 {
            threeFingerPhysicalPressDetected = false
            threeFingerPhysicalPressUptime = nil
        } else if MultitouchBridge.hasPhysicalPress(touches: touches, count: count) {
            threeFingerPhysicalPressDetected = true
            threeFingerPhysicalPressUptime = now
        }
        let geometry = (tapFingers > 0 || radialMenuTapFingers > 0)
            ? MultitouchBridge.touchGeometry(touches: touches, count: count)
            : nil
        if tapFingers > 0 || radialMenuTapFingers > 0 {
            firedFingers = trackTapLocked(count: count, geometry: geometry, now: now)
        }
        let radialMenuFingers = radialMenuTapFingers
        let physicalPressFrame = threeFingerPhysicalPressDetected
            && threeFingerPhysicalPressUptime == now
        stateLock.unlock()
        if physicalPressFrame {
            physicalPressCondition.lock()
            physicalPressSignalGeneration &+= 1
            physicalPressCondition.broadcast()
            physicalPressCondition.unlock()
        }
        if let firedFingers {
            if firedFingers == radialMenuFingers {
                let doubleTapEnabled = TrackpadGestureService.doubleTapArmedFingers(
                    available: AppFeature.trackpadGestures.isAvailable
                ).contains(4)
                DispatchQueue.main.async { [weak self] in
                    self?.scheduleRadialMenuTap(doubleTapMayFollow: doubleTapEnabled)
                }
            } else {
                let doubleTapMayFollow = stateLock.withLock { yieldedTapFingers.contains(firedFingers) }
                scheduleMiddleTap(doubleTapMayFollow: doubleTapMayFollow)
            }
        }
    }

    /// The single tap remains available alongside the four-finger double tap.
    /// It waits only for the double-tap gap; a second tap cancels it before the
    /// recognizer sends its shortcut.
    private func scheduleRadialMenuTap(doubleTapMayFollow: Bool) {
        radialMenuTapGeneration += 1
        let generation = radialMenuTapGeneration
        let delay = doubleTapMayFollow
            ? TrackpadGestureSupport.doubleTapMaxGap + 0.08
            : 0
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.radialMenuTapGeneration == generation else { return }
            RadialMenuService.shared.toggleFromTrackpad()
        }
    }

    func cancelPendingRadialMenuTap() {
        radialMenuTapGeneration += 1
    }

    /// Defers a single middle-click only when a configured double tap may follow.
    /// The second tap cancels it before the shortcut is sent.
    private func scheduleMiddleTap(doubleTapMayFollow: Bool) {
        middleTapGeneration += 1
        let generation = middleTapGeneration
        let delay = doubleTapMayFollow ? TrackpadGestureSupport.doubleTapMaxGap + 0.08 : 0
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.middleTapGeneration == generation else { return }
            self.postMiddleTap()
        }
    }

    func cancelPendingMiddleTap() {
        middleTapGeneration += 1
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
                                                         tapFingers: tapCandidateFingers,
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
            cancelPendingPhysicalPress()
            let enabled = AppFeature.middleClick.isAvailable
                && UserDefaults.standard.bool(forKey: DefaultsKey.middleClickEnabled)
                || stateLock.withLock { radialMenuTapFingers > 0 }
            let shouldRearm = SessionActivitySupport.tapShouldRun(
                featureWanted: enabled,
                accessibilityGranted: AXIsProcessTrusted(),
                sessionIsActive: SessionActivity.shared.isActive
            )
            let port = tapStateLock.withLock { tap }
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

        let now = ProcessInfo.processInfo.systemUptime
        switch type {
        case .leftMouseDown, .rightMouseDown:
            physicalPressCondition.lock()
            let observedGeneration = physicalPressSignalGeneration
            physicalPressCondition.unlock()

            stateLock.lock()
            if tapStartUptime != nil { tapSawButton = true }
            var count = fingerCount
            var age = now - lastFrameUptime
            var settledFor = now - fingerCountSince
            var physicalPressDetected = threeFingerPhysicalPressDetected
                && MiddleClickSupport.physicalPressIsFresh(now: now, sampledAt: threeFingerPhysicalPressUptime)
            stateLock.unlock()

            // Raw MultitouchSupport and HID events are delivered on different
            // threads. If the physical press frame is just behind mouse-down,
            // briefly hold this event until that frame arrives. Returning the
            // original event unchanged keeps three-finger drag intact.
            if count == 3, age >= 0, age <= MiddleClickSupport.fingerFreshness,
               settledFor >= MiddleClickSupport.minimumSettle, !physicalPressDetected {
                physicalPressCondition.lock()
                let deadline = Date().addingTimeInterval(MiddleClickSupport.physicalPressArbitrationWait)
                while physicalPressSignalGeneration == observedGeneration {
                    if !physicalPressCondition.wait(until: deadline) { break }
                }
                physicalPressCondition.unlock()
                let refreshedNow = ProcessInfo.processInfo.systemUptime
                stateLock.lock()
                count = fingerCount
                age = refreshedNow - lastFrameUptime
                settledFor = refreshedNow - fingerCountSince
                physicalPressDetected = threeFingerPhysicalPressDetected
                    && MiddleClickSupport.physicalPressIsFresh(now: refreshedNow, sampledAt: threeFingerPhysicalPressUptime)
                stateLock.unlock()
            }

            tapStateLock.lock()
            guard middleClickOn else {
                tapStateLock.unlock()
                return Unmanaged.passUnretained(event)
            }
            if transformedButtonSequence || suppressedButtonSequence {
                suppressedButtonSequence = true
                tapStateLock.unlock()
                return nil
            }
            let sinceLastTransformEnd = lastTransformEnd.map { now - $0 }
            tapStateLock.unlock()

            if MouseAppExceptions.shared.excludesPointerTarget(.middleClick, at: event.location) {
                return Unmanaged.passUnretained(event)
            }
            let action = MiddleClickSupport.actionForClick(
                fingerCount: count,
                frameAge: age,
                settledFor: settledFor,
                physicalPressDetected: physicalPressDetected,
                sinceLastTransformEnd: sinceLastTransformEnd
            )
            switch action {
            case .passThrough:
                return Unmanaged.passUnretained(event)
            case .swallow:
                tapStateLock.withLock { suppressedButtonSequence = true }
                return nil
            case .transform:
                // Keep the native sequence and change only its button identity.
                // No deferred replay means macOS three-finger drag is not broken.
                tapStateLock.withLock { transformedButtonSequence = true }
                event.type = .otherMouseDown
                event.setIntegerValueField(.mouseEventButtonNumber, value: Int64(CGMouseButton.center.rawValue))
                return Unmanaged.passUnretained(event)
            }

        case .leftMouseDragged, .rightMouseDragged:
            let state = tapStateLock.withLock { (transformedButtonSequence, suppressedButtonSequence) }
            if state.1 { return nil }
            guard state.0 else { return Unmanaged.passUnretained(event) }
            event.type = .otherMouseDragged
            event.setIntegerValueField(.mouseEventButtonNumber, value: Int64(CGMouseButton.center.rawValue))
            return Unmanaged.passUnretained(event)

        case .leftMouseUp, .rightMouseUp:
            tapStateLock.lock()
            if suppressedButtonSequence {
                suppressedButtonSequence = false
                tapStateLock.unlock()
                return nil
            }
            guard transformedButtonSequence else {
                tapStateLock.unlock()
                return Unmanaged.passUnretained(event)
            }
            transformedButtonSequence = false
            lastTransformEnd = now
            tapStateLock.unlock()
            event.type = .otherMouseUp
            event.setIntegerValueField(.mouseEventButtonNumber, value: Int64(CGMouseButton.center.rawValue))
            return Unmanaged.passUnretained(event)

        default:
            return Unmanaged.passUnretained(event)
        }
    }

    /// Reset any partially observed primary-button sequence during teardown.
    private func cancelPendingPhysicalPress() {
        tapStateLock.withLock {
            transformedButtonSequence = false
            suppressedButtonSequence = false
        }
    }
}