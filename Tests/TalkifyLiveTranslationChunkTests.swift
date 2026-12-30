// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Verifies normalized translation input and exact source-cursor preservation.
enum TalkifyLiveTranslationChunkTests {
    static func run(_ suite: TestSuite) {
        testShortTailIsOneChunk(suite)
        testLongTailSplitsAtWordBoundaries(suite)
        testHugeWordBecomesItsOwnChunk(suite)
        testWhitespaceIsPreservedInSourceCoverage(suite)
        testWhitespaceOnlyTailAdvancesWithoutTranslation(suite)
        testEmptyTailIsNoWork(suite)
        testJoiningBuildsTheRow(suite)
        testJoinTrimsAndSkipsEmptySides(suite)
        testJoinSupportsLanguagesWithoutWordSpaces(suite)
        testCatchUpCoversTheWholeOriginalTailExactly(suite)
    }

    private static func testShortTailIsOneChunk(_ suite: TestSuite) {
        let piece = TalkifyLiveTranslationChunk.next(from: "hello there friend")
        suite.expect(piece.translationInput == "hello there friend", "short translation input")
        suite.expect(piece.consumedSource == "hello there friend", "short source is exact")
        suite.expect(piece.remainder.isEmpty, "short tail leaves nothing")
    }

    private static func testLongTailSplitsAtWordBoundaries(_ suite: TestSuite) {
        let tail = String(repeating: "word ", count: 80) + "last"
        let piece = TalkifyLiveTranslationChunk.next(from: tail)
        suite.expect(!piece.translationInput.isEmpty, "long tail yields a chunk")
        suite.expect(piece.translationInput.count <= 200, "chunk honors the limit")
        suite.expect(piece.consumedSource + piece.remainder == tail, "split preserves exact source")
        suite.expect(piece.remainder.hasSuffix("last"), "remainder keeps newest word")
    }

    private static func testHugeWordBecomesItsOwnChunk(_ suite: TestSuite) {
        let huge = String(repeating: "x", count: TalkifyLiveTranslationChunk.maxCharacters + 50)
        let piece = TalkifyLiveTranslationChunk.next(from: huge + " tail")
        suite.expect(piece.translationInput == huge, "oversized word stays intact")
        suite.expect(piece.consumedSource == huge, "oversized source coverage is exact")
        suite.expect(piece.remainder == " tail", "following whitespace and words wait")
    }

    private static func testWhitespaceIsPreservedInSourceCoverage(_ suite: TestSuite) {
        let source = "  hello  there,\n\tfriend   "
        let piece = TalkifyLiveTranslationChunk.next(from: source, limit: 13)
        suite.expect(piece.translationInput == "hello there,", "translation input is normalized")
        suite.expect(piece.consumedSource + piece.remainder == source, "source split is lossless")
        suite.expect(piece.consumedSource.hasPrefix("  "), "leading whitespace is covered")
        suite.expect(piece.remainder.hasPrefix("\n"), "boundary whitespace remains in remainder")

        var cursor = ""
        var remainder = source
        while !remainder.isEmpty {
            let next = TalkifyLiveTranslationChunk.next(from: remainder, limit: 10)
            suite.expect(!next.consumedSource.isEmpty, "each nonempty tail advances")
            cursor += next.consumedSource
            remainder = next.remainder
        }
        suite.expect(cursor == source, "all original characters are covered exactly once")
    }

    private static func testWhitespaceOnlyTailAdvancesWithoutTranslation(_ suite: TestSuite) {
        let source = "   \n  "
        let piece = TalkifyLiveTranslationChunk.next(from: source)
        suite.expect(piece.translationInput.isEmpty, "whitespace is not translated")
        suite.expect(piece.consumedSource == source, "whitespace-only source is consumed")
        suite.expect(piece.remainder.isEmpty, "whitespace-only tail terminates")
    }

    private static func testEmptyTailIsNoWork(_ suite: TestSuite) {
        let piece = TalkifyLiveTranslationChunk.next(from: "")
        suite.expect(piece.translationInput.isEmpty, "empty tail has no translation input")
        suite.expect(piece.consumedSource.isEmpty, "empty tail consumes nothing")
        suite.expect(piece.remainder.isEmpty, "empty tail has no remainder")
    }

    private static func testJoiningBuildsTheRow(_ suite: TestSuite) {
        var row = ""
        row = TalkifyLiveTranslationChunk.join(row, "你好")
        row = TalkifyLiveTranslationChunk.join(row, "世界")
        suite.expect(row == "你好 世界", "chunks join with one separator")
    }

    private static func testJoinTrimsAndSkipsEmptySides(_ suite: TestSuite) {
        suite.expect(TalkifyLiveTranslationChunk.join("  ", " 结果 ") == "结果", "empty head trims")
        suite.expect(TalkifyLiveTranslationChunk.join("结果", "   ") == "结果", "empty tail trims")
    }

    private static func testJoinSupportsLanguagesWithoutWordSpaces(_ suite: TestSuite) {
        suite.expect(
            TalkifyLiveTranslationChunk.join("你好", "世界", separator: "") == "你好世界",
            "CJK chunks join without artificial spaces"
        )
    }

    private static func testCatchUpCoversTheWholeOriginalTailExactly(_ suite: TestSuite) {
        let tail = String(repeating: "alpha  beta\n gamma\t", count: 30) + "omega  "
        var covered = ""
        var rest = tail
        var iterations = 0
        while !rest.isEmpty {
            let piece = TalkifyLiveTranslationChunk.next(from: rest, limit: 80)
            if piece.consumedSource.isEmpty { break }
            covered += piece.consumedSource
            rest = piece.remainder
            iterations += 1
            suite.expect(iterations <= 20, "catch-up terminates")
        }
        suite.expect(covered == tail, "all original characters remain in order")
        suite.expect(rest.isEmpty, "catch-up leaves no source behind")
    }
}
