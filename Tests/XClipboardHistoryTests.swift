// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// The rules behind X Clipboard History: the image-payload guard, the duplicate
/// rule, the retention sweep, the search, the ordering, the day scopes, and the
/// selection and paste-order rules. Each is a decision a user feels as a missing
/// item, a duplicate, a swept pin, or a paste in the wrong order.
enum XClipboardHistoryTests {
    static func run(_ suite: TestSuite) {
        testImagePayloadGuard(suite)
        testImageSizeGuard(suite)
        testDuplicateRule(suite)
        testRetention(suite)
        testSearch(suite)
        testOrdering(suite)
        testDayScopes(suite)
        testSelectionAndPasteOrder(suite)
        testEntryPresentation(suite)
    }

    // MARK: - Helpers

    private static func entry(kind: XClipboardHistorySupport.Entry.Kind = .text,
                              text: String? = nil,
                              copiedAt: Date = Date(),
                              pinned: Bool = false,
                              top: Bool = false,
                              topMarkedAt: Double? = nil,
                              id: UUID = UUID()) -> XClipboardHistorySupport.Entry {
        XClipboardHistorySupport.Entry(id: id, kind: kind, text: text,
                                       imageFileName: kind == .image ? "img.png" : nil,
                                       copiedAt: copiedAt, isPinned: pinned,
                                       isTop: top, topMarkedAt: topMarkedAt)
    }

    // MARK: - The image payload guard

    private static func testImagePayloadGuard(_ suite: TestSuite) {
        // The spoon recognised a base64 image slipped into a text flavor by its
        // prefix, and dropped it rather than recording it as typed text.
        suite.expect(XClipboardHistorySupport.looksLikeImagePayload("iVBORw0KGgoAAAANSUhEg"),
                     "a base64 PNG prefix is an image payload")
        suite.expect(XClipboardHistorySupport.looksLikeImagePayload("/9j/4AAQSkZJRgABAQ"),
                     "a base64 JPEG prefix is an image payload")
        suite.expect(XClipboardHistorySupport.looksLikeImagePayload("R0lGODlhAQABAIAA"),
                     "a base64 GIF prefix is an image payload")
        suite.expect(XClipboardHistorySupport.looksLikeImagePayload("data:image/png;base64,iVBORw0KGgo="),
                     "an image data URL is an image payload")
        suite.expect(XClipboardHistorySupport.looksLikeImagePayload("  data:image/jpeg;base64,/9j/  "),
                     "surrounding whitespace does not hide a data URL")
        // Ordinary text is never an image payload.
        suite.expect(!XClipboardHistorySupport.looksLikeImagePayload("Hello, world"),
                     "ordinary text is not an image payload")
        suite.expect(!XClipboardHistorySupport.looksLikeImagePayload("text mentioning iVBORw0KGgo later"),
                     "a prefix that appears mid-text, not at the start, is ordinary text")
        suite.expect(!XClipboardHistorySupport.looksLikeImagePayload(""),
                     "empty text is not an image payload")
    }

    // MARK: - The image size guard

    private static func testImageSizeGuard(_ suite: TestSuite) {
        suite.expect(XClipboardHistorySupport.isAcceptableImageSize(width: 1920, height: 1080),
                     "an ordinary screenshot is acceptable")
        suite.expect(XClipboardHistorySupport.isAcceptableImageSize(width: 32768, height: 32768),
                     "the bound itself is acceptable")
        suite.expect(!XClipboardHistorySupport.isAcceptableImageSize(width: 32769, height: 100),
                     "one pixel past the bound is refused")
        suite.expect(!XClipboardHistorySupport.isAcceptableImageSize(width: 0, height: 100),
                     "a zero width is refused")
        suite.expect(!XClipboardHistorySupport.isAcceptableImageSize(width: -5, height: 100),
                     "a negative dimension is refused")
    }

    // MARK: - The duplicate rule

