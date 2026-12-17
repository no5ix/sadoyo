// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Regression tests for the OpenClip feature: its place in the feature
/// catalog, the one start/stop rule the runtime and the settings page share,
/// and the completeness of its localized words in every language.
///
/// These do not boot the vendored engine, open a window, install a global
/// hotkey, or ask for a permission. They assert the decisions that route a
/// feature switch to a running engine, which is the part that can be checked
/// without granting Accessibility and selecting text in a real app.
enum OpenClipFeatureTests {
    static func run(_ suite: TestSuite) {
        catalogChecks(suite)
        startStopRuleChecks(suite)
        localizationChecks(suite)
    }

    private static func catalogChecks(_ suite: TestSuite) {
        suite.expect(AppFeature.openClip.group == .clipboardFiles,
               "OpenClip lives in the clipboard and files group")
        suite.expect(!AppFeature.openClip.installedByDefault,
               "OpenClip is opt-in: an update never installs a selection monitor by itself")
        suite.expect(AppFeature.openClip.enabledKeys == [DefaultsKey.openClipEnabled],
               "OpenClip has one master switch that boots the engine")
        suite.expect(AppFeature.openClip.permissions.contains(.accessibility)
                && AppFeature.openClip.permissions.contains(.screenRecording),
               "OpenClip declares the permissions the engine uses")
        suite.expect(AppFeature.openClip.settingsDestination.page == .openClip,
               "the hub tile opens OpenClip's own settings page")
        suite.expect(AppFeature.openClip.availabilityKey == DefaultsKey.featureAvailable("openClip"),
               "OpenClip's availability key is derived from its stable raw value")
        suite.expect(AppFeature.allCases.contains(.openClip)
                && AppFeature.features(in: .clipboardFiles).contains(.openClip),
               "OpenClip is installed by the clipboard group's feature list")
        // An enable key that is not registered would never start on a fresh
        // launch, so its default belongs in the registered set.
        suite.expect(Defaults.registeredDefaults[DefaultsKey.openClipEnabled] as? Bool == false,
               "the OpenClip switch defaults off, so nothing watches before it is chosen")
    }

    private static func startStopRuleChecks(_ suite: TestSuite) {
        // The rule is the feature gate AND the switch: a feature that is not
        // installed never runs, and an installed feature with its switch off
        // never runs. Only both-on boots the engine, which is what
        // syncAtLaunch relies on for the auto-start requirement.
        suite.expect(!OpenClipService.shouldRun(featureInstalled: false, enabled: false),
               "uninstalled and off: no engine")
        suite.expect(!OpenClipService.shouldRun(featureInstalled: false, enabled: true),
               "uninstalled (a saved switch) must not boot the engine after a hub uninstall")
        suite.expect(!OpenClipService.shouldRun(featureInstalled: true, enabled: false),
               "installed and off: no engine")
        suite.expect(OpenClipService.shouldRun(featureInstalled: true, enabled: true),
               "installed and on: the engine runs, at launch included")
    }

    private static func localizationChecks(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            let text = FeatureStrings.openClip(language)
            let fields = [text.title, text.hubDescription, text.toggleName, text.caption,
                          text.runningNow, text.notRunning, text.needsPermissions,
                          text.permissionsHeading, text.accessibilityPermission,
                          text.screenRecordingPermission, text.openSettings, text.showPopup,
                          text.configurationHeading, text.embeddedNote]
            suite.expect(fields.allSatisfy { !$0.isEmpty },
                   "OpenClip's settings words are complete (\(language.rawValue))")
            suite.expect(!text.title.contains("\u{2014}") && !text.hubDescription.contains("\u{2014}")
                    && !text.caption.contains("\u{2014}") && !text.embeddedNote.contains("\u{2014}"),
                   "no em-dash in OpenClip's visible strings (\(language.rawValue))")
        }
    }
}
