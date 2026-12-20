// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import ThawModuleKit
import TriggersCore

/// Regression tests for the Thaw window-manager feature: its place in the
/// feature catalog, the one start/stop rule the runtime and settings share, the
/// vendored Thaw modules the service genuinely reaches, the truth this build
/// tells about its window-management engine, and the completeness of its
/// localized words in every language.
///
/// These do not load a window, ask for a permission, or switch a Space. They
/// assert the decisions that route a feature switch to the loaded spine, which
/// is the part that can be checked without the engine (not compiled in this
/// build) and without a granted Accessibility prompt.
enum ThawFeatureTests {
    static func run(_ suite: TestSuite) {
        catalogChecks(suite)
        startStopRuleChecks(suite)
        engineBoundaryChecks(suite)
        vendoredModuleChecks(suite)
        localizationChecks(suite)
    }

    private static func catalogChecks(_ suite: TestSuite) {
        suite.expect(AppFeature.thaw.group == .tools, "Thaw lives in the tools group")
        suite.expect(!AppFeature.thaw.installedByDefault,
               "Thaw is opt-in: an update never installs a window manager by itself")
        suite.expect(AppFeature.thaw.enabledKeys == [DefaultsKey.thawEnabled],
               "Thaw has one master switch that loads the spine")
        suite.expect(AppFeature.thaw.permissions.contains(.accessibility)
                && AppFeature.thaw.permissions.contains(.screenRecording)
                && !AppFeature.thaw.permissions.contains(.microphone),
               "Thaw declares Accessibility and Screen Recording, and no microphone")
        suite.expect(AppFeature.thaw.onboardingPermissions == [.accessibility, .screenRecording],
               "Thaw's onboarding explains exactly the two grants it asks for")
        suite.expect(AppFeature.thaw.settingsDestination.page == .thaw,
               "the hub tile opens Thaw's own settings page")
        suite.expect(AppFeature.thaw.availabilityKey == DefaultsKey.featureAvailable("thaw"),
               "Thaw's availability key is derived from its stable raw value")
        suite.expect(AppFeature.allCases.contains(.thaw)
                && AppFeature.features(in: .tools).contains(.thaw),
               "Thaw is installed by the tools group's feature list")
        // An enable key that is not registered would never start on a fresh
        // launch, so its default belongs in the registered set.
        suite.expect(Defaults.registeredDefaults[DefaultsKey.thawEnabled] as? Bool == false,
               "the Thaw switch defaults off, so nothing loads before it is chosen")
    }

    private static func startStopRuleChecks(_ suite: TestSuite) {
        // The rule is the feature gate AND the switch: a feature that is not
        // installed never loads, and an installed feature with its switch off
        // never loads. Only both-on loads, which is what the runtime binding
        // relies on for the auto-start requirement.
        suite.expect(!ThawService.shouldRun(featureInstalled: false, enabled: false),
               "uninstalled and off: nothing loads")
        suite.expect(!ThawService.shouldRun(featureInstalled: false, enabled: true),
               "uninstalled (a saved switch) must not load after a hub uninstall")
        suite.expect(!ThawService.shouldRun(featureInstalled: true, enabled: false),
               "installed and off: nothing loads")
        suite.expect(ThawService.shouldRun(featureInstalled: true, enabled: true),
               "installed and on: the spine loads, at launch included")
    }

    private static func engineBoundaryChecks(_ suite: TestSuite) {
        // The build's own answer, and the promise the UI makes with it: no
        // window management is claimed. A default must never flip it, so it is
        // a constant, not a preference.
        suite.expect(!ThawService.engineIsCompiled,
               "this build does not compile Thaw's window-management engine in")
    }

    private static func vendoredModuleChecks(_ suite: TestSuite) {
        // The service reaches the vendored archives, so the static libraries
        // build.sh links are genuinely used and not dead weight.
        suite.expect(ThawService.moduleIdentifiers() == ModuleIdentifier.allCases
                && ModuleIdentifier.allCases.count == 3,
               "the service reads Thaw's module identities out of ThawModuleKit")
        let name = ThawService.profileSwitchName(.willApply, hostBundleIdentifier: "com.sadoyo.app")
        suite.expect(name.rawValue == "com.sadoyo.app.module.profile.willApply"
                && name.rawValue == ProfileSwitch.notificationName(.willApply,
                                                                  hostBundleIdentifier: "com.sadoyo.app").rawValue,
               "the profile-switch name is built by ThawModuleKit and scoped to this host")
        suite.expect(ThawService.profileSwitchName(.didApply, hostBundleIdentifier: "com.sadoyo.app")
                .rawValue.hasSuffix(".module.profile.didApply"),
               "the didApply switch name is the other phase of the same scheme")
        // A profile switch built from a notification's user info round-trips,
        // which is the contract the modules use to talk to Thaw.
        let switchInfo = ProfileSwitch(profileID: UUID(), profileName: "Work",
                                       previousProfileID: nil, previousProfileName: nil)
        suite.expect(ProfileSwitch(userInfo: switchInfo.userInfo) == switchInfo,
               "Thaw's profile switch survives its notification user info")
        let url = ThawService.moduleRequestURL(callbackScheme: "sadoyo-thaw", requestID: "req-1")
        suite.expect(url.scheme == "thaw" && url.host == "list-items"
                && url == ThawCommands.listItems(callbackScheme: "sadoyo-thaw", requestID: "req-1"),
               "the thaw:// request is built by TriggersCore, and this build only builds it")
    }

    private static func localizationChecks(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            let text = FeatureStrings.thaw(language)
            let fields = [text.title, text.hubDescription, text.toggleName, text.caption,
                          text.runningNow, text.notRunning, text.needsPermissions,
                          text.engineHeading, text.engineNotice, text.engineStatusLabel,
                          text.engineUnavailable, text.configurationHeading,
                          text.openConfiguration, text.permissionsHeading,
                          text.accessibilityPermission, text.screenRecordingPermission,
                          text.menuMasterCaption, text.menuEngineNotice,
                          text.menuPermissionsHeading, text.menuOpenPrivacy,
                          text.menuSettings, text.menuQuit]
            suite.expect(fields.allSatisfy { !$0.isEmpty },
                   "Thaw's settings words are complete (\(language.rawValue))")
            suite.expect(!text.title.contains("\u{2014}") && !text.hubDescription.contains("\u{2014}"),
                   "no em-dash in Thaw's visible strings (\(language.rawValue))")
            // The page must never claim the engine: the notice is what tells
            // the truth in every language.
            suite.expect(text.engineNotice.lowercased().contains("not enabled"),
                   "Thaw states that the window-management engine is not enabled (\(language.rawValue))")
        }
    }
}