    private static func testDuplicateRule(_ suite: TestSuite) {
        let newest = entry(text: "interesting")
        suite.expect(XClipboardHistorySupport.isDuplicate(of: "interesting", newest: newest),
                     "a copy repeating the newest text is a duplicate")
        suite.expect(!XClipboardHistorySupport.isDuplicate(of: "different", newest: newest),
                     "a new copy is not a duplicate")
        // The spoon only compared against the newest text entry; re-copying an
        // older item still appended, so only an exact repeat of the newest is
        // skipped.
        let imageNewest = entry(kind: .image)
        suite.expect(!XClipboardHistorySupport.isDuplicate(of: "interesting", newest: imageNewest),
                     "an image newest entry is never a text duplicate")
        suite.expect(!XClipboardHistorySupport.isDuplicate(of: "interesting", newest: nil),
                     "an empty history has no duplicate")
    }

    // MARK: - Retention

    private static func testRetention(_ suite: TestSuite) {
        suite.expect(XClipboardHistorySupport.retentionDays == 7, "the spoon kept seven days")
        let calendar = Calendar(identifier: .gregorian)
        var components = DateComponents()
        components.year = 2026; components.month = 6; components.day = 15; components.hour = 12
        let today = calendar.date(from: components)!
        let cutoff = XClipboardHistorySupport.retentionCutoff(today: today, calendar: calendar)
        // Today at noon minus seven days.
        var cutoffComponents = DateComponents()
        cutoffComponents.year = 2026; cutoffComponents.month = 6; cutoffComponents.day = 8; cutoffComponents.hour = 12
        suite.expect(cutoff == calendar.date(from: cutoffComponents),
                     "the cutoff is seven days back from today at noon")

        let eightDaysAgo = calendar.date(from: DateComponents(year: 2026, month: 6, day: 7, hour: 12))!
        let threeDaysAgo = calendar.date(from: DateComponents(year: 2026, month: 6, day: 12, hour: 12))!
        suite.expect(XClipboardHistorySupport.isExpired(entry(copiedAt: eightDaysAgo), cutoff: cutoff),
                     "an unpinned entry older than the cutoff is swept")
        suite.expect(!XClipboardHistorySupport.isExpired(entry(copiedAt: threeDaysAgo), cutoff: cutoff),
                     "a recent entry is kept")
        // A pin survives the sweep, exactly as the spoon's pin store sat outside
        // the daily directories.
        suite.expect(!XClipboardHistorySupport.isExpired(entry(copiedAt: eightDaysAgo, pinned: true), cutoff: cutoff),
                     "a pinned entry is never swept")
    }

    // MARK: - Search

    private static func testSearch(_ suite: TestSuite) {
        let textEntry = entry(text: "The quick brown fox")
        let imageEntry = entry(kind: .image)
        let copied = Date(timeIntervalSince1970: 1_700_000_000)
        let stamp = "2023-11-14 22:13:20"

        suite.expect(XClipboardHistorySupport.matches(textEntry, query: "", timestampString: stamp),
                     "an empty query matches everything")
        suite.expect(XClipboardHistorySupport.matches(textEntry, query: "QUICK", timestampString: stamp),
                     "search is case-insensitive")
        suite.expect(XClipboardHistorySupport.matches(textEntry, query: "brown fox", timestampString: stamp),
                     "a substring of the text matches")
        suite.expect(!XClipboardHistorySupport.matches(textEntry, query: "cat", timestampString: stamp),
                     "text that is not present does not match")
        // Images are searched by their placeholder plus the timestamp, as the
        // spoon searched them.
        suite.expect(XClipboardHistorySupport.matches(imageEntry, query: "image", timestampString: stamp),
                     "an image matches its placeholder")
        suite.expect(XClipboardHistorySupport.matches(imageEntry, query: "2023-11-14", timestampString: stamp),
                     "an image matches its timestamp")
        suite.expect(!XClipboardHistorySupport.matches(imageEntry, query: "fox", timestampString: stamp),
                     "an image does not match unrelated text")
    }

    // MARK: - Ordering

