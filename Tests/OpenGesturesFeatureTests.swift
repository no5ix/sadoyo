// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CMultitouch
import Foundation
import Model
import OpenGestures

/// Regression tests for the OpenGestures feature: its place in the feature
/// catalog, the one start/stop rule the runtime and the settings page share,
/// the completeness of its localized words in every language, and the
/// MultitouchSupport boundary of ADR 0017: the vendored engine must be fed by
/// the app's single relay listener, the frame conversion must match upstream's
/// rules, and a relay rebuild must drop per-device state.
///
/// These do not boot the vendored engine, open a window, run an action, or
/// ask for a permission. They assert the decisions that route a feature
/// switch to a running engine and keep one MultitouchSupport listener, which
/// is the part that can be checked without a trackpad gesture and a real app.
enum OpenGesturesFeatureTests {
    static func run(_ suite: TestSuite) {
        catalogChecks(suite)
        startStopRuleChecks(suite)
        frameSourceBoundaryChecks(suite)
        localizationChecks(suite)
    }

    private static func catalogChecks(_ suite: TestSuite) {
        suite.expect(AppFeature.openGestures.group == .mouseKeyboard,
               "OpenGestures lives in the mouse and keyboard group")
        suite.expect(!AppFeature.openGestures.installedByDefault,
               "OpenGestures is opt-in: an update never installs a trackpad watcher by itself")
        suite.expect(AppFeature.openGestures.enabledKeys == [DefaultsKey.openGesturesEnabled],
               "OpenGestures has one master switch that boots the engine")
        suite.expect(AppFeature.openGestures.permissions == [.accessibility],
               "OpenGestures declares Accessibility, the permission the engine uses")
        suite.expect(AppFeature.openGestures.settingsDestination.page == .openGestures,
               "the hub tile opens OpenGestures' own settings page")
        suite.expect(AppFeature.openGestures.availabilityKey == DefaultsKey.featureAvailable("openGestures"),
               "OpenGestures' availability key is derived from its stable raw value")
        suite.expect(AppFeature.allCases.contains(.openGestures)
                && AppFeature.features(in: .mouseKeyboard).contains(.openGestures),
               "OpenGestures is installed by the mouse group's feature list")
        // An enable key that is not registered would never start on a fresh
        // launch, so its default belongs in the registered set.
        suite.expect(Defaults.registeredDefaults[DefaultsKey.openGesturesEnabled] as? Bool == false,
               "the OpenGestures switch defaults off, so nothing watches before it is chosen")
    }

    private static func startStopRuleChecks(_ suite: TestSuite) {
        // The rule is the feature gate AND the switch: a feature that is not
        // installed never runs, and an installed feature with its switch off
        // never runs. Only both-on boots the engine, which is what
        // syncAtLaunch relies on for the auto-start requirement.
        suite.expect(!OpenGesturesService.shouldRun(featureInstalled: false, enabled: false),
               "uninstalled and off: no engine")
        suite.expect(!OpenGesturesService.shouldRun(featureInstalled: false, enabled: true),
               "uninstalled (a saved switch) must not boot the engine after a hub uninstall")
        suite.expect(!OpenGesturesService.shouldRun(featureInstalled: true, enabled: false),
               "installed and off: no engine")
        suite.expect(OpenGesturesService.shouldRun(featureInstalled: true, enabled: true),
               "installed and on: the engine runs, at launch included")
    }

