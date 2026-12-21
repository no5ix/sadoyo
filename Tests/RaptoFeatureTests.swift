// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Regression tests for the Rapto feature: its place in the feature
/// catalog, the one start/stop rule the runtime and the settings page share,
/// and the completeness of its localized words in every language.
///
/// These do not boot the vendored runtime, open a window, install a global
/// hotkey, or ask for a permission. They assert the decisions that route a
/// feature switch to a running window manager, which is the part that can be
/// checked without granting Accessibility and arranging real windows.
enum RaptoFeatureTests {
    static func run(_ suite: TestSuite) {
        catalogChecks(suite)
        startStopRuleChecks(suite)
        localizationChecks(suite)
    }

    private static func catalogChecks(_ suite: TestSuite) {
        suite.expect(AppFeature.rapto.group == .tools,
               "Rapto lives in the tools group")
        suite.expect(!AppFeature.rapto.installedByDefault,
               "Rapto is opt-in: an update never installs a tiling window manager by itself")
        suite.expect(AppFeature.rapto.enabledKeys == [DefaultsKey.raptoEnabled],
               "Rapto has one master switch that boots the tiling runtime")
        suite.expect(AppFeature.rapto.permissions.contains(.accessibility)
                && AppFeature.rapto.permissions.contains(.screenRecording),
               "Rapto declares the permissions the runtime uses")
        suite.expect(AppFeature.rapto.settingsDestination.page == .rapto,
               "the hub tile opens Rapto's own settings page")
        suite.expect(AppFeature.rapto.availabilityKey == DefaultsKey.featureAvailable("rapto"),
               "Rapto's availability key is derived from its stable raw value")
        suite.expect(AppFeature.allCases.contains(.rapto)
                && AppFeature.features(in: .tools).contains(.rapto),
               "Rapto is installed by the tools group's feature list")
        // An enable key that is not registered would never start on a fresh
        // launch, so its default belongs in the registered set.
        suite.expect(Defaults.registeredDefaults[DefaultsKey.raptoEnabled] as? Bool == false,
               "the Rapto switch defaults off, so nothing arranges windows before it is chosen")
    }

    private static func startStopRuleChecks(_ suite: TestSuite) {
        // The rule is the feature gate AND the switch: a feature that is not
        // installed never runs, and an installed feature with its switch off
        // never runs. Only both-on boots the runtime, which is what
        // syncAtLaunch relies on for the auto-start requirement.
        suite.expect(!RaptoService.shouldRun(featureInstalled: false, enabled: false),
               "uninstalled and off: no runtime")
        suite.expect(!RaptoService.shouldRun(featureInstalled: false, enabled: true),
               "uninstalled (a saved switch) must not boot the runtime after a hub uninstall")
        suite.expect(!RaptoService.shouldRun(featureInstalled: true, enabled: false),
               "installed and off: no runtime")
        suite.expect(RaptoService.shouldRun(featureInstalled: true, enabled: true),
               "installed and on: the runtime runs, at launch included")
    }

    private static func localizationChecks(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            let text = FeatureStrings.rapto(language)
            let fields = [text.title, text.hubDescription, text.toggleName, text.caption,
                          text.runningNow, text.pausedNow, text.notRunning, text.needsPermissions,
                          text.permissionsHeading, text.accessibilityPermission,
                          text.screenRecordingPermission, text.openSettings,
                          text.pauseTiling, text.resumeTiling,
                          text.configurationHeading, text.embeddedNote]
            suite.expect(fields.allSatisfy { !$0.isEmpty },
                   "Rapto's settings words are complete (\(language.rawValue))")
            suite.expect(!text.title.contains("\u{2014}") && !text.hubDescription.contains("\u{2014}")
                    && !text.caption.contains("\u{2014}") && !text.embeddedNote.contains("\u{2014}"),
                   "no em-dash in Rapto's visible strings (\(language.rawValue))")
        }
    }
}
