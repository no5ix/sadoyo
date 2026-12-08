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
    /// A physical primary or secondary press is currently being relayed as a
    /// middle button, so its drag and release must transform too.
    private var middleButtonHeld = false
    /// A duplicate native down was dropped; its drag and up must be dropped as
    /// well instead of leaking an orphan event or ending the real held click.
    private var suppressedButtonSequence = false
    /// The process that received the transformed down. A recovery up targets
    /// the same process even while this app is terminating.
    private var middleButtonTargetPID: pid_t?
    /// Original primary down retained until the contact either stays still
    /// (middle click) or moves far enough to become macOS's three-finger drag.
    private var middleButtonOriginalDown: CGEvent?
    /// The middle down was rolled back into a primary drag; its native up must pass through.
    private var primaryDragRestored = false
    /// When the hold began; a hold without its release for far too long means
    /// the up was lost (tap briefly disabled), and the flag must not keep
    /// swallowing clicks forever.
    private var middleButtonHeldSince: TimeInterval = 0
    /// When the last transformed click finished, for the bounce guard.
    private var lastTransformEnd: TimeInterval?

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
    /// Movement accumulated while exactly three fingers are down. This lets
    /// the physical-click path leave a moving three-finger drag to macOS.
    private var pressContactStartPosition: (x: Float, y: Float)?
    private var pressContactStartSpread: Float?
    private var pressContactMaxMovement: Float = 0
    private var pressContactMaxSpreadChange: Float = 0
    private var pressContactPositionUnavailable = false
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
        resetPressContactLocked()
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
            middleButtonOriginalDown = nil
            primaryDragRestored = false
        }
        stateLock.lock()
        fingerCount = 0
        lastFrameUptime = 0
        fingerCountSince = 0
        resetTapCandidateLocked()
        resetPressContactLocked()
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
        let geometry = (count == 3 || tapFingers > 0 || radialMenuTapFingers > 0)
            ? MultitouchBridge.touchGeometry(touches: touches, count: count)
            : nil
        if count == 3 {
            if pressContactStartPosition == nil && !pressContactPositionUnavailable {
                if let geometry {
                    pressContactStartPosition = geometry.center
                    pressContactStartSpread = geometry.spread
                } else {
                    // Once a frame is unreadable, don't infer that the
                    // unobserved movement was stationary.
                    pressContactPositionUnavailable = true
                }
            } else if let start = pressContactStartPosition, let geometry {
                let dx = abs(geometry.center.x - start.x)
                let dy = abs(geometry.center.y - start.y)
                pressContactMaxMovement = max(pressContactMaxMovement, max(dx, dy))
                if let spread = pressContactStartSpread {
                    pressContactMaxSpreadChange = max(pressContactMaxSpreadChange,
                                                      abs(geometry.spread - spread))
                }
            } else {
                pressContactPositionUnavailable = true
            }
        } else {
            resetPressContactLocked()
        }
        if tapFingers > 0 || radialMenuTapFingers > 0 {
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

    private func resetPressContactLocked() {
        pressContactStartPosition = nil
        pressContactStartSpread = nil
        pressContactMaxMovement = 0
        pressContactMaxSpreadChange = 0
        pressContactPositionUnavailable = false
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
            let maxMovement = pressContactMaxMovement
            let maxSpreadChange = pressContactMaxSpreadChange
            let positionUnavailable = pressContactPositionUnavailable
            stateLock.unlock()
            let sinceLastTransformEnd = tapStateLock.withLock { lastTransformEnd }
            let action = MiddleClickSupport.actionForClick(
                fingerCount: count,
                frameAge: age,
                settledFor: settledFor,
                maxMovement: maxMovement,
                maxSpreadChange: maxSpreadChange,
                positionUnavailable: positionUnavailable,
                sinceLastTransformEnd: sinceLastTransformEnd.map { now - $0 }
            )
            switch action {
            case .passThrough:
                return Unmanaged.passUnretained(event)
            case .swallow:
                tapStateLock.withLock { suppressedButtonSequence = true }
                return nil
            case .transform:
                // If the original event cannot be retained, leave it native:
                // without it a later drag could not be restored safely.
                guard let originalDown = CGEventCreateCopy(event) else {
                    return Unmanaged.passUnretained(event)
                }
                let targetPID = event.getIntegerValueField(.eventTargetUnixProcessID)
                tapStateLock.withLock {
                    middleButtonHeld = true
                    middleButtonHeldSince = now
                    middleButtonTargetPID = targetPID > 0 ? pid_t(targetPID) : nil
                    middleButtonOriginalDown = originalDown
                    primaryDragRestored = false
                }
                return Unmanaged.passUnretained(asMiddle(event, type: .otherMouseDown))
            }
        case .leftMouseDragged, .rightMouseDragged:
            let (held, suppressed) = tapStateLock.withLock {
                (middleButtonHeld, suppressedButtonSequence)
            }
            if held {
                let movement = stateLock.withLock { pressContactMaxMovement }
                if MiddleClickSupport.shouldRestorePrimaryDrag(maxMovement: movement) {
                    return restorePrimaryDrag(from: event)
                }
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
            if primaryDragRestored {
                primaryDragRestored = false
                tapStateLock.unlock()
                return Unmanaged.passUnretained(event)
            }
            guard middleButtonHeld else {
                tapStateLock.unlock()
                return Unmanaged.passUnretained(event)
            }
            middleButtonHeld = false
            middleButtonTargetPID = nil
            middleButtonOriginalDown = nil
            lastTransformEnd = now
            tapStateLock.unlock()
            return Unmanaged.passUnretained(asMiddle(event, type: .otherMouseUp))
        default:
            return Unmanaged.passUnretained(event)
        }
    }

    /// If a stationary three-finger press starts as a middle click but then
    /// moves, restore the original primary down before passing the drag through.
    /// This lets macOS's three-finger drag win even when its drag threshold is
    /// crossed just after the initial physical click event.
    private func restorePrimaryDrag(from dragEvent: CGEvent) -> Unmanaged<CGEvent>? {
        tapStateLock.lock()
        guard middleButtonHeld, let originalDown = middleButtonOriginalDown else {
            tapStateLock.unlock()
            return Unmanaged.passUnretained(dragEvent)
        }
        middleButtonHeld = false
        middleButtonOriginalDown = nil
        let targetPID = middleButtonTargetPID
        middleButtonTargetPID = nil
        primaryDragRestored = true
        tapStateLock.unlock()

        let middleUp = CGEvent(mouseEventSource: CGEventSource(stateID: .hidSystemState),
                               mouseType: .otherMouseUp,
                               mouseCursorPosition: dragEvent.location,
                               mouseButton: .center)
        if let targetPID {
            middleUp?.postToPid(targetPID)
            originalDown.postToPid(targetPID)
        } else {
            middleUp?.post(tap: .cghidEventTap)
            originalDown.post(tap: .cghidEventTap)
        }
        return Unmanaged.passUnretained(dragEvent)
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
        middleButtonOriginalDown = nil
        primaryDragRestored = false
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
