// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import QDuoKit

/// Regression tests for the QDuo text-selection popup: its place in the feature
/// catalog, the route from the feature to its settings page, the one start/stop
/// rule the runtime and the page share, the seam Sadoyo built into the vendored
/// module (`QDuoKit`), the Markdown seams that replaced MarkdownUI and cmark,
/// the language mapping over QDuo's two shipped tables, and the completeness of
/// Sadoyo's own words in every language.
///
/// These do not start the popup, install a hotkey, read a selection, ask for a
/// permission, open a panel, or send a request. The popup's own engine is
/// QDuo's, tested upstream; what is Sadoyo's is the routing, the lifecycle
/// switch, and the seams, and that is what is asserted here.
enum QDuoFeatureTests {
    static func run(_ suite: TestSuite) {
        catalogChecks(suite)
        settingsRouteChecks(suite)
        lifecycleChecks(suite)
        seamChecks(suite)
        markdownChecks(suite)
        languageChecks(suite)
        localizationChecks(suite)
        tableChecks(suite)
    }

    // MARK: - Catalog

    private static func catalogChecks(_ suite: TestSuite) {
        suite.expect(AppFeature.qduo.group == .tools, "QDuo lives in the tools group")
        suite.expect(!AppFeature.qduo.installedByDefault,
               "QDuo is opt-in: a fresh install does not install it")
        suite.expect(AppFeature.qduo.enabledKeys == [DefaultsKey.qduoEnabled],
               "one switch, qduoEnabled, engages the popup")
        suite.expect(AppFeature.qduo.availabilityKey == "featureAvailable.qduo",
               "the hub's availability key follows the feature's raw value")
        suite.expect(AppFeature.qduo.permissions.contains(.accessibility),
               "the popup names Accessibility, the permission selection reading needs")
        suite.expect(!AppFeature.qduo.symbolName.isEmpty, "the hub tile has an icon")
        suite.expect(DefaultsKey.qduoEnabled == "qduoEnabled",
               "the switch key is the stable one the hub and the page share")
    }

    // MARK: - Settings route

    private static func settingsRouteChecks(_ suite: TestSuite) {
        suite.expect(AppFeature.qduo.settingsDestination.page == .qduo,
               "the feature opens its own settings page")
        suite.expect(FeatureVisibilitySupport.features(for: .qduo) == [.qduo],
               "the page is gated by the feature, so an uninstall hides it")
    }

    // MARK: - Lifecycle

    private static func lifecycleChecks(_ suite: TestSuite) {
        MainActor.assumeIsolated { lifecycleChecksOnMain(suite) }
    }

    @MainActor
    private static func lifecycleChecksOnMain(_ suite: TestSuite) {
        // A fresh test run has no installed QDuo: the binding must not create the
        // popup, because only the hub's install plus the switch may start it.
        QDuoService.shared.syncWithPreferences()
        suite.expect(!QDuoService.shared.isRunning,
               "an uninstalled QDuo stays stopped when the runtime syncs")
        suite.expect(!QDuoFeature.isRunning, "the vendored module has no feature state")
        // Turning the switch on without the hub's install must not start it either.
        let defaults = UserDefaults.standard
        let saved = defaults.object(forKey: DefaultsKey.qduoEnabled)
        defaults.set(true, forKey: DefaultsKey.qduoEnabled)
        QDuoService.shared.syncWithPreferences()
        suite.expect(!QDuoService.shared.isRunning,
               "the switch alone does not start an uninstalled feature")
        if let saved { defaults.set(saved, forKey: DefaultsKey.qduoEnabled) }
        else { defaults.removeObject(forKey: DefaultsKey.qduoEnabled) }
        QDuoService.shared.syncWithPreferences()
        suite.expect(!QDuoFeature.isRunning, "the sync leaves the module inert")
    }

    // MARK: - The seam's promises

    private static func seamChecks(_ suite: TestSuite) {
        MainActor.assumeIsolated { seamChecksOnMain(suite) }
    }

    @MainActor
    private static func seamChecksOnMain(_ suite: TestSuite) {
        suite.expect(QDuoFeature.configurationFileURL.lastPathComponent == "config.json",
               "the page names QDuo's own config file, not a Sadoyo copy of it")
        suite.expect(QDuoFeature.configurationFileURL.path.contains("/.config/"),
               "the config file stays in the XDG directory QDuo has always used")
        // Stopping a feature that was never started is the shutdown path the
        // runtime takes on uninstall; it must be a plain no-op.
        QDuoFeature.stop()
        suite.expect(!QDuoFeature.isRunning, "stop() on an idle feature is a no-op")
    }

    // MARK: - Markdown seams (MarkdownUI and cmark are not vendored)

