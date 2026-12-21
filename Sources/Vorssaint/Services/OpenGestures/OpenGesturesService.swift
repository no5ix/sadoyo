// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CMultitouch
import Combine
import Model
import OpenGestures
import SwiftUI

/// Sadoyo's OpenGestures feature: it runs the vendored OpenGestures engine
/// (the Model, Recognizer, Config, Windows, Actions, CMultitouch,
/// MultitouchBridge, and AppCore modules under ThirdParty/OpenGestures)
/// inside this app, so raw trackpad contacts, per-device gesture
/// recognition, the config-file bindings, the action runner, and the
/// gesture editor all work the way the standalone OpenGestures app works,
/// under Sadoyo's menu bar, settings, and permission flow.
///
/// It follows the repository's one-binding-per-feature rule: FeatureRuntime
/// calls `syncWithPreferences()` at launch and whenever the feature's
/// availability, its switch, or a permission it needs changes. The feature
/// lives in the Features hub (`.openGestures`); installing it and turning its
/// switch on boots the engine immediately and on every later launch. Nothing
/// about the engine runs before the feature is installed, because the binding
/// is the only thing that instantiates this singleton.
///
/// The engine's frames come from the app's one MultitouchSupport listener,
/// `MultitouchContactRelay` (ADR 0017): the vendored `MultitouchBridge` never
/// opens the devices inside Sadoyo. The engine's own pressure events use a
/// listen-only CGEvent tap, which shares the stream harmlessly. See
/// [ADR 0036](docs/decisions/0036-opengestures-vendored-trackpad-gestures.md).
@MainActor
final class OpenGesturesService: ObservableObject {
    static let shared = OpenGesturesService()

    /// True while the engine is recognising gestures (the vendored engine is
    /// running with its relay subscription armed).
    @Published private(set) var isRunning = false
    /// Live Accessibility state the settings page shows.
    @Published private(set) var accessibilityGranted = false

    private var permissionPoll: Timer?

    private init() {}

    /// Whether the engine should be running: the feature is installed in the
    /// hub AND its switch is on. Injectable so the rule is testable without
    /// real UserDefaults. Pure (no main-actor state), so it is nonisolated.
    nonisolated static func shouldRun(
        featureInstalled: Bool = AppFeature.openGestures.isAvailable,
        enabled: Bool = UserDefaults.standard.bool(forKey: DefaultsKey.openGesturesEnabled)) -> Bool {
        featureInstalled && enabled
    }

    /// The single start/stop decision the runtime and the settings page share.
    func syncWithPreferences() {
        let wanted = Self.shouldRun()
        refreshPermissionState()
        guard wanted != isRunning || (wanted && permissionPoll == nil) else { return }
        if wanted {
            OpenGesturesEmbeddedEngine.shared.startup(frameSource: OpenGesturesTouchSource.shared)
            isRunning = OpenGesturesEmbeddedEngine.shared.isRunning
            startPermissionPoll()
        } else {
            OpenGesturesEmbeddedEngine.shared.shutdown()
            isRunning = false
            stopPermissionPoll()
        }
    }

    /// OpenGestures' own configuration surface (its settings window content:
    /// gesture list, editor, general, permissions, about) for embedding in
    /// the settings page.
    var settingsRootView: AnyView {
        OpenGesturesEmbeddedEngine.shared.settingsRootView
    }

    func refreshPermissionState() {
        OpenGesturesEmbeddedEngine.shared.refreshAccessibility()
        accessibilityGranted = OpenGesturesEmbeddedEngine.shared.accessibilityGranted
    }

    private func startPermissionPoll() {
        guard permissionPoll == nil else { return }
        permissionPoll = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isRunning else { return }
                self.refreshPermissionState()
                // A grant lets the vendored engine rebuild its window tracker
                // and pressure tap; keep the published state in step.
                self.isRunning = OpenGesturesEmbeddedEngine.shared.isRunning
            }
        }
    }

    private func stopPermissionPoll() {
        permissionPoll?.invalidate()
        permissionPoll = nil
    }
}

/// The host-backed frame source the vendored engine plugs into instead of its
/// own MultitouchBridge: it subscribes to the app's single MultitouchSupport
/// listener (ADR 0017) and converts the relay's raw contact array into the
/// engine's `Model.TouchFrame` values with upstream's exact conversion rules
/// (`OGFrameConversion`, shared with the vendored bridge).
///
/// Frames arrive on the framework's callback thread and go straight to the
/// engine's per-device pipeline, exactly as they did for the standalone
/// OpenGestures bridge: the handler is quick and thread-safe, and the engine
/// hops to the main actor only for recognised gestures.
final class OpenGesturesTouchSource: MultitouchContactListener, TouchFrameSource, @unchecked Sendable {
    static let shared = OpenGesturesTouchSource()

    private let lock = NSLock()
    private var handler: (@Sendable (Int, TouchFrame) -> Void)?
    /// Device addresses (MTDeviceRef) seen since the last start/rebuild, for
    /// the engine's log and restart check.
    private var seenDevices: Set<Int> = []

    var onDevicesRebuilt: (@Sendable () -> Void)? {
        get { lock.withLock { rebuilt } }
        set { lock.withLock { rebuilt = newValue } }
    }

    private var rebuilt: (@Sendable () -> Void)?

    /// Sadoyo: internal (not private) so the feature tests can build a source
    /// and exercise the frame conversion and the rebuild bookkeeping directly,
    /// without the relay subscription.
    init() {}

    var deviceCount: Int { lock.withLock { seenDevices.count } }

    // MARK: TouchFrameSource (called on the main thread by the engine)

    func start(perDevice onFrame: @escaping @Sendable (Int, TouchFrame) -> Void) {
        installHandler(onFrame)
        MultitouchContactRelay.shared.subscribe(self)
    }

    /// Sadoyo: install the frame handler without touching the relay. The
    /// engine path goes through `start`; the tests use this directly.
    func installHandler(_ onFrame: @escaping @Sendable (Int, TouchFrame) -> Void) {
        lock.withLock { handler = onFrame }
    }

    func stop() {
        lock.withLock {
            handler = nil
            seenDevices = []
        }
        MultitouchContactRelay.shared.unsubscribe(self)
    }

    func restart(between: () -> Void) {
        // The relay rebuilds its own registrations on wake and hotplug; the
        // engine only needs its per-device state dropped, keyed by the device
        // addresses that change across the rebuild.
        between()
        lock.withLock { seenDevices = [] }
    }

    // MARK: MultitouchContactListener (framework callback thread)

    func multitouchContactFrame(device: Int, timestamp: Double, fingerCount: Int, touches: UnsafeMutableRawPointer?) {
        let handler = lock.withLock { self.handler }
        guard let handler else { return }
        let count = Int32(max(0, min(fingerCount, OGFrameConversion.maxTouches)))
        let frame = TouchFrame(timestamp: timestamp,
                               touches: OGFrameConversion.touches(from: touches?.assumingMemoryBound(to: MTTouch.self),
                                                                  count: count))
        lock.withLock { seenDevices.insert(device) }
        handler(device, frame)
    }

    /// The device-less path exists for the other listeners' protocol; this
    /// source implements the device-aware one above.
    func multitouchContactFrame(fingerCount: Int, touches: UnsafeMutableRawPointer?) {}

    func multitouchDevicesRebuilt() {
        lock.withLock { seenDevices = [] }
        // Delivered on the main thread by the relay (its wake and hotplug
        // paths run there); the engine hops to itself with assumeIsolated.
        lock.withLock { rebuilt }?()
    }
}
