// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Regression tests for the Rootshell Terminal feature: its place in the
/// feature catalog, the one start/stop rule the runtime and the settings page
/// share, the config file the settings page writes for the vendored engine,
/// and the completeness of its localized words in every language.
///
/// These do not boot the vendored Ghostty engine, open a window, spawn a PTY,
/// or ask for a permission. They assert the decisions that route a feature
/// switch to a live engine, which is the part that can be checked without a
/// terminal window on screen.
enum RootshellFeatureTests {
    static func run(_ suite: TestSuite) {
        catalogChecks(suite)
        startStopRuleChecks(suite)
        configChecks(suite)
        localizationChecks(suite)
    }

    private static func catalogChecks(_ suite: TestSuite) {
        suite.expect(AppFeature.rootshell.group == .tools,
               "the rootshell terminal lives in the tools group, beside the other vendored engines")
        suite.expect(!AppFeature.rootshell.installedByDefault,
               "the terminal is opt-in: an update never boots a terminal engine by itself")
        suite.expect(AppFeature.rootshell.enabledKeys == [DefaultsKey.rootshellEnabled],
               "the terminal has one master switch that boots the engine")
        suite.expect(AppFeature.rootshell.permissions.isEmpty,
               "a local terminal window needs no TCC grant")
        suite.expect(AppFeature.rootshell.settingsDestination.page == .rootshell,
               "the hub tile opens the terminal's own settings page")
        suite.expect(AppFeature.rootshell.availabilityKey == DefaultsKey.featureAvailable("rootshell"),
               "the terminal's availability key is derived from its stable raw value")
        suite.expect(AppFeature.allCases.contains(.rootshell)
                && AppFeature.features(in: .tools).contains(.rootshell),
               "the terminal is installed by the tools group's feature list")
        // An enable key that is not registered would never start on a fresh
        // launch, so its default belongs in the registered set.
        suite.expect(Defaults.registeredDefaults[DefaultsKey.rootshellEnabled] as? Bool == false,
               "the terminal switch defaults off, so nothing boots before it is chosen")
        suite.expect(Defaults.registeredDefaults[DefaultsKey.rootshellFontSize] as? Int == 13
                && Defaults.registeredDefaults[DefaultsKey.rootshellScrollback] as? Int == 10000,
               "the terminal's configuration defaults are registered")
    }

    private static func startStopRuleChecks(_ suite: TestSuite) {
        // The rule is the feature gate AND the switch: a feature that is not
        // installed never runs, and an installed feature with its switch off
        // never runs. Only both-on boots the engine, which is what
        // syncAtLaunch relies on for the auto-start requirement.
        suite.expect(!RootshellService.shouldRun(featureInstalled: false, enabled: false),
               "uninstalled and off: no engine")
        suite.expect(!RootshellService.shouldRun(featureInstalled: false, enabled: true),
               "uninstalled (a saved switch) must not boot the engine after a hub uninstall")
        suite.expect(!RootshellService.shouldRun(featureInstalled: true, enabled: false),
               "installed and off: no engine")
        suite.expect(RootshellService.shouldRun(featureInstalled: true, enabled: true),
               "installed and on: the engine runs, at launch included")
    }

    private static func configChecks(_ suite: TestSuite) {
        // The settings page's choices become the engine's config text. Empty
        // choices must vanish so the engine's own defaults win, and every
        // rendered key is one the vendored engine parses.
        let suiteName = "vorss.tests.rootshell.config"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            suite.expect(false, "the rootshell config test suite opens")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set("", forKey: DefaultsKey.rootshellFontFamily)
        defaults.set("", forKey: DefaultsKey.rootshellTheme)
        defaults.set("", forKey: DefaultsKey.rootshellShell)
        defaults.set(0, forKey: DefaultsKey.rootshellFontSize)
        defaults.set(0, forKey: DefaultsKey.rootshellScrollback)
        let empty = RootshellConfig.text(from: defaults)
        suite.expect(!empty.contains("font-family")
                && !empty.contains("font-size")
                && !empty.contains("theme")
                && !empty.contains("scrollback-limit")
                && !empty.contains("command"),
               "empty choices write no keys, so ghostty's defaults win")
        defaults.set("JetBrainsMono Nerd Font", forKey: DefaultsKey.rootshellFontFamily)
        defaults.set(14, forKey: DefaultsKey.rootshellFontSize)
        defaults.set("Catppuccin Mocha", forKey: DefaultsKey.rootshellTheme)
        defaults.set(1234, forKey: DefaultsKey.rootshellScrollback)
        defaults.set("/bin/zsh", forKey: DefaultsKey.rootshellShell)
        let full = RootshellConfig.text(from: defaults)
        suite.expect(full.contains("font-family = JetBrainsMono Nerd Font")
                && full.contains("font-size = 14")
                && full.contains("theme = Catppuccin Mocha")
                && full.contains("scrollback-limit = 1234")
                && full.contains("command = /bin/zsh"),
               "every choice renders as the key the vendored engine reads")
    }

    private static func localizationChecks(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            let strings = FeatureStrings.rootshell(language)
            suite.expect(!strings.title.isEmpty
                    && !strings.hubDescription.isEmpty
                    && !strings.toggleName.isEmpty
                    && !strings.caption.isEmpty
                    && !strings.runningNow.isEmpty
                    && !strings.notRunning.isEmpty
                    && !strings.openTerminal.isEmpty
                    && !strings.configurationHeading.isEmpty
                    && !strings.engineNote.isEmpty
                    && !strings.fontLabel.isEmpty
                    && !strings.fontSizeLabel.isEmpty
                    && !strings.themeLabel.isEmpty
                    && !strings.scrollbackLabel.isEmpty
                    && !strings.shellLabel.isEmpty
                    && !strings.applyNote.isEmpty,
                   "rootshell terminal strings are complete (\(language.rawValue))")
            suite.expect(!strings.hubDescription.contains("\u{2014}")
                    && !strings.caption.contains("\u{2014}"),
                   "rootshell terminal strings avoid em-dashes (\(language.rawValue))")
        }
    }
}
