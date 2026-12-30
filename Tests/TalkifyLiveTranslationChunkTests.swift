// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The live translated row is incremental: only the tail the row has not
/// covered goes to the translator, in word-bounded chunks, and the translated
/// chunks are joined. These are the split and the join; a long dictation must
/// never hand the translator the whole draft, and the tail words a chunk
/// leaves behind must survive the split exactly.
enum TalkifyLiveTranslationChunkTests {
    static func run(_ suite: TestSuite) {
        testShortTailIsOneChunk(suite)
        testLongTailSplitsAtWordBoundaries(suite)
        testHugeWordBecomesItsOwnChunk(suite)
        testLeadingWhitespaceIsDropped(suite)
        testEmptyTailIsNoWork(suite)
        testJoiningBuildsTheRow(suite)
        testJoinTrimsAndSkipsEmptySides(suite)
        testCatchUpCoversTheWholeTailInOrder(suite)
    }

    private static func testShortTailIsOneChunk(_ suite: TestSuite) {
        let (chunk, remainder) = TalkifyLiveTranslationChunk.next(from: "hello there friend")
        suite.expect(chunk == "hello there friend", "short tail: \(chunk)")
        suite.expect(remainder.isEmpty, "short tail leaves nothing: \(remainder)")
    }

    private static func testLongTailSplitsAtWordBoundaries(_ suite: TestSuite) {
        let tail = String(repeating: "word ", count: 80) + "last"
        let (chunk, remainder) = TalkifyLiveTranslationChunk.next(from: tail)
        suite.expect(!chunk.isEmpty, "long tail yields a chunk")
        suite.expect(chunk.count <= TalkifyLiveTranslationChunk.maxCharacters,
                     "chunk honors the limit: \(chunk.count)")
        suite.expect(chunk.split(separator: " ").allSatisfy { $0 == "word" } || chunk.hasSuffix("word"),
                     "chunk is whole words: \(chunk.suffix(12))")
        // The remainder keeps every word the chunk did not take, in order.
        suite.expect((chunk + " " + remainder).split(separator: " ").count == 81,
                     "split preserves every word")
        suite.expect(remainder.hasSuffix("last"), "remainder keeps the newest word")
    }

    private static func testHugeWordBecomesItsOwnChunk(_ suite: TestSuite) {
        let huge = String(repeating: "x", count: TalkifyLiveTranslationChunk.maxCharacters + 50)
        let (chunk, remainder) = TalkifyLiveTranslationChunk.next(from: huge + " tail")
        suite.expect(chunk == huge, "an oversized word is not cut mid-word: \(chunk.count)")
        suite.expect(remainder == "tail", "the following words wait: \(remainder)")
    }

    private static func testLeadingWhitespaceIsDropped(_ suite: TestSuite) {
        let (chunk, remainder) = TalkifyLiveTranslationChunk.next(from: "   hello   world  ")
        suite.expect(chunk.hasPrefix("hello"), "no leading space: \(chunk.prefix(8))")
        suite.expect(chunk.count <= 200 && chunk.contains("world"), "whitespace normalizes: \(chunk)")
        suite.expect(remainder.isEmpty, "the tail fits: \(remainder)")
    }

    private static func testEmptyTailIsNoWork(_ suite: TestSuite) {
        let (chunk, remainder) = TalkifyLiveTranslationChunk.next(from: "   \n  ")
        suite.expect(chunk.isEmpty, "blank tail yields no chunk")
        suite.expect(remainder.isEmpty, "blank tail yields no remainder")
    }

    private static func testJoiningBuildsTheRow(_ suite: TestSuite) {
        var row = ""
        row = TalkifyLiveTranslationChunk.join(row, "你好")
        row = TalkifyLiveTranslationChunk.join(row, "世界")
        suite.expect(row == "你好 世界", "chunks join with one space: \(row)")
    }

    private static func testJoinTrimsAndSkipsEmptySides(_ suite: TestSuite) {
        suite.expect(TalkifyLiveTranslationChunk.join("  ", " 结果 ") == "结果", "empty head trims")
        suite.expect(TalkifyLiveTranslationChunk.join("结果", "   ") == "结果", "empty tail trims")
    }

    private static func testCatchUpCoversTheWholeTailInOrder(_ suite: TestSuite) {
        // The run loop keeps taking chunks from the remainder; the whole tail
        // must be covered, in order, with no word skipped or repeated.
        let tail = String(repeating: "alpha beta gamma ", count: 30) + "omega"
        var covered = ""
        var rest = tail
        var iterations = 0
        while true {
            let (chunk, remainder) = TalkifyLiveTranslationChunk.next(from: rest)
            if chunk.isEmpty { break }
            covered = TalkifyLiveTranslationChunk.join(covered, chunk)
            rest = remainder
            iterations += 1
            suite.expect(iterations <= 10, "catch-up terminates: \(iterations)")
        }
        suite.expect(covered == tail.trimmingCharacters(in: .whitespaces),
                     "the whole tail is covered in order")
    }
}