    private static func testOrdering(_ suite: TestSuite) {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let old = entry(text: "old", copiedAt: base)
        let newer = entry(text: "newer", copiedAt: base.addingTimeInterval(3600))
        let topOld = entry(text: "top-old", copiedAt: base, top: true, topMarkedAt: 100)
        let topNew = entry(text: "top-new", copiedAt: base, top: true, topMarkedAt: 200)

        let sorted = XClipboardHistorySupport.sorted([old, topNew, newer, topOld])
        // Promoted entries lead; among them the most recently promoted first.
        suite.expect(sorted.first?.id == topNew.id, "the most recently promoted leads")
        suite.expect(sorted[1].id == topOld.id, "then the earlier promotion")
        // The rest follow newest-first.
        suite.expect(sorted[2].id == newer.id, "then the newest unpromoted")
        suite.expect(sorted[3].id == old.id, "then the oldest")

        // Without promotions, plain newest-first.
        let plain = XClipboardHistorySupport.sorted([old, newer])
        suite.expect(plain.first?.id == newer.id, "unpromoted entries sort newest-first")
    }

    // MARK: - Day scopes

    private static func testDayScopes(_ suite: TestSuite) {
        let calendar = Calendar(identifier: .gregorian)
        var components = DateComponents()
        components.year = 2026; components.month = 6; components.day = 15; components.hour = 12
        let today = calendar.date(from: components)!
        let keys = XClipboardHistorySupport.recentDayKeys(today: today, calendar: calendar)
        suite.expect(keys.count == 7, "the chips cover today and the six days before")
        suite.expect(keys.first == "2026-06-15", "today leads")
        suite.expect(keys.last == "2026-06-09", "six days back trails")
        suite.expect(keys == keys.sorted(by: >), "the days run newest-first")

        let onToday = entry(copiedAt: today)
        suite.expect(XClipboardHistorySupport.isOnDay(onToday, dayKey: "2026-06-15", calendar: calendar),
                     "an entry is on its own day")
        suite.expect(!XClipboardHistorySupport.isOnDay(onToday, dayKey: "2026-06-14", calendar: calendar),
                     "an entry is not on another day")
    }

    // MARK: - Selection and paste order

    private static func testSelectionAndPasteOrder(_ suite: TestSuite) {
        suite.expect(XClipboardHistorySupport.selectionLimit == 99, "the spoon capped selection at 99")
        suite.expect(XClipboardHistorySupport.canAddToSelection(currentCount: 98),
                     "one below the cap may still be added")
        suite.expect(!XClipboardHistorySupport.canAddToSelection(currentCount: 99),
                     "at the cap nothing more may be added")

        let a = entry(text: "a"); let b = entry(text: "b"); let c = entry(text: "c")
        let all = [a, b, c]
        suite.expect(XClipboardHistorySupport.pasteOrder(all, bySelectionOrder: []) == all,
                     "no order means the list order")
        let byPick = XClipboardHistorySupport.pasteOrder(all, bySelectionOrder: [c.id, a.id, b.id])
        suite.expect(byPick.map { $0.id } == [c.id, a.id, b.id],
                     "a pick order pastes in the order the user picked")
        // An order naming an id that is not in the list is skipped, not crashed on.
        let partial = XClipboardHistorySupport.pasteOrder(all, bySelectionOrder: [UUID(), b.id])
        suite.expect(partial.map { $0.id } == [b.id], "an unknown id in the order is skipped")
    }

    // MARK: - Entry presentation

    private static func testEntryPresentation(_ suite: TestSuite) {
        let short = entry(text: String(repeating: "a", count: 100))
        suite.expect(short.previewText.count == 100, "short text is shown in full")
        let long = entry(text: String(repeating: "b", count: 500))
        suite.expect(long.previewText.count == XClipboardHistorySupport.textPreviewMaxChars,
                     "long text is trimmed to the preview length")
        let image = entry(kind: .image)
        suite.expect(image.previewText.isEmpty, "an image card has no text preview")
        suite.expect(image.searchableText == "[image]", "an image is searched by its placeholder")
        suite.expect(short.searchableText == short.text, "a text entry is searched by its text")
        suite.expect(XClipboardHistorySupport.textPreviewMaxChars == 350, "the spoon previewed 350 characters")
    }
}
