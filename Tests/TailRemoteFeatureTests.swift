// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Regression tests for the TailRemote feature: its place in the feature
/// catalog, the one start/stop rule the runtime and the settings page share,
/// and the completeness of its localized words in every language.
///
/// These do not boot the vendored host, open a window, bind a port, or ask
/// for a permission. They assert the decisions that route a feature switch
/// to a running host, which is the part that can be checked without
/// granting Screen Recording and connecting a real tailnet.
enum TailRemoteFeatureTests {
    static func run(_ suite: TestSuite) {
        catalogChecks(suite)
        startStopRuleChecks(suite)
        localizationChecks(suite)
    }

    private static func catalogChecks(_ suite: TestSuite) {
        suite.expect(AppFeature.tailRemote.group == .tools,
               "TailRemote lives in the tools group, beside the other remote-control host")
        suite.expect(!AppFeature.tailRemote.installedByDefault,
               "TailRemote is opt-in: an update never starts a listening host by itself")
        suite.expect(AppFeature.tailRemote.enabledKeys == [DefaultsKey.tailRemoteEnabled],
               "TailRemote has one master switch that boots the host")
        suite.expect(AppFeature.tailRemote.permissions.contains(.screenRecording)
                && AppFeature.tailRemote.permissions.contains(.accessibility),
               "TailRemote declares the permissions the host uses")
        suite.expect(AppFeature.tailRemote.settingsDestination.page == .tailRemote,
               "the hub tile opens TailRemote's own settings page")
        suite.expect(AppFeature.tailRemote.availabilityKey == DefaultsKey.featureAvailable("tailRemote"),
               "TailRemote's availability key is derived from its stable raw value")
        suite.expect(AppFeature.allCases.contains(.tailRemote)
                && AppFeature.features(in: .tools).contains(.tailRemote),
               "TailRemote is installed by the tools group's feature list")
        // An enable key that is not registered would never start on a fresh
        // launch, so its default belongs in the registered set.
        suite.expect(Defaults.registeredDefaults[DefaultsKey.tailRemoteEnabled] as? Bool == false,
               "the TailRemote switch defaults off, so nothing listens before it is chosen")
    }

    private static func startStopRuleChecks(_ suite: TestSuite) {
        // The rule is the feature gate AND the switch: a feature that is not
        // installed never runs, and an installed feature with its switch off
        // never runs. Only both-on boots the host, which is what
        // syncAtLaunch relies on for the auto-start requirement.
        suite.expect(!TailRemoteService.shouldRun(featureInstalled: false, enabled: false),
               "uninstalled and off: no host")
        suite.expect(!TailRemoteService.shouldRun(featureInstalled: false, enabled: true),
               "uninstalled (a saved switch) must not boot the host after a hub uninstall")
        suite.expect(!TailRemoteService.shouldRun(featureInstalled: true, enabled: false),
               "installed and off: no host")
        suite.expect(TailRemoteService.shouldRun(featureInstalled: true, enabled: true),
               "installed and on: the host runs, at launch included")
    }

    private static func localizationChecks(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            let text = FeatureStrings.tailRemote(language)
            let fields = [text.title, text.hubDescription, text.toggleName, text.caption,
                          text.runningNow, text.notRunning, text.needsPermissions,
                          text.permissionsHeading, text.screenRecordingPermission,
                          text.accessibilityPermission, text.openSettings, text.openHub,
                          text.syncTailnet, text.statusConnected, text.statusLocal,
                          text.configurationHeading, text.embeddedNote]
            suite.expect(fields.allSatisfy { !$0.isEmpty },
                   "TailRemote words are complete in \(language.rawValue)")
        }
    }
}
