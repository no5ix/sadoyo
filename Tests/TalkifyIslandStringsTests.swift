// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The words a dictation session says in the island, and the permission
/// dialogs it needs, in every language Sadoyo speaks.
///
/// The captions belong to the session's state, so the rules a regression breaks
/// are the ones the person reading the island depends on: every language answers
/// (the switch is a compile-time exhaustive match, and adding a language to
/// `AppLanguage` is the regression that gets forgotten), the shaping caption
/// names the prompt the words are being shaped with — its one `%@` slot filled
/// with the prompt's own name, in every language, with the slot's argument
/// identity kept (`%@` is the whole point of the caption) — and the two captions
/// a session shows in sequence say different things in every language, in the
/// language, and never the English fallback.
///
/// The strict pattern is the one the app's own localization contract runs:
/// `LocalizationTests.check`, which compares every field of a language against
/// the English (same fields, nothing empty, no em-dash, and format arguments
/// keeping their positions and types). A ported caption that carried the source
/// app's name, or the fork's neighbour name, is the other thing this guards: the
/// dialogs the user reads name the app they opened.
enum TalkifyIslandStringsTests {
    private static let languages: [AppLanguage] = AppLanguage.allCases

    static func run(_ suite: TestSuite) {
        everyLanguageIsAnswered(suite)
        shapingNamesThePrompt(suite)
        sessionCaptionsAreTranslated(suite)
        theAppNamesItself(suite)
        strictLocalizationPattern(suite)
    }

    // MARK: - Coverage

