// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// The live draft has to fill the island, not Talkify's fixed surface: the row
/// keeps Talkify's eight words when no width is known and grows with the width
/// the HUD reports, in both the transcript and the translation rows.
enum TalkifyLiveDraftWidthTests {
    private static let font = NSFont.systemFont(ofSize: 24, weight: .medium)
    private static let sentence =
        "the quick brown fox jumps over the lazy dog while the island keeps widening further and further"
    private static let translation =
        "条短信 甚至HUD也是两倍 当实时翻译打开的时候 每一行都要跟着岛一起变宽"

    static func run(_ suite: TestSuite) {
        testDoublesTheWordsWithTheRowWidth(suite)
        testUnknownWidthKeepsTheFixedWindow(suite)
        testAlwaysKeepsTheNewestWord(suite)
        testEmptyDraftDrawsNothing(suite)
        testTranslationTextFollowsTheSameBudget(suite)
        testWidestRowIsCapped(suite)
        testWindowDropsTheOldestWordsAtTheBudget(suite)
        testWindowKeepsTalkifyWindowWhenWidthIsUnknown(suite)
        testScaleShrinksTheBudgetForAWidth(suite)
    }

    private static func testDoublesTheWordsWithTheRowWidth(_ suite: TestSuite) {
        let narrow = TalkifyLiveDraftFitting.tokenLimit(committed: sentence, volatile: "",
                                                        font: font, availableWidth: 320)
        let wide = TalkifyLiveDraftFitting.tokenLimit(committed: sentence, volatile: "",
                                                      font: font, availableWidth: 640)
        suite.expect(narrow > 1, "a narrow row shows more than the newest word")
        suite.expect(wide > narrow, "a wider row draws more of the draft (\(narrow) -> \(wide))")
        suite.expect(wide >= narrow * 3 / 2, "double width draws about double the words (\(narrow) -> \(wide))")
    }

    private static func testUnknownWidthKeepsTheFixedWindow(_ suite: TestSuite) {
        let limit = TalkifyLiveDraftFitting.tokenLimit(committed: sentence, volatile: "",
                                                       font: font, availableWidth: 0)
        suite.expect(limit == TalkifyLiveDraftFitting.defaultTokenLimit,
                     "no reported width keeps Talkify's eight words, got \(limit)")
    }

    private static func testAlwaysKeepsTheNewestWord(_ suite: TestSuite) {
        let limit = TalkifyLiveDraftFitting.tokenLimit(committed: sentence, volatile: "",
                                                       font: font, availableWidth: 1)
        suite.expect(limit == 1, "a row narrower than one word keeps the newest word")
    }

    private static func testEmptyDraftDrawsNothing(_ suite: TestSuite) {
        let limit = TalkifyLiveDraftFitting.tokenLimit(committed: "", volatile: "",
                                                       font: font, availableWidth: 600)
        suite.expect(limit == 0, "an empty draft has no words")
        let window = TalkifyRecentDraftWindow(committed: "", volatile: "", maxTokens: 12)
        suite.expect(window.visibleTokens.isEmpty, "an empty draft renders no tokens")
        suite.expect(window.tokenCount == 0, "an empty draft counts no tokens")
    }

    private static func testTranslationTextFollowsTheSameBudget(_ suite: TestSuite) {
        let narrow = TalkifyLiveDraftFitting.tokenLimit(committed: translation, volatile: "",
                                                        font: font, availableWidth: 300)
        let wide = TalkifyLiveDraftFitting.tokenLimit(committed: translation, volatile: "",
                                                      font: font, availableWidth: 900)
        suite.expect(wide > narrow, "the translation row widens with the HUD (\(narrow) -> \(wide))")
    }

    private static func testWidestRowIsCapped(_ suite: TestSuite) {
        let long = Array(repeating: "word", count: 400).joined(separator: " ")
        let limit = TalkifyLiveDraftFitting.tokenLimit(committed: long, volatile: "",
                                                       font: font, availableWidth: 100_000)
        suite.expect(limit == TalkifyLiveDraftFitting.maximumTokenLimit,
                     "an extreme width stops at the ceiling, got \(limit)")
    }

    private static func testWindowDropsTheOldestWordsAtTheBudget(_ suite: TestSuite) {
        let words = TalkifyLiveDraftFitting.tokens(committed: sentence, volatile: "")
        let window = TalkifyRecentDraftWindow(committed: sentence, volatile: "", maxTokens: 4)
        suite.expect(window.tokenCount == words.count, "the window still counts every word")
        suite.expect(window.visibleTokens.count == 4, "the window shows the newest four words")
        suite.expect(window.visibleTokens.last?.text.trimmingCharacters(in: .whitespaces) == "further",
                     "the newest word stays visible")
        suite.expect(window.visibleTokens.map(\.id) == Array((words.count - 4)..<words.count),
                     "token identity keeps the absolute word index so words animate")
        suite.expect(window.evictionOffset > 0, "the evicted prefix is measured from the start")
        let joined = window.visibleTokens.map(\.text).joined()
        suite.expect(sentence.hasSuffix(joined), "the visible words are a suffix of the draft")
    }

    private static func testWindowKeepsTalkifyWindowWhenWidthIsUnknown(_ suite: TestSuite) {
        let window = TalkifyRecentDraftWindow(committed: sentence, volatile: "")
        suite.expect(window.visibleTokens.count == TalkifyLiveDraftFitting.defaultTokenLimit,
                     "the default window stays Talkify's eight words")
        let short = TalkifyRecentDraftWindow(committed: "one two three", volatile: "", maxTokens: 8)
        suite.expect(short.visibleTokens.count == 3, "a short draft shows all of its words")
    }

    private static func testScaleShrinksTheBudgetForAWidth(_ suite: TestSuite) {
        let small = TalkifyLiveDraftFitting.tokenLimit(committed: sentence, volatile: "",
                                                       font: .systemFont(ofSize: 24, weight: .medium),
                                                       availableWidth: 600)
        let large = TalkifyLiveDraftFitting.tokenLimit(committed: sentence, volatile: "",
                                                       font: .systemFont(ofSize: 48, weight: .medium),
                                                       availableWidth: 600)
        suite.expect(large < small, "the same width fits fewer words at double scale (\(small) -> \(large))")
    }
}