    private static func markdownChecks(_ suite: TestSuite) {
        let blocks = QDuoMarkdown.blocks(in: "# Title\n\n- one\n- two\n\n```\nlet x = 1\n```\n\n> quoted\n\nline one\nline two")
        suite.expect(blocks.first == .heading(level: 1, content: "Title"),
               "a heading is its own block: \(blocks.first!)")
        suite.expect(blocks.contains(.list(ordered: false, start: 1, items: ["one", "two"])),
               "the bullet list keeps its items: \(blocks)")
        suite.expect(blocks.contains(.code("let x = 1")), "a fenced block keeps its text")
        suite.expect(blocks.contains(.quote(lines: ["quoted"])), "a quote keeps its lines")
        suite.expect(blocks.contains(.paragraph(lines: ["line one", "line two"])),
               "one line break inside a paragraph is kept, as the panel shows it")

        let export = ResultExport(markdown: "Grown **bold** words and [a link](https://example.com)\n\n<b>raw</b>")
        suite.expect(export.plain.contains("Grown bold words"),
               "Replace gets the marks stripped: \(export.plain)")
        suite.expect(export.plain.contains("a link") && !export.plain.contains("https://example.com"),
               "a link is its words in the plain form")
        suite.expect(export.html.contains("<strong>bold</strong>"), "the rich form keeps bold")
        suite.expect(export.html.contains("<a href=\"https://example.com\">a link</a>"),
               "the rich form keeps the address")
        suite.expect(!export.html.contains("<b>raw</b>") && export.html.contains("&lt;b&gt;raw&lt;/b&gt;"),
               "raw HTML in model output is escaped, never passed through")
        suite.expect(export.html.hasPrefix("<meta charset=\"utf-8\">"),
               "the HTML fragment says what it is")
    }

    // MARK: - Language over QDuo's two tables

    private static func languageChecks(_ suite: TestSuite) {
        suite.expect(QDuoLocale.tableCode("zh-TW") == "zh-Hans"
                     && QDuoLocale.tableCode("zh-HK") == "zh-Hans",
               "every Chinese Sadoyo language reads the Chinese table QDuo ships")
        suite.expect(QDuoLocale.tableCode("de") == "en" && QDuoLocale.tableCode("en-US") == "en",
               "the other languages read the English table, QDuo's own fallback")
        suite.expect(QDuoLocale.string(for: "qd.sadoyo.needFeature") == "qd.sadoyo.needFeature",
               "a key no table has falls back to the key, as NSLocalizedString did")
        QDuoLocale.setRequestedCode("zh-Hans")
        suite.expect(QDuoLocale.requestedCode == "zh-Hans", "the page's own override is remembered")
        QDuoLocale.setRequestedCode(nil)
        suite.expect(QDuoLocale.requestedCode == nil, "nil means follow Sadoyo's language")
    }

    // MARK: - Sadoyo's own words

    private static func localizationChecks(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            let text = FeatureStrings.qduo(language)
            let fields = [text.title, text.hubDescription, text.toggleName, text.caption,
                          text.runningNow, text.notRunning, text.accessibilityNeeded,
                          text.grantAccessibility, text.openAccessibilitySettings,
                          text.privacyHeading, text.privacyBody, text.pagesHeading,
                          text.configFileLabel, text.attribution]
            suite.expect(fields.allSatisfy { !$0.isEmpty },
                   "QDuo's settings words are complete (\(language.rawValue))")
            suite.expect(!fields.contains { $0.contains("\u{2014}") },
                   "no em-dash in QDuo's visible strings (\(language.rawValue))")
        }
    }

    // MARK: - QDuo's shipped tables

    /// The two tables QDuo ships, parsed from the repository copy the build
    /// stages into `Contents/Resources/QDuoL10n`. Parity between them is the
    /// rule: a key only in one language shows its raw key in the other.
    private static func tableChecks(_ suite: TestSuite) {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/QDuoL10n")
        let english = readTable(root.appendingPathComponent("en.lproj/QDuo.strings"))
        let chinese = readTable(root.appendingPathComponent("zh-Hans.lproj/QDuo.strings"))
        suite.expect(english.count > 500, "the English table is the full QDuo table (\(english.count) keys)")
        suite.expect(english.count == chinese.count,
               "the Chinese table has the same number of keys (\(chinese.count))")
        let missing = english.keys.filter { chinese[$0] == nil }
        suite.expect(missing.isEmpty, "every English key has a Chinese entry (\(missing.prefix(3).joined(separator: ", ")))")
        suite.expect(english.values.allSatisfy { !$0.isEmpty } && chinese.values.allSatisfy { !$0.isEmpty },
               "no table entry is empty")
        for key in ["qd.sadoyo.appSection.note", "qd.sadoyo.needFeature", "qd.sadoyo.needFeature.info"] {
            suite.expect(english[key] != nil && chinese[key] != nil,
                   "the Sadoyo seam's key is in both tables (\(key))")
        }
        suite.expect(english["page.general"] != nil, "the page titles QDuo's tabs use are in the table")
    }

    private static func readTable(_ url: URL) -> [String: String] {
        guard let data = try? Data(contentsOf: url),
              let parsed = try? PropertyListSerialization.propertyList(
                  from: data, options: [], format: nil) as? [String: String]
        else { return [:] }
        return parsed
    }
}
