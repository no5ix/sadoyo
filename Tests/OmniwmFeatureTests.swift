// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

// OmniWM: the Sadoyo feature that hosts the vendored OmniWM tiling window
// manager. The engine lives in ThirdParty/OmniWM and is GPL-2.0-only
// licensed; Sadoyo's wrapper is the registration in FeatureCatalog and the
// OmniwmFeatureService. These tests cover the wrapper, not upstream's engine.

import AppKit
import Foundation

enum OmniwmFeatureTests {
    static func run(_ suite: TestSuite) {
        registration(suite)
        defaults(suite)
        shouldRun(suite)
        teardown(suite)
    }

    // MARK: - Registration

    private static func registration(_ suite: TestSuite) {
        suite.expect(AppFeature.omniwm.group == .windowsDock,
                     "omniwm is a windows/dock feature")
        suite.expect(AppFeature.omniwm.symbolName == "square.grid.2x2",
                     "omniwm has its own tile symbol")
        suite.expect(AppFeature.omniwm.enabledKeys == [DefaultsKey.omniwmEnabled],
                     "omniwm has exactly one enable key")
        suite.expect(AppFeature.omniwm.permissions == [.accessibility, .screenRecording],
                     "omniwm needs Accessibility (required) and Screen Recording (optional)")
        suite.expect(!AppFeature.omniwm.installedByDefault,
                     "omniwm ships opt-in")

        let settings = AppFeature.omniwm.settingsDestination
        suite.expect(settings.page == .omniwm,
                     "omniwm opens its own settings page")
        suite.expect(FeatureVisibilitySupport.features(for: .omniwm) == [.omniwm],
                     "the omniwm page gates exactly the omniwm feature")
        let directoryPages = SettingsDirectory.sections(
            .enUS, language: .enUS
        ).flatMap(\.items).map(\.page)
        suite.expect(directoryPages.contains(.omniwm),
                     "the settings directory carries the omniwm entry")
    }

    // MARK: - Defaults

    private static func defaults(_ suite: TestSuite) {
        suite.expect(Defaults.registeredDefaults[DefaultsKey.omniwmEnabled] as? Bool == false,
                     "omniwm's switch registers as an off default")
    }

    // MARK: - The standing rule

    private static func shouldRun(_ suite: TestSuite) {
        suite.expect(OmniwmFeatureService.shouldRun(featureInstalled: true, enabled: true,
                                                    systemSupported: true),
                     "installed + enabled + supported runs")
        suite.expect(!OmniwmFeatureService.shouldRun(featureInstalled: false, enabled: true,
                                                     systemSupported: true),
                     "uninstalled never runs, even with a saved switch")
        suite.expect(!OmniwmFeatureService.shouldRun(featureInstalled: true, enabled: false,
                                                     systemSupported: true),
                     "switched off never runs")
        suite.expect(!OmniwmFeatureService.shouldRun(featureInstalled: true, enabled: true,
                                                     systemSupported: false),
                     "an OS below the engine's floor never runs, even switched on")
    }

    // MARK: - Teardown leaves no scheduled work behind

    private static func teardown(_ suite: TestSuite) {
        // The engine's stop() cancels its IPC server, config script, service
        // lifecycle, observers, and flushes settings/state. The wrapper only
        // needs to report the engine's own running flag honestly: it starts
        // false on a fresh process, and syncWithPreferences() on a feature
        // that is not installed does not flip it.
        MainActor.assumeIsolated {
            suite.expect(!OmniwmFeatureService.shared.isRunning,
                         "the service reports not-running in the test host")
            OmniwmFeatureService.shared.syncWithPreferences()
            suite.expect(!OmniwmFeatureService.shared.isRunning,
                         "syncing with uninstalled preferences keeps the engine down")
        }
    }
}
