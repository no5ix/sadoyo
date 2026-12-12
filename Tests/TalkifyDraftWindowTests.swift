// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// The live draft's visible suffix: what the island paints while a session is
/// speaking.
///
/// The window is display-only — insertion still uses the whole transcript — so
/// the rules that matter are the ones the island draws with: the newest words
/// are always the ones on screen, the window's own `committed`/`volatile` pair
/// reproduces the visible string exactly (the two halves are painted
/// identically, and the view recomposes them), a word keeps its identity across
/// evictions so only the words that arrived or left animate, and a volatile
/// rewrite inside the current word is not an arrival.
///
/// A regression that windowed by characters, reset the ids on every rewrite, or
/// recomposed the string from the window instead of the tail would show here.
/// The measured line geometry is covered too, since it is pure; what is not
/// testable from the image is the type size SwiftUI draws at, the animation, and
/// the shader-fed swallow — those need the built app on a display.
@available(macOS 26.0, *)
private func draft(_ committed: String, _ volatile: String,
                   limit: Int = TalkifyHUDRecentDraftWindow.wordLimit) -> TalkifyHUDRecentDraftWindow {
    TalkifyHUDRecentDraftWindow(committed: committed, volatile: volatile, limit: limit)
}

enum TalkifyDraftWindowTests {
    private static let words = [
        "the", "quick", "brown", "fox", "jumps", "over", "the", "lazy",
        "dog", "and", "keeps", "running",
    ]

