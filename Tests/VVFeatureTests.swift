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
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            suite.expect(false, "the VV config test suite can be created")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.removePersistentDomain(forName: suiteName)

        // A fresh install: seed the suite with exactly the registered defaults
        // and require that the mapping reproduces the host's own app config.
        // That is the promise the feature ships on: untouched, Sadoyo's VV
        // behaves like Sill's host, and Direct Wireless starts off (the user
        // chooses to open the nearby peer-to-peer door).
        for (key, value) in Defaults.registeredDefaults where key.hasPrefix("vv") {
            defaults.set(value, forKey: key)
        }
        let fresh = VVService.makeConfig(defaults: defaults)
        suite.expect(fresh.validated() == HostConfig.app,
               "a fresh install's stored defaults map to Sill's own host config")
        suite.expect(!fresh.directWireless,
               "Direct Wireless starts off, so a fresh install never opens the peer-to-peer door")
        suite.expect(fresh.remotePort == HostConfig.defaultRemotePort,
               "the fresh remote port is Sill's default 7455")

        // Drive the boolean switches both ways explicitly, so the assertion is
        // about the key-by-key mapping and not about what an empty domain
        // happens to report (cfprefsd can serve a cached value).
        let switches = [DefaultsKey.vvRemoteAccess, DefaultsKey.vvRequirePairing,
                        DefaultsKey.vvInternetAccess, DefaultsKey.vvSendAudio,
                        DefaultsKey.vvShareClipboard, DefaultsKey.vvShareFiles,
                        DefaultsKey.vvVirtualDisplay, DefaultsKey.vvDirectWireless,
                        DefaultsKey.vvShareClipboardImages, DefaultsKey.vvHeadlessDisplay,
                        DefaultsKey.vvVirtualDesktop, DefaultsKey.vvPrioritizeSpeed,
                        DefaultsKey.vvOffConsoleView, DefaultsKey.vvDarkenKeysLock,
                        DefaultsKey.vvLockAfterSession]
        defaults.removePersistentDomain(forName: suiteName)
        for key in switches { defaults.set(true, forKey: key) }
        let on = VVService.makeConfig(defaults: defaults)
        suite.expect(on.directWireless && on.remoteAccess && on.requirePairing
                && on.internetAccess && on.sendAudio && on.shareClipboard
                && on.shareClipboardImages && on.shareFiles && on.virtualDisplay
                && on.headlessDisplay && on.virtualDesktop && on.prioritizeSpeed
                && on.offConsoleView && on.darkenKeysLock && on.lockAfterSession,
               "each stored switch reaches its HostConfig field")
        for key in switches { defaults.set(false, forKey: key) }
        let off = VVService.makeConfig(defaults: defaults)
        suite.expect(!off.directWireless && !off.remoteAccess && !off.requirePairing
                && !off.internetAccess && !off.sendAudio && !off.shareClipboard
                && !off.shareClipboardImages && !off.shareFiles && !off.virtualDisplay
                && !off.headlessDisplay && !off.virtualDesktop && !off.prioritizeSpeed
                && !off.offConsoleView && !off.darkenKeysLock && !off.lockAfterSession,
               "every driven switch set off maps to off")

        // Quality is stored in Mbps and in a capture scale; the mapping must
        // turn them into the host's bits-per-second and scale.
        defaults.removePersistentDomain(forName: suiteName)
        defaults.set(60, forKey: DefaultsKey.vvMaxFPS)
        defaults.set(25, forKey: DefaultsKey.vvBitrateMbps)
        defaults.set(1, forKey: DefaultsKey.vvCaptureScale)
        defaults.set(8, forKey: DefaultsKey.vvAwayBitrateMbps)
        defaults.set(1, forKey: DefaultsKey.vvAwayCaptureScale)
        defaults.set(2, forKey: DefaultsKey.vvDarkenScreen)
        defaults.set(30, forKey: DefaultsKey.vvDarkenWait)
        defaults.set(5, forKey: DefaultsKey.vvLockWait)
        defaults.set(30, forKey: DefaultsKey.vvVirtualDesktopHz)
        defaults.set("1920x1080@2", forKey: DefaultsKey.vvVirtualDesktopSize)
        let quality = VVService.makeConfig(defaults: defaults)
        suite.expect(quality.maxFPS == 60 && quality.bitrate == 25_000_000
                && quality.captureScale == 1 && quality.awayBitrate == 8_000_000
                && quality.awayCaptureScale == 1,
               "Mbps and capture scale map to the host's bits-per-second and scale")
        suite.expect(quality.darkenScreen == .any
                && quality.darkenWait == .long && quality.lockWait == .short
                && quality.virtualDesktopHz == 30 && quality.virtualDesktopSize == "1920x1080@2",
               "the enum and picker knobs map from their stored form")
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
