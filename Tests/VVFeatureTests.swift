// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import SillHostCore

/// Regression tests for the VV remote-control feature: its place in the feature
/// catalog, the one start/stop rule the runtime and settings share, the mapping
/// from Sadoyo's stored preferences onto the host's configuration, and the
/// completeness of its localized words in every language.
///
/// These do not start the host, open a socket, ask for a permission, or touch a
/// device. They assert the decisions that route a feature switch to a running
/// server, which is the part that can be checked without a Mac that is
/// streaming and an iPhone on the same network.
enum VVFeatureTests {
    static func run(_ suite: TestSuite) {
        catalogChecks(suite)
        startStopRuleChecks(suite)
        configMappingChecks(suite)
        localizationChecks(suite)
    }

    private static func catalogChecks(_ suite: TestSuite) {
        suite.expect(AppFeature.vv.group == .tools, "VV lives in the tools group")
        suite.expect(!AppFeature.vv.installedByDefault,
               "VV is opt-in: an update never installs a remote-control server by itself")
        suite.expect(AppFeature.vv.enabledKeys == [DefaultsKey.vvEnabled],
               "VV has one master switch that starts the server")
        suite.expect(AppFeature.vv.permissions.contains(.screenRecording)
                && AppFeature.vv.permissions.contains(.accessibility)
                && AppFeature.vv.permissions.contains(.microphone),
               "VV declares the three permissions the host uses")
        suite.expect(AppFeature.vv.settingsDestination.page == .vv,
               "the hub tile opens VV's own settings page")
        suite.expect(AppFeature.vv.availabilityKey == DefaultsKey.featureAvailable("vv"),
               "VV's availability key is derived from its stable raw value")
        suite.expect(AppFeature.allCases.contains(.vv)
                && AppFeature.features(in: .tools).contains(.vv),
               "VV is installed by the tools group's feature list")
        // An enable key that is not registered would never start on a fresh
        // launch, so its default belongs in the registered set.
        suite.expect(Defaults.registeredDefaults[DefaultsKey.vvEnabled] as? Bool == false,
               "the VV switch defaults off, so the server never runs before it is chosen")
    }

    private static func startStopRuleChecks(_ suite: TestSuite) {
        // The rule is the feature gate AND the switch: a feature that is not
        // installed never runs, and an installed feature with its switch off
        // never runs. Only both-on starts the server, which is what
        // syncAtLaunch relies on for the auto-start requirement.
        suite.expect(!VVService.shouldRun(featureInstalled: false, enabled: false),
               "uninstalled and off: no server")
        suite.expect(!VVService.shouldRun(featureInstalled: false, enabled: true),
               "uninstalled (a saved switch) must not start the host after a hub uninstall")
        suite.expect(!VVService.shouldRun(featureInstalled: true, enabled: false),
               "installed and off: no server")
        suite.expect(VVService.shouldRun(featureInstalled: true, enabled: true),
               "installed and on: the server runs, at launch included")
    }

    private static func configMappingChecks(_ suite: TestSuite) {
        let suiteName = "vorss.tests.vvconfig"
        if let defaults = UserDefaults(suiteName: suiteName) {
            defaults.removePersistentDomain(forName: suiteName)
            // Drive every mapped knob explicitly, both ways, so the assertion
            // is about the key-by-key mapping and not about what an empty
            // domain happens to report (cfprefsd can serve a cached value).
            let drivenKeys = [DefaultsKey.vvRemoteAccess, DefaultsKey.vvRequirePairing,
                              DefaultsKey.vvInternetAccess, DefaultsKey.vvSendAudio,
                              DefaultsKey.vvShareClipboard, DefaultsKey.vvShareFiles,
                              DefaultsKey.vvVirtualDisplay]
            for key in drivenKeys { defaults.set(false, forKey: key) }
            let off = VVService.makeConfig(defaults: defaults)
            suite.expect(!off.remoteAccess && !off.requirePairing && !off.internetAccess
                    && !off.sendAudio && !off.shareClipboard && !off.shareFiles
                    && !off.virtualDisplay,
                   "every driven knob set off maps to off")
            for key in drivenKeys { defaults.set(true, forKey: key) }
            let on = VVService.makeConfig(defaults: defaults)
            suite.expect(on.remoteAccess && on.requirePairing && on.internetAccess
                    && on.sendAudio && on.shareClipboard && on.shareFiles
                    && on.virtualDisplay,
                   "each stored switch reaches its HostConfig field")
            // The knobs Sadoyo does not drive keep the host's own validated
            // defaults; the remote port in particular is the unassigned 7455.
            suite.expect(on.remotePort == HostConfig.defaultRemotePort,
                   "the remote port keeps Sill's default")
            defaults.removePersistentDomain(forName: suiteName)
        } else {
            suite.expect(false, "the VV config test suite can be created")
        }
    }

    private static func localizationChecks(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            let text = FeatureStrings.vv(language)
            let fields = [text.title, text.hubDescription, text.toggleName, text.caption,
                          text.runningNow, text.needsPermissions, text.pairingHeading,
                          text.pairingCaption, text.startToPair, text.codeLabel, text.linkLabel,
                          text.behaviorHeading, text.exposureHeading, text.requirePairingLabel]
            suite.expect(fields.allSatisfy { !$0.isEmpty },
                   "VV's settings words are complete (\(language.rawValue))")
            suite.expect(!text.title.contains("\u{2014}") && !text.hubDescription.contains("\u{2014}"),
                   "no em-dash in VV's visible strings (\(language.rawValue))")
        }
    }
}