    static func run(_ suite: TestSuite) {
        if #available(macOS 26.0, *) {
            displayString(suite)
            tailWindowing(suite)
            emptyAndWhitespace(suite)
            identityAcrossRewrites(suite)
            advances(suite)
            linePlacement(suite)
        } else {
            suite.expect(true,
                         "the draft window is macOS 26 only: this machine is older, so its rules were not exercised")
        }
    }

    // MARK: - The string the island paints

    @available(macOS 26.0, *)
    private static func displayString(_ suite: TestSuite) {
        suite.expect(TalkifyHUDRecentDraftWindow.wordLimit == 8,
                     "the glance shows eight words, got \(TalkifyHUDRecentDraftWindow.wordLimit)")

        let plain = draft("The quick brown ", "fox jumps")
        suite.expect(plain.displayString == "The quick brown fox jumps",
                     "the display string is committed and volatile together, got \(plain.displayString)")

        let committedOnly = draft("Nothing volatile here", "")
        suite.expect(committedOnly.displayString == "Nothing volatile here" && committedOnly.volatile.isEmpty,
                     "a committed-only draft paints as it is")

        let volatileOnly = draft("", "just forming")
        suite.expect(volatileOnly.displayString == "just forming" && volatileOnly.committed.isEmpty,
                     "an empty committed half leaves the volatile words alone")

        // The window's halves recompose the visible string, and the visible
        // slices tile it, for every shape of draft: the view paints the two
        // halves the same and mounts one ForEach over the slices.
        let fixtures: [(String, String)] = [
            ("", ""), ("", "one two three"), ("one two ", "three four"),
            ("one two three four five six seven eight nine ten ", "eleven twelve"),
            ("one ", "two"), ("a b c d e f g h i j", " k"),
            ("   ", ""), ("the quick brown fox jumps over the lazy dog and keeps running", ""),
        ]
        for (committed, volatile) in fixtures {
            let window = draft(committed, volatile)
            suite.expect(window.committed + window.volatile == window.displayString,
                         "the window's halves recompose its string: \(committed)|\(volatile)")
            suite.expect(window.visibleTokens.map(\.text).joined() == window.displayString,
                         "the visible slices tile the string with no gap: \(committed)|\(volatile)")
            suite.expect(window.visibleTokens.allSatisfy { !$0.text.isEmpty },
                         "no visible slice is empty: \(committed)|\(volatile)")
            suite.expect(Set(window.visibleTokens.map(\.id)).count == window.visibleTokens.count,
                         "no two visible slices share an id: \(committed)|\(volatile)")
        }
    }

    // MARK: - Tail windowing

    @available(macOS 26.0, *)
    private static func tailWindowing(_ suite: TestSuite) {
        let joined = words.joined(separator: " ")
        let tail = words.suffix(8).joined(separator: " ")
        // A twelve-word draft, all of it committed: the window keeps the last
        // eight, in order, and says so in its own halves.
        let window = draft(joined, "")
        suite.expect(window.tokenCount == words.count,
                     "the token count is the whole draft, not the window, got \(window.tokenCount)")
        suite.expect(window.visibleTokens.count == TalkifyHUDRecentDraftWindow.wordLimit,
                     "the window shows exactly the limit of words, got \(window.visibleTokens.count)")
        suite.expect(window.tokenIDs == Array(4..<12),
                     "the visible ids are the last eight positions of the draft, got \(window.tokenIDs)")
        suite.expect(window.displayString == tail, "the visible string is the tail, got \(window.displayString)")
        suite.expect(window.committed == tail && window.volatile.isEmpty,
                     "the committed/volatile split of the window follows the draft's own: got |\(window.committed)|\(window.volatile)")
        // A committed half that is entirely behind the window is empty: the
        // whole visible suffix is volatile words.
        let evicted = draft("one two three ", "four five six seven eight nine ten eleven twelve")
        suite.expect(evicted.tokenCount == 12, "twelve words spoken, got \(evicted.tokenCount)")
        suite.expect(evicted.committed.isEmpty,
                     "a committed half the window left behind is empty, got |\(evicted.committed)|")
        suite.expect(evicted.volatile == evicted.displayString && evicted.displayString == "five six seven eight nine ten eleven twelve",
                     "the whole window is then volatile words, got \(evicted.displayString)")
        suite.expect(evicted.tokenIDs == Array(4..<12), "and its ids are the draft's last eight, got \(evicted.tokenIDs)")
        suite.expect(window.evictionOffset == joined.distance(from: joined.startIndex,
                                                              to: joined.range(of: "jumps")!.lowerBound),
                     "the eviction offset names where the visible suffix starts, got \(window.evictionOffset)")

        // Under the limit the whole draft shows and the halves are kept as
        // given: nothing is evicted, so nothing is invented.
        let head = "the quick brown "
        let live = draft(head, "fox jumps")
        suite.expect(live.tokenCount == 5, "five words spoken so far, got \(live.tokenCount)")
        suite.expect(live.displayString == head + "fox jumps",
                     "under the limit the whole draft shows, got \(live.displayString)")
        suite.expect(live.committed == head && live.volatile == "fox jumps",
                     "under the limit the halves are kept as given")
        suite.expect(live.evictionOffset == 0 && live.tokenIDs == Array(0..<5),
                     "an unevicted window starts at the draft's own start, got \(live.evictionOffset) \(live.tokenIDs)")

        // Past the limit, with the split inside the window: the committed words
        // that left are gone from it, and the visible string is what remains.
        let past = draft("one two three four five six seven eight nine ", "ten eleven")
        suite.expect(past.tokenCount == 11 && past.visibleTokens.count == 8,
                     "eleven tokens, eight shown: \(past.tokenCount)/\(past.visibleTokens.count)")
        suite.expect(past.displayString == "four five six seven eight nine ten eleven",
                     "the tail is what shows, got \(past.displayString)")
        suite.expect(past.committed == "four five six seven eight nine " && past.volatile == "ten eleven",
                     "the split survives the eviction: got|\(past.committed)|\(past.volatile)")

        // The limit is a parameter, not a constant baked into the maths: a fed
        // line keeps more words than the glance.
        let wide = draft(joined, "", limit: 24)
        suite.expect(wide.visibleTokens.count == words.count && wide.evictionOffset == 0,
                     "a wider limit shows the whole draft from its start")
        let tight = draft("one two three four ", "five", limit: 2)
        suite.expect(tight.tokenCount == 5, "the whole draft is still counted, got \(tight.tokenCount)")
        suite.expect(tight.displayString == "four five" && tight.committed == "four "
                         && tight.volatile == "five",
                     "a tighter limit keeps only the newest words, split where the draft was: got |\(tight.committed)|\(tight.volatile)")

        // Trailing whitespace rides with each slice, which is what lets a
        // surviving word stay in place instead of sliding.
        let slices = draft("", joined, limit: 3).visibleTokens
        suite.expect(slices.count == 3 && slices.dropLast().allSatisfy { $0.text.hasSuffix(" ") },
                     "every slice but the last carries its trailing space")
        suite.expect(slices.last?.text == "running",
                     "the newest word carries no trailing space, got \(slices.last?.text ?? "nil")")
    }

    // MARK: - Nothing to show

    @available(macOS 26.0, *)
    private static func emptyAndWhitespace(_ suite: TestSuite) {
        let empty = draft("", "")
        suite.expect(empty.displayString.isEmpty && empty.visibleTokens.isEmpty
                         && empty.tokenCount == 0 && empty.evictionOffset == 0,
                     "an empty draft has no words, no offset, and an empty string")

        let blank = draft("   ", "")
        suite.expect(blank.displayString == "   " && blank.tokenCount == 0
                         && blank.visibleTokens.count == 1 && blank.visibleTokens.first?.id == 0,
                     "whitespace with no word token is shown as one slice, so the band is not blanked out")

        let spaces = draft("", " ")
        suite.expect(spaces.displayString == " " && spaces.tokenIDs == [0],
                     "a single space keeps one token slot at id 0")

        // An empty committed half stays empty: it is not invented out of the
        // volatile words.
        let noCommitted = draft("", "alpha beta")
        suite.expect(noCommitted.committed.isEmpty && noCommitted.volatile == "alpha beta",
                     "an empty committed half stays empty")
        suite.expect(noCommitted.advances(from: empty), "words arriving is an advance")
        suite.expect(!empty.advances(from: noCommitted), "the draft going empty is not an advance")
    }

    // MARK: - Word identity across rewrites

    @available(macOS 26.0, *)
    private static func identityAcrossRewrites(_ suite: TestSuite) {
        let committed = words.prefix(11).joined(separator: " ") + " "
        let first = draft(committed, words[11])
        let grew = draft(committed + words[11] + " ", "ahead")
        suite.expect(first.tokenIDs == Array(4..<12), "the first window's ids, got \(first.tokenIDs)")
        suite.expect(grew.tokenIDs == Array(5..<13), "the grown window's ids, got \(grew.tokenIDs)")
        // A word that stays on screen keeps the id it had, because ids are
        // positions in the whole draft: this is what keeps the line from
        // animating every word on every update.
        let shared = Set(first.tokenIDs).intersection(grew.tokenIDs)
        suite.expect(shared == Set(Array(5...11)), "seven words survive the eviction, got \(shared)")
        for id in shared {
            let before = first.visibleTokens.first { $0.id == id }?.text
            let after = grew.visibleTokens.first { $0.id == id }?.text
            suite.expect(before?.trimmingCharacters(in: .whitespaces) == after?.trimmingCharacters(in: .whitespaces),
                         "the word at id \(id) keeps its text: \(before ?? "nil") / \(after ?? "nil")")
        }
        // The interior slices are identical, trailing space included: a
        // surviving word is placed exactly as it was.
        for id in 5...10 {
            suite.expect(first.visibleTokens.first { $0.id == id }?.text
                             == grew.visibleTokens.first { $0.id == id }?.text,
                         "the slice at id \(id) is unchanged across the eviction")
        }
    }

    // MARK: - What counts as an arrival

    @available(macOS 26.0, *)
    private static func advances(_ suite: TestSuite) {
        let a = draft("one two three ", "four")
        suite.expect(!a.advances(from: a), "a window does not advance from itself")

        // A word arriving: the draft's count rises.
        let arrived = draft("one two three ", "four more")
        suite.expect(arrived.tokenCount == a.tokenCount + 1, "a new word raises the count")
        suite.expect(arrived.advances(from: a), "a word arriving advances the line")

        // A word moving from the volatile half into the committed one is not a
        // new word: the count is the draft's, and the draft did not grow.
        let settled = draft("one two three four ", "")
        suite.expect(settled.tokenCount == a.tokenCount, "the same four words, now committed")
        suite.expect(!settled.advances(from: a),
                     "a word being committed is not an arrival, so it does not animate")

        // A volatile rewrite inside the current word: same count, same offset.
        let forming = draft("one two three ", "wor")
        let corrected = draft("one two three ", "word")
        suite.expect(forming.tokenCount == corrected.tokenCount
                         && forming.evictionOffset == corrected.evictionOffset,
                     "the correction stays inside the current token")
        suite.expect(!corrected.advances(from: forming),
                     "a rewrite inside a word is not an arrival")

        // A backward correction that shortens the volatile half is not an
        // arrival either: it must snap, not linger behind a fade.
        let longer = draft("one two three ", "word longer")
        suite.expect(!forming.advances(from: longer), "shortening the volatile half is not an arrival")

        // An eviction with the same word count: the offset moving is enough.
        // Two drafts of the same eleven words, measured in characters, so the
        // window starts further into one of them.
        let narrow = draft("a bb ccc dddd eeeee ffffff ggggggg hhhhhhhh ", "i j k")
        let broad = draft("aaaa bbbb cccc dddd eeee ffff gggg hhhh ", "i j k")
        suite.expect(narrow.tokenCount == broad.tokenCount, "both drafts hold eleven words")
        suite.expect(narrow.visibleTokens.count == broad.visibleTokens.count, "both show the same eight")
        suite.expect(broad.evictionOffset > narrow.evictionOffset,
                     "the same window starts further into the longer words, got \(broad.evictionOffset)/\(narrow.evictionOffset)")
        suite.expect(broad.advances(from: narrow), "an eviction advances the line")
        suite.expect(!narrow.advances(from: broad), "a window moving back does not advance")

        // Empty to empty is not an arrival.
        suite.expect(!draft("", "").advances(from: draft("", "")),
                     "an empty line does not advance from an empty line")
    }

    // MARK: - The measured line

    @available(macOS 26.0, *)
    private static func linePlacement(_ suite: TestSuite) {
        typealias Line = TalkifyHUDRecentDraftLine
        let bounds = CGRect(x: 0, y: 0, width: 200, height: 40)

        // A line that fits is centered; one that does not keeps its newest
        // words at the trailing edge and lets the oldest overflow the leading
        // edge, because independent per-word ellipses shatter an eight-word
        // glance into fragments.
        suite.expectClose(Double(Line.originX(contentWidth: 100, in: bounds)), 50,
                          "a line that fits is centered")
        suite.expectClose(Double(Line.originX(contentWidth: 300, in: bounds)), -100,
                          "a line wider than its room keeps the newest words at the trailing edge")
        suite.expectClose(Double(Line.originX(contentWidth: 100, in: bounds, anchorsTrailing: true)), 100,
                          "a fed line holds its trailing edge even when it fits, so it never re-centers")
        suite.expectClose(Double(Line.originX(contentWidth: 100, in: .zero)), -50,
                          "a room with no width centers on its own midpoint")
        let offset = CGRect(x: 500, y: 100, width: 200, height: 40)
        suite.expectClose(Double(Line.originX(contentWidth: 100, in: offset)), Double(offset.midX) - 50,
                          "centering is measured in the bounds the line is given, not the display")
        suite.expectClose(Double(Line.originX(contentWidth: 0, in: bounds)), 100,
                          "an empty line sits at the trailing edge of its room")

        // Swallowing: nothing before the mouth, all of it at the feed point,
        // clamped outside both.
        suite.expectClose(Line.swallowProgress(wordLeadingX: 40, mouth: 8, feedX: -40), 0,
                          "a word right of the mouth is untouched")
        suite.expectClose(Line.swallowProgress(wordLeadingX: 8, mouth: 8, feedX: -40), 0,
                          "a word at the mouth has only just begun")
        suite.expectClose(Line.swallowProgress(wordLeadingX: -16, mouth: 8, feedX: -40), 0.5,
                          "half way to the feed point is half swallowed")
        suite.expectClose(Line.swallowProgress(wordLeadingX: -40, mouth: 8, feedX: -40), 1,
                          "a word at the feed point is fully swallowed")
        suite.expectClose(Line.swallowProgress(wordLeadingX: -100, mouth: 8, feedX: -40), 1,
                          "a word past the feed point stays fully swallowed")
        suite.expectClose(Line.swallowProgress(wordLeadingX: 60, mouth: 8, feedX: -40), 0,
                          "a word well right of the mouth stays whole and never goes negative")
        suite.expectClose(Line.swallowProgress(wordLeadingX: -16, mouth: 8, feedX: 40), 0,
                          "a mouth behind the feed point swallows nothing")

        // How many tokens have reached the mouth on a trailing-anchored line.
        suite.expect(Line.reachedCount(tokenWidths: [], room: 100, mouth: 40) == 0,
                     "an empty line reaches nothing")
        suite.expect(Line.reachedCount(tokenWidths: [10, 10, 10], room: 100, mouth: 40) == 0,
                     "a line entirely right of the mouth has reached nothing")
        suite.expect(Line.reachedCount(tokenWidths: [10, 10, 10], room: 55, mouth: 40) == 2,
                     "the two leading tokens of that line have reached the mouth")
        suite.expect(Line.reachedCount(tokenWidths: [10, 10, 10], room: 45, mouth: 40) == 3,
                     "a line fed to the mouth has every token reach it")
        suite.expect(Line.reachedCount(tokenWidths: [10, 10, 10], room: 30, mouth: 40) == 3,
                     "a line already past the mouth counts every token once, not forever")
        suite.expect(Line.reachedCount(tokenWidths: [100], room: 55, mouth: 40) == 1,
                     "one token crossing the mouth counts once")
    }
}
