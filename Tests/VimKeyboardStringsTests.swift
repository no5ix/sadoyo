// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The Vim keyboard page and the Spotify ad muter page are built from one string
/// table each: there is no other copy on either page. So the tables are checked
/// name by name here. A field missing from one of the fifteen languages is a
/// blank label on a real page, and a field renamed in a table is a field the
/// page stops finding.
///
/// Keycap notation stays out of the tables on purpose. `⌥←`, `⌘Z` and
/// "Control Option Command Shift U" are notation and key names, so the checks
/// below insist that the notation is identical in every language, while the
/// six category labels a row is filed under must be translated and must not
/// collide with each other.
enum VimKeyboardStringsTests {
    /// The names of the Vim keyboard page, exactly as the page reads them.
    private static let vimFields: [String] = [
        "title", "subtitle", "footer", "enable",
        "categoryNavigation", "categorySelection", "categoryDeletion",
        "categoryLineMotion", "categoryCharacters", "categorySystem",
        "emitsLabel",
        "modifierRemapTitle", "modifierRemapFooter", "modifierRemapEnable", "escapeFooter",
        "accessibility", "openAccessibility", "retry",
        "mappingClearedTitle", "mappingClearedBody", "mappingForeign", "mappingRefused",
        "secureInputFooter", "shortcutColumn", "resetAction", "resetAllAction",
        "conflictsFooter", "reservedFooter", "unusableFooter", "refusedFooter",
        "runningFooter", "offFooter",
    ]

    /// The names of the ad muter page, plus the one field the service itself
    /// reads when it posts the notice about a taught advertisement.
    private static let adMuterFields: [String] = [
        "title", "subtitle", "footer", "enable",
        "thaiRuleTitle", "thaiRuleFooter",
        "knownAdsTitle", "knownAdsFooter", "knownAdsAdd", "knownAdsRemove",
        "knownAdsEmpty", "knownAdsCount",
        "notRunningFooter", "runningFooter", "unavailableFooter", "accessibilityFooter",
        "resetAction", "learnedTitle",
    ]

    private static let vimCategories: [String] = [
        "categoryNavigation", "categorySelection", "categoryDeletion",
        "categoryLineMotion", "categoryCharacters", "categorySystem",
    ]

    /// Copy is never a note to the writer. Checked on the text as written: "todo"
    /// in lower case would condemn honest Portuguese and Spanish.
    private static let placeholders = ["TODO", "FIXME", "TBD", "XXX", "???", "...",
                                       "Lorem", "lorem", "placeholder", "%@", "%s", "%lld"]

    static func run(_ suite: TestSuite) {
        suite.expect(vimFields.count == Set(vimFields).count && adMuterFields.count == Set(adMuterFields).count,
                     "the two field lists name each field once")
        suite.expect(VimKeyboardCategory.allCases.count == vimCategories.count,
                     "the page labels one section per VimKeyboardCategory case")

        let escapeKey = "Control Option Command Shift U"
        let learnKey = "Control Option Command Shift A"

        for (language, _) in LocalizationTests.languages {
            let prefix = "\(language.rawValue)"
            let vim = LocalizationTests.fields(FeatureStrings.vimKeyboard(language))
            let muter = LocalizationTests.fields(FeatureStrings.spotifyAdMuter(language))

            LocalizationTests.check(FeatureStrings.vimKeyboard(language),
                                    against: FeatureStrings.vimKeyboard(.enUS),
                                    name: "vimKeyboard/\(prefix)", suite: suite)
            LocalizationTests.check(FeatureStrings.spotifyAdMuter(language),
                                    against: FeatureStrings.spotifyAdMuter(.enUS),
                                    name: "spotifyAdMuter/\(prefix)", suite: suite)

            suite.expect(Set(vim.keys) == Set(vimFields),
                         "vimKeyboard/\(prefix) has exactly the page's fields, \(vimFields.count) of them")
            suite.expect(Set(muter.keys) == Set(adMuterFields),
                         "spotifyAdMuter/\(prefix) has exactly the page's fields, \(adMuterFields.count) of them")

            // The six sections, translated and distinguishable.
            let labels = vimCategories.compactMap { vim[$0] }
            suite.expect(labels.count == vimCategories.count && Set(labels).count == labels.count,
                         "vimKeyboard/\(prefix) names its \(vimCategories.count) sections apart")

            // Notation and key names stay as notation.
            suite.expect(vim["escapeFooter"].map { $0.contains(escapeKey) } == true
                             && vim["reservedFooter"].map { $0.contains(escapeKey) } == true,
                         "vimKeyboard/\(prefix) names the escape hatch key in full")
            suite.expect(muter["knownAdsFooter"].map { $0.contains(learnKey) } == true
                             && muter["knownAdsEmpty"].map { $0.contains(learnKey) } == true,
                         "spotifyAdMuter/\(prefix) names the learn key in full")
            suite.expect(vim["title"].map { $0.contains("Vim") } == true,
                         "vimKeyboard/\(prefix) keeps the name of the keyboard in its title")
            suite.expect(muter["title"].map { $0.contains("Spotify") } == true,
                         "spotifyAdMuter/\(prefix) keeps the app it watches in its title")

            // The count is one number, in the same place, in every language.
            suite.expect(TestFormat.parse(muter["knownAdsCount"] ?? "")?.arguments == [1: "d"],
                         "spotifyAdMuter/\(prefix) counts the remembered ads with one integer")

            for (name, text) in Array(vim) + Array(muter) {
                suite.expect(!placeholders.contains { text.contains($0) },
                             "\(name)/\(prefix) carries no placeholder text")
                suite.expect(text == text.trimmingCharacters(in: .whitespacesAndNewlines),
                             "\(name)/\(prefix) has no stray whitespace")
            }

            // The fork names itself Sadoyo, in every language, and never the
            // upstream name.
            let everyText = Array(vim.values) + Array(muter.values)
            suite.expect(everyText.allSatisfy { !$0.contains("Vorssaint") },
                         "\(prefix) never names the upstream application")
            suite.expect(vim.values.contains { $0.contains("Sadoyo") }
                             && muter.values.contains { $0.contains("Sadoyo") },
                         "\(prefix) names this application Sadoyo on both pages")

            // The state lines say what the service does, not what a build flag is.
            suite.expect(vim["offFooter"].map { !$0.isEmpty && !$0.contains(escapeKey) } == true
                             && vim["runningFooter"].map { !$0.isEmpty } == true
                             && vim["unusableFooter"].map { !$0.isEmpty } == true,
                         "vimKeyboard/\(prefix) states the on, off and unusable lines")
        }

        // The English anchors the page is built around.
        let english = FeatureStrings.vimKeyboard(.enUS)
        suite.expect(english.emitsLabel == "Sends" && english.shortcutColumn == "Shortcut",
                     "the Vim keyboard table names its two columns")
        suite.expect(english.mappingForeign != english.mappingRefused
                         && english.mappingClearedTitle != english.mappingClearedBody,
                     "the three remap outcomes are three separate lines")
        suite.expect(english.categoryLineMotion == "Line motion",
                     "the line motion section is labeled in English")

        let muter = FeatureStrings.spotifyAdMuter(.enUS)
        suite.expect(muter.runningFooter.contains("0.6") && muter.runningFooter.contains("0.8"),
                     "the ad muter states the fade lengths it runs on")
        suite.expect(muter.notRunningFooter != muter.runningFooter
                         && muter.unavailableFooter != muter.notRunningFooter,
                     "the ad muter's three state lines are three lines")
    }
}