    private static func everyLanguageIsAnswered(_ suite: TestSuite) {
        suite.expect(AppLanguage.allCases.count == 15,
                     "the app speaks fifteen languages, got \(AppLanguage.allCases.count)")
        suite.expect(Set(languages).count == AppLanguage.allCases.count,
                     "the island strings list every app language exactly once")

        // The captions the island's pages read, by name: a caption renamed away
        // from this list is a page that stops saying anything.
        let islandCaptions: Set<String> = ["listening", "latched", "finalizing", "shaping",
                                           "deadMicrophone", "cancelHint", "pageName",
                                           "dropToTranscribe", "dropHere", "transcribing"]
        let permissionCaptions: Set<String> = ["accessibilityTitle", "accessibilityBody", "relaunchTitle",
                                               "relaunchBody", "openSettings", "relaunch", "later"]
        for language in AppLanguage.allCases {
            let island = LocalizationTests.fields(TalkifyIslandStrings.text(language))
            suite.expect(Set(island.keys) == islandCaptions,
                         "the island captions are the ones the pages read in \(language.rawValue), got \(island.keys.sorted())")
            let emptyIsland = island.filter { $0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            suite.expect(emptyIsland.isEmpty,
                         "no island caption is empty in \(language.rawValue): \(emptyIsland.keys.sorted())")

            let permissions = LocalizationTests.fields(TalkifyPermissionStrings.text(language))
            suite.expect(Set(permissions.keys) == permissionCaptions,
                         "the permission dialogs carry every caption in \(language.rawValue), got \(permissions.keys.sorted())")
            let emptyPermissions = permissions.filter { $0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            suite.expect(emptyPermissions.isEmpty,
                         "no permission caption is empty in \(language.rawValue): \(emptyPermissions.keys.sorted())")
        }

        // The English is the shipped fallback: the island has to say what it
        // means with no translation in front of it, and asking for English has
        // to be the same text as the fallback constant.
        let english = TalkifyIslandStrings.enUS
        suite.expect(english.listening == "Listening…" && english.finalizing == "Finalizing…"
                         && english.pageName == "Dictation" && english.cancelHint == "Escape cancels",
                     "the English captions are the documented ones")
        suite.expect(LocalizationTests.fields(TalkifyIslandStrings.text(.enUS)) == LocalizationTests.fields(english),
                     "asking for English answers the fallback constant")
        suite.expect(LocalizationTests.fields(TalkifyPermissionStrings.text(.enUS))
                         == LocalizationTests.fields(TalkifyPermissionStrings.enUS),
                     "the permission dialogs answer their own fallback for English")
    }

    // MARK: - The shaping caption

    private static func shapingNamesThePrompt(_ suite: TestSuite) {
        let english = TalkifyIslandStrings.enUS
        let prompt = "Clinical notes"
        suite.expect(english.shapingWith(prompt) == "Shaping with Clinical notes",
                     "the English caption names the prompt, got \(english.shapingWith(prompt))")
        suite.expect(english.shaping.components(separatedBy: "%@").count == 2,
                     "the English caption carries exactly one prompt slot")

        for language in AppLanguage.allCases {
            let shaping = TalkifyIslandStrings.text(language).shaping
            let shaped = TalkifyIslandStrings.text(language).shapingWith(prompt)
            suite.expect(shaping.components(separatedBy: "%@").count == 2,
                         "exactly one prompt slot in \(language.rawValue): \(shaping)")
            suite.expect(!shaped.isEmpty && shaped.contains(prompt),
                         "the caption names the prompt in \(language.rawValue), got \(shaped)")
            suite.expect(!shaped.contains("%@"),
                         "no prompt slot is left unfilled in \(language.rawValue): \(shaped)")
            suite.expect(shaped != shaping,
                         "the caption changes when the prompt is named in \(language.rawValue)")
            suite.expect(shaped == shaping.replacingOccurrences(of: "%@", with: prompt),
                         "the substitution is the slot, in place, in \(language.rawValue)")
        }

        // A prompt with nothing in it must not leave a caption with a slot in
        // it, and a prompt whose name carries a percent sequence is inserted as
        // text: the caption is never run as a format string.
        for language in AppLanguage.allCases {
            let text = TalkifyIslandStrings.text(language)
            suite.expect(!text.shapingWith("").contains("%@"),
                         "an unnamed prompt leaves no slot in \(language.rawValue)")
            let percentPrompt = "Shaping 40% faster"
            suite.expect(text.shapingWith(percentPrompt).contains(percentPrompt),
                         "a percent in a prompt name is text, not a format, in \(language.rawValue)")
        }
    }

    // MARK: - The captions a session shows in sequence

    private static func sessionCaptionsAreTranslated(_ suite: TestSuite) {
        let english = TalkifyIslandStrings.enUS
        for language in AppLanguage.allCases where language != .enUS {
            let text = TalkifyIslandStrings.text(language)
            suite.expect(!text.listening.isEmpty && !text.finalizing.isEmpty,
                         "the listening and finalizing captions are both present in \(language.rawValue)")
            suite.expect(text.listening != english.listening,
                         "the listening caption is translated in \(language.rawValue), not the English fallback")
            suite.expect(text.finalizing != english.finalizing,
                         "the finalizing caption is translated in \(language.rawValue), not the English fallback")
            suite.expect(text.latched != text.listening && text.latched.contains(text.listening.prefix(4)),
                         "the latched caption says it is latched, over the listening words, in \(language.rawValue)")
            suite.expect(text.listening != text.finalizing,
                         "the two states a session shows in sequence read apart in \(language.rawValue)")
            suite.expect(text.pageName != english.pageName && !text.pageName.isEmpty,
                         "the island's page label is translated in \(language.rawValue)")
            suite.expect(!text.cancelHint.isEmpty && text.cancelHint != english.cancelHint,
                         "the cancel hint is translated in \(language.rawValue)")
            suite.expect(text.deadMicrophone != english.deadMicrophone,
                         "the silent-microphone caption is translated in \(language.rawValue)")
        }
        // The two Chinese variants and the two Cyrillic variants share their
        // words between themselves: sharing is translation, not a fallthrough to
        // English, which is what the checks above prove.
        suite.expect(TalkifyIslandStrings.text(.zhTW).finalizing == TalkifyIslandStrings.text(.zhHK).finalizing,
                     "the two Traditional Chinese captions agree on the finalizing words")
        suite.expect(TalkifyIslandStrings.text(.ru).listening != TalkifyIslandStrings.text(.uk).listening,
                     "Russian and Ukrainian answer their own words for the same state")
    }

    // MARK: - The app names itself

    /// The captions are ported, and a ported string keeps the name of the app
    /// that wrote it. The dialogs the user reads name the app they opened, and
    /// this fork's install is Sadoyo's.
    private static func theAppNamesItself(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            let island = LocalizationTests.fields(TalkifyIslandStrings.text(language))
            let permissions = LocalizationTests.fields(TalkifyPermissionStrings.text(language))
            for (name, fields) in [("island", island), ("permissions", permissions)] {
                for (field, value) in fields {
                    suite.expect(!value.contains("Talkify") && !value.contains("talkify"),
                                 "the \(name).\(field) caption in \(language.rawValue) names no foreign app")
                    suite.expect(!value.contains("Vorssaint"),
                                 "the \(name).\(field) caption in \(language.rawValue) names no neighbour app")
                }
            }
            // The two dialogs that talk about granting Accessibility and
            // relaunching name this app, in the language, in their own words.
            let body = LocalizationTests.fields(TalkifyPermissionStrings.text(language))
            suite.expect((body["accessibilityBody"] ?? "").contains("Sadoy"),
                         "the Accessibility dialog names Sadoyo in \(language.rawValue)")
            suite.expect((body["relaunchBody"] ?? "").contains("Sadoy"),
                         "the relaunch dialog names Sadoyo in \(language.rawValue)")
        }
    }

    // MARK: - The app's own localization contract

    private static func strictLocalizationPattern(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            LocalizationTests.check(TalkifyIslandStrings.text(language), against: TalkifyIslandStrings.enUS,
                                    name: "talkify-island/\(language.rawValue)", suite: suite)
            LocalizationTests.check(TalkifyPermissionStrings.text(language), against: TalkifyPermissionStrings.enUS,
                                    name: "talkify-permissions/\(language.rawValue)", suite: suite)
            LocalizationTests.check(TalkifySettingsStrings.text(language), against: TalkifySettingsStrings.enUS,
                                    name: "talkify-settings/\(language.rawValue)", suite: suite)
        }
        // The shaping caption's slot is the whole caption's point: the app's
        // contract compares argument identities, so a translation that dropped
        // the `@` conversion, added a second argument, or reordered it fails.
        for language in AppLanguage.allCases {
            let shaping = TalkifyIslandStrings.text(language).shaping
            let parsed = TestFormat.parse(shaping)
            suite.expect(parsed?.arguments == [1: "@"],
                         "the shaping caption keeps one %@ argument in \(language.rawValue), got \(shaping)")
        }
    }
}