    private static func frameSourceBoundaryChecks(_ suite: TestSuite) {
        // ADR 0017: one MultitouchSupport listener for the app. The relay
        // delivers the device-aware frame to every listener; the legacy
        // finger-count path must keep receiving frames through the default
        // forwarding, so the existing listeners are unaffected.
        final class LegacyOnly: MultitouchContactListener {
            var count = 0
            var devices: [Int] = []
            var rebuilt = 0
            func multitouchContactFrame(fingerCount: Int, touches: UnsafeMutableRawPointer?) {
                count += 1
            }
            func multitouchDevicesRebuilt() {
                rebuilt += 1
            }
        }
        let legacy = LegacyOnly()
        legacy.multitouchContactFrame(device: 42, timestamp: 1.0, fingerCount: 2, touches: nil)
        suite.expect(legacy.count == 1,
               "the device-aware delivery forwards to the legacy finger-count path")
        suite.expect(legacy.devices.isEmpty,
               "the legacy listener is not handed device state it did not ask for")

        // The host frame source: frames convert with upstream's rules, and
        // the per-device keys drop across a rebuild.
        let source = OpenGesturesTouchSource()
        var received: [(device: Int, frame: TouchFrame)] = []
        source.installHandler { device, frame in received.append((device, frame)) }

        var touch = MTTouch(frame: 0, timestamp: 1.5, identifier: 3, state: 4, fingerId: 1, handId: 0,
                            normalized: MTVector(position: MTPoint(x: 0.25, y: 0.75),
                                                 velocity: MTPoint(x: 1, y: -1)),
                            size: 1.4, zero1: 0, angle: 0, majorAxis: 0, minorAxis: 0,
                            absolute: MTVector(position: MTPoint(x: 0, y: 0), velocity: MTPoint(x: 0, y: 0)),
                            zero2: (0, 0), density: 0)
        var bogus = touch
        bogus.normalized.position.x = .nan
        var frames = [touch, bogus]
        frames.withUnsafeBufferPointer { buffer in
            source.multitouchContactFrame(device: 7, timestamp: 1.5, fingerCount: 2,
                                          touches: UnsafeMutableRawPointer(mutating: buffer.baseAddress))
        }
        suite.expect(received.count == 1, "a frame reaches the engine handler")
        if let (device, frame) = received.first {
            suite.expect(device == 7 && frame.timestamp == 1.5,
                   "the relay hands the engine the device address and frame time")
            suite.expect(frame.touches.count == 1 && frame.touches[0].id == 3
                    && frame.touches[0].x == 0.25 && frame.touches[0].y == 0.75
                    && frame.touches[0].size == 1.4 && frame.touches[0].state == 4,
                   "the conversion keeps finite contacts and drops bogus ones, as upstream does")
        }
        suite.expect(source.deviceCount == 1, "the source counts the devices it has seen")
        var betweenRan = false
        source.restart(between: { betweenRan = true })
        suite.expect(betweenRan && source.deviceCount == 0,
               "a relay rebuild drops the engine's per-device state (device addresses change)")

        // Frames with no handler (stopped) are dropped, not trapped.
        var afterStop: (Int, TouchFrame)?
        source.installHandler { device, frame in afterStop = (device, frame) }
        source.stop()
        source.stop()  // a second stop is a no-op unsubscribe
        withUnsafePointer(to: &touch) { pointer in
            source.multitouchContactFrame(device: 9, timestamp: 2.0, fingerCount: 1,
                                          touches: UnsafeMutableRawPointer(mutating: pointer))
        }
        suite.expect(afterStop == nil, "a stopped source delivers nothing")

        // The engine's restart check must not spin the rescan backoff when the
        // relay has not delivered a frame yet.
        let emptySource = OpenGesturesTouchSource()
        emptySource.restart(between: {})
        suite.expect(emptySource.deviceCount == 0,
               "a source that has seen no device reports no device (restart decides, no crash)")
    }

    private static func localizationChecks(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            let text = FeatureStrings.openGestures(language)
            let fields = [text.title, text.hubDescription, text.toggleName, text.caption,
                          text.runningNow, text.notRunning, text.needsPermissions,
                          text.permissionsHeading, text.accessibilityPermission,
                          text.configurationHeading, text.embeddedNote]
            suite.expect(fields.allSatisfy { !$0.isEmpty },
                   "OpenGestures' settings words are complete (\(language.rawValue))")
            suite.expect(!text.title.contains("\u{2014}") && !text.hubDescription.contains("\u{2014}")
                    && !text.caption.contains("\u{2014}") && !text.embeddedNote.contains("\u{2014}"),
                   "no em-dash in OpenGestures' visible strings (\(language.rawValue))")
        }
    }
}
