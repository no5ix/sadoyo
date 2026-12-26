// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// The rules the clipboard history panel's web document used to run in
/// JavaScript, now that the panel is native: the list and its filters, the
/// chips, the selection cap and the orders a batch pastes in, the manual
/// preview's cap, the Tab-and-arrow walk, and what the view model decides when
/// a card, a chip, a key, or the pointer asks for something.
///
/// These are the behaviours a migration can lose quietly, so every check names
/// the user-visible rule it protects.
struct SuxClipboardHistoryPanelTests {
    private static let day: TimeInterval = 86_400
    private static var base: Date { Date(timeIntervalSince1970: 1_767_225_600) } // 2026-01-01T00:00:00Z
    private static var later: Date { base.addingTimeInterval(-day) }

    static func run(_ suite: TestSuite) {
        collections(suite)
        chips(suite)
        selection(suite)
        batches(suite)
        pasteHandoff(suite)
        previews(suite)
        keyboard(suite)
        columns(suite)
        viewModel(suite)
        commands(suite)
    }

    // MARK: - Fixtures

    private static func text(_ id: String, at time: Date, content: String) -> SuxClipboardHistoryEntry {
        SuxClipboardHistoryEntry(id: id, type: SuxClipboardHistoryEntry.textKind, timestamp: time, content: content)
    }

    private static func image(_ id: String, at time: Date, path: String = "/tmp/clip.png",
                              thumbnail: String? = "/tmp/clip.jpg") -> SuxClipboardHistoryEntry {
        SuxClipboardHistoryEntry(id: id, type: SuxClipboardHistoryEntry.imageKind, timestamp: time,
                                 imagePath: path, thumbnailPath: thumbnail)
    }

    private static func pin(_ source: SuxClipboardHistoryEntry, id: String, at time: Date,
                            top: Date? = nil) -> SuxClipboardHistoryEntry {
        SuxClipboardHistoryEntry(id: id, type: source.type, timestamp: source.timestamp,
                                 content: source.content, imagePath: source.imagePath,
                                 sourceImagePath: source.imagePath, thumbnailPath: source.thumbnailPath,
                                 sourceID: source.id, pinnedAt: time, topMarkedAt: top)
    }

    // MARK: - The list

    private static func collections(_ suite: TestSuite) {
        let older = text("old", at: later, content: "older note")
        let newer = text("new", at: base, content: "newest note")
        let picture = image("pic", at: base.addingTimeInterval(-60))
        let copy = pin(newer, id: "pin-new", at: later)

        let all = SuxClipboardHistoryFilter.collections(entries: [older, newer, picture],
                                                        pins: [copy],
                                                        scope: .all, kind: .all, query: "")
        suite.expect(all.first?.id == "pin-new" && all.first?.uid == "new",
                     "the pinned copy leads and carries the identity of the entry it came from")
        suite.expect(all.filter { $0.uid == "new" }.count == 1,
                     "a pinned copy replaces its source entry instead of duplicating the card")
        suite.expect(all.count == 3, "the pinned copy of a listed entry adds no extra card")
        let order = all.map(\.timestamp)
        suite.expect(order == order.sorted(by: >), "the list is newest first")

        let sameTime = text("plain", at: base, content: "plain at the same instant")
        let tied = SuxClipboardHistoryFilter.collections(entries: [sameTime],
                                                         pins: [pin(sameTime, id: "pin-plain", at: base)],
                                                         scope: .all, kind: .all, query: "")
        suite.expect(tied.first?.id == "pin-plain",
                     "at an equal timestamp the pinned copy outranks the entry it came from")

        let pinned = SuxClipboardHistoryFilter.collections(entries: [older, newer],
                                                           pins: [pin(older, id: "p-old", at: older.timestamp, top: base),
                                                                  pin(newer, id: "p-new", at: newer.timestamp)],
                                                           scope: .pinned, kind: .all, query: "")
        suite.expect(pinned.map(\.id) == ["p-old", "p-new"],
                     "the Pinned scope puts the item marked Top first, then the newest pin")

        let scoped = SuxClipboardHistoryFilter.collections(entries: [older, newer],
                                                           pins: [copy],
                                                           scope: .date(older.dateKey),
                                                           kind: .all, query: "")
        suite.expect(scoped.map(\.id) == ["old"],
                     "a date chip shows that day's entries and not the pinned copies of other days")

        let images = SuxClipboardHistoryFilter.collections(entries: [older, newer, picture],
                                                           pins: [], scope: .all, kind: .image, query: "")
        suite.expect(images.map(\.id) == ["pic"], "the Images chip leaves only images")
        let texts = SuxClipboardHistoryFilter.collections(entries: [older, newer, picture],
                                                          pins: [], scope: .all, kind: .text, query: "")
        suite.expect(texts.map(\.id).sorted() == ["new", "old"], "the Text chip leaves only text")
        let unfiltered = SuxClipboardHistoryFilter.collections(entries: [older, newer, picture],
                                                               pins: [], scope: .all, kind: .all, query: "")
        suite.expect(unfiltered.count == 3, "with no kind chip pressed every kind shows")

        // Search folds case and diacritics, and the stamp and the kind marker
        // are part of what a query may hit.
        let folded = SuxClipboardHistoryFilter.collections(entries: [text("f", at: base, content: "Crème Brûlée")],
                                                           pins: [], scope: .all, kind: .all, query: "creme")
        suite.expect(folded.count == 1, "search ignores case and diacritics")
        let stamp = SuxClipboardHistoryFilter.collections(entries: [older, newer], pins: [],
                                                          scope: .all, kind: .all, query: older.displayStamp)
        suite.expect(stamp.map(\.id) == ["old"], "search matches the timestamp the card shows")
        let marker = SuxClipboardHistoryFilter.collections(entries: [older, picture], pins: [],
                                                           scope: .all, kind: .all, query: "IMAGE")
        suite.expect(marker.map(\.id) == ["pic"], "searching a kind marker finds that kind")
        let misses = SuxClipboardHistoryFilter.collections(entries: [older, newer], pins: [],
                                                           scope: .all, kind: .all, query: "zebra")
        suite.expect(misses.isEmpty, "a query that matches nothing empties the list")

        let many = (0..<50).map { text("m\($0)", at: base.addingTimeInterval(Double($0)), content: "note \($0)") }
        let full = SuxClipboardHistoryFilter.collections(entries: many, pins: [], scope: .all, kind: .all, query: "")
        suite.expect(SuxClipboardHistoryFilter.page(of: full,
                                                    loadedCount: SuxClipboardHistoryFilter.pageSize).count == 32,
                     "a new page draws 32 cards and keeps the rest behind Load more")
        suite.expect(SuxClipboardHistoryFilter.page(of: full, loadedCount: 64).count == 50,
                     "Load more past the end draws the whole list without running off it")
    }

    // MARK: - Chips

    private static func chips(_ suite: TestSuite) {
        let now = Date()
        let calendar = Calendar.current
        func entry(_ offset: Int) -> SuxClipboardHistoryEntry {
            text("d\(offset)", at: calendar.date(byAdding: .day, value: -offset, to: now) ?? now, content: "note")
        }
        let empty = SuxClipboardHistoryFilter.dateChips(entries: [], now: now, calendar: calendar)
        suite.expect(empty.map(\.key) == [SuxClipboardHistoryEntry.dateFormatter.string(from: now)],
                     "Today is a permanent chip, so a panel opened early in the day can switch to it")
        suite.expect(empty.first?.label == "Today", "the newest chip reads Today")

        let dates = SuxClipboardHistoryFilter.dateChips(entries: [entry(0), entry(1), entry(3)],
                                                        now: now, calendar: calendar)
        suite.expect(dates.map(\.label) == ["Today", "Yesterday", dates.last?.label ?? ""],
                     "the chips read Today, Yesterday, then the month and day")
        suite.expect(dates.count == 3, "a day with no entries gets no chip")
        suite.expect(dates.last?.key == SuxClipboardHistoryEntry.dateFormatter
            .string(from: calendar.date(byAdding: .day, value: -3, to: now) ?? now),
                     "the last chip is the day four days back, skipping the empty days")
        let week = SuxClipboardHistoryFilter.dateChips(entries: (0..<12).map { entry($0) },
                                                       now: now, calendar: calendar)
        suite.expect(week.count == 7, "the chips cover the seven-day retention and no further")

        let header = SuxClipboardHistoryChip.chips(dates: dates)
        suite.expect(header.first?.label == "📍" && header[1].label == "All",
                     "the Pinned and All chips come before the dates")
        suite.expect(header.last?.label == "Images" && header[header.count - 2].label == "Text",
                     "the kind chips follow the dates, so the separator falls between them")
        suite.expect(header.filter { $0.isPressed(scope: .all, kind: .all) }.map(\.id) == ["scope:all"],
                     "the opening state reads as All with no kind chip pressed")
        suite.expect(header.first { $0.id == "kind:text" }?.isPressed(scope: .all, kind: .text) == true,
                     "a kind chip reads as pressed while its kind filters the list")
        suite.expect(header.first { $0.id == "scope:pinned" }?.isPressed(scope: .pinned, kind: .all) == true,
                     "the Pinned chip reads as pressed while the pins are shown")
    }

    // MARK: - Selection and batches

    private static func selection(_ suite: TestSuite) {
        var selection: [String] = []
        var outcome = SuxClipboardHistorySelection.toggle(selection, uid: "a")
        selection = outcome.selection
        suite.expect(outcome.outcome == .added && selection == ["a"], "a tick joins the batch")
        suite.expect(SuxClipboardHistorySelection.order(selection, uid: "a") == 1,
                     "the first card ticked shows order 1")
        outcome = SuxClipboardHistorySelection.toggle(selection, uid: "b")
        selection = outcome.selection
        suite.expect(SuxClipboardHistorySelection.order(selection, uid: "b") == 2,
                     "the second card ticked shows order 2")
        outcome = SuxClipboardHistorySelection.toggle(selection, uid: "a")
        selection = outcome.selection
        suite.expect(outcome.outcome == .removed && selection == ["b"],
                     "ticking the strip again leaves the batch")
        suite.expect(SuxClipboardHistorySelection.order(selection, uid: "a") == nil,
                     "a card out of the batch shows no order number")
        suite.expect(SuxClipboardHistorySelection.order(selection, uid: "b") == 1,
                     "leaving the batch renumbers the cards that stayed")
        suite.expect(SuxClipboardHistorySelection.selected(selection, uid: "b"),
                     "the ticked card reads as selected")

        let full = Array(0..<SuxClipboardHistorySelection.limit).map { "id\($0)" }
        let refused = SuxClipboardHistorySelection.toggle(full, uid: "one-too-many")
        suite.expect(refused.outcome == .refused && refused.selection == full,
                     "the card after the last allowed selection is refused and the batch keeps its cap")
        suite.expect(full.count == 99 && SuxClipboardHistorySelection.limit == 99,
                     "the batch caps at 99 items, the limit the panel states")
        suite.expect(SuxClipboardHistorySelection.limitMessage.contains("99"),
                     "the refusal names the cap")

        let old = text("old", at: base.addingTimeInterval(-100), content: "old")
        let mid = text("mid", at: base.addingTimeInterval(-50), content: "mid")
        let new = text("new", at: base, content: "new")
        let unticked = SuxClipboardHistorySelection.ordered(entries: [new, old, mid],
                                                            selection: ["new", "mid", "old"],
                                                            selectionOrder: false)
        suite.expect(unticked.map(\.id) == ["old", "mid", "new"],
                     "Paste All Selected replays the batch oldest first")
        let byTick = SuxClipboardHistorySelection.ordered(entries: [new, old, mid],
                                                          selection: ["new", "mid", "old"],
                                                          selectionOrder: true)
        suite.expect(byTick.map(\.id) == ["new", "mid", "old"],
                     "Paste Selected in Selection Order keeps the order the cards were ticked in")
        let tie = text("tie", at: base, content: "tie")
        let tied = SuxClipboardHistorySelection.ordered(entries: [tie, new], selection: ["new", "tie"],
                                                        selectionOrder: false)
        suite.expect(Set(tied.map(\.id)) == ["new", "tie"] && tied.count == 2,
                     "entries at the same instant all reach the batch, in a stable order")

        let kinds = SuxClipboardHistorySelection.selectedKinds(Set(["a", "b"]),
                                                              entries: [text("a", at: base, content: "t"),
                                                                        image("b", at: base)])
        suite.expect(kinds == [SuxClipboardHistoryEntry.imageKind, SuxClipboardHistoryEntry.textKind],
                     "the batch's kinds drive the path-only actions")
        let textOnly = SuxClipboardHistorySelection.selectedKinds(Set(["a"]),
                                                                 entries: [text("a", at: base, content: "t")])
        suite.expect(textOnly == [SuxClipboardHistoryEntry.textKind],
                     "a batch of text alone offers no image path action")
    }

    private static func batches(_ suite: TestSuite) {
        let old = text("old", at: base.addingTimeInterval(-100), content: "old")
        let mid = text("mid", at: base.addingTimeInterval(-50), content: "mid")
        let new = text("new", at: base, content: "new")
        let drawn = [new, mid, old]

        let resolved = SuxClipboardHistoryPastePlan.resolvedSelection(uids: ["new", "old"], entries: drawn, pins: [])
        suite.expect(resolved?.map(\.id).sorted() == ["new", "old"], "the batch resolves the ticked cards")
        suite.expect(SuxClipboardHistoryPastePlan.resolvedSelection(uids: ["new", "gone"],
                                                                    entries: drawn, pins: []) == nil,
                     "one card that has gone voids the whole batch instead of pasting a silent subset")
        suite.expect(SuxClipboardHistoryPastePlan.resolvedSelection(uids: [], entries: drawn, pins: []) == nil,
                     "an empty selection is not a batch")
        let deduped = SuxClipboardHistoryPastePlan.resolvedSelection(uids: ["new", "new"], entries: drawn, pins: [])
        suite.expect(deduped?.count == 1, "a card ticked twice is pasted once")
        let pinned = pin(old, id: "pin-old", at: old.timestamp)
        suite.expect(SuxClipboardHistoryPastePlan.resolvedSelection(uids: ["old"], entries: [],
                                                                    pins: [pinned])?.count == 1,
                     "a pinned card resolves through the pinned copy")

        let range = SuxClipboardHistoryPastePlan.range(drawn: drawn, startUID: "mid")
        suite.expect(range?.map(\.id) == ["mid", "new"],
                     "Paste from Current to First starts at the clicked card and runs up to the newest")
        suite.expect(SuxClipboardHistoryPastePlan.range(drawn: drawn, startUID: "new")?.map(\.id) == ["new"],
                     "the newest card's range is itself")
        suite.expect(SuxClipboardHistoryPastePlan.range(drawn: drawn, startUID: "absent") == nil,
                     "a card that is not drawn yields no range")

        suite.expect(SuxClipboardHistoryPastePlan.textBatch([old, mid, new]) == "old\nmid\nnew",
                     "a text batch joins its items with newlines and ends on the last item")
        suite.expect(SuxClipboardHistoryPastePlan.textBatch([old]) == "old",
                     "a single text item is pasted without a trailing newline")
        suite.expect(SuxClipboardHistoryPastePlan.textBatch([old, image("pic", at: base)]) == nil,
                     "a batch with an image in it is pasted item by item, not joined")
        suite.expect(SuxClipboardHistoryPastePlan.textBatch([]) == nil, "an empty batch joins to nothing")
    }

    // MARK: - The paste handoff

    /// The gate in front of every clipboard paste. The panel is a non-activating
    /// window and the delivery is addressed to the target's pid, so the target is
    /// already the frontmost application: what the gate waits for is the panel's
    /// own exit, never an activation the panel no longer asks for.
    private static func pasteHandoff(_ suite: TestSuite) {
        suite.expect(SuxClipboardPasteHandoff.step(panelHoldsFocus: true, targetIsFrontmost: true, elapsed: 0) == .wait,
                     "a paste waits for the panel to leave the screen instead of posting over it")
        suite.expect(SuxClipboardPasteHandoff.step(panelHoldsFocus: false, targetIsFrontmost: true,
                                                   elapsed: SuxClipboardPasteHandoff.pollInterval) == .post,
                     "the paste goes as soon as the panel is gone and the target is frontmost, with no activation step in front of it")
        suite.expect(SuxClipboardPasteHandoff.step(panelHoldsFocus: false, targetIsFrontmost: false, elapsed: 0) == .wait,
                     "a paste is aimed at the application being worked in, not at whatever window is frontmost")
        suite.expect(SuxClipboardPasteHandoff.step(panelHoldsFocus: false, targetIsFrontmost: false,
                                                   elapsed: SuxClipboardPasteHandoff.timeout) == .postAfterTimeout,
                     "a paste whose target never answers is delivered anyway, so the panel never leaves the pasteboard rewritten with nothing typed")
        suite.expect(SuxClipboardPasteHandoff.step(panelHoldsFocus: true, targetIsFrontmost: true,
                                                   elapsed: SuxClipboardPasteHandoff.timeout) == .postAfterTimeout,
                     "a panel that never reports itself closed cannot hold a paste hostage")
        suite.expect(SuxClipboardPasteHandoff.pollInterval < SuxClipboardPasteHandoff.settleDelay
                     && SuxClipboardPasteHandoff.settleDelay < SuxClipboardPasteHandoff.timeout,
                     "the handoff polls faster than it settles, and its timeout stays its last resort")
    }

    // MARK: - Manual preview

    private static func previews(_ suite: TestSuite) {
        let lines = (1...40).map { "line \($0)" }.joined(separator: "\n")
        let excerpt = SuxClipboardHistoryPreview.textExcerpt(lines)
        suite.expect(excerpt.components(separatedBy: .newlines).count
                         == SuxClipboardHistoryPreview.maximumPreviewLines + 1,
                     "a long text preview is capped at 30 lines plus its note")
        suite.expect(excerpt.hasSuffix(SuxClipboardHistoryPreview.truncationSuffix),
                     "the capped preview says it is limited to the first 30 lines")
        suite.expect(SuxClipboardHistoryPreview.textExcerpt("one\ntwo") == "one\ntwo",
                     "a short text preview is shown whole")

        let picture = image("pic", at: base)
        let present = SuxClipboardHistoryPreview.content(for: picture) { $0 == "/tmp/clip.png" }
        suite.expect(present == .image(path: "/tmp/clip.png"), "an image preview reads the stored file")
        suite.expect(SuxClipboardHistoryPreview.content(for: picture) { _ in false } == nil,
                     "an image whose file has gone previews as nothing instead of a broken card")
        let words = text("t", at: base, content: "hello")
        suite.expect(SuxClipboardHistoryPreview.content(for: words) == .text("hello"),
                     "a text preview shows the entry's text")

        // A card's middle click opens that preview, and takes nothing else.
        let card = CGRect(x: 0, y: 0, width: 230, height: 120)
        suite.expect(SuxClipboardCardClick.handlesMiddleClick(eventType: .otherMouseDown, buttonNumber: 2,
                                                             point: CGPoint(x: 40, y: 40),
                                                             bounds: card, isHidden: false),
                     "middle click on a card opens its preview")
        suite.expect(!SuxClipboardCardClick.handlesMiddleClick(eventType: .leftMouseDown, buttonNumber: 0,
                                                              point: CGPoint(x: 40, y: 40),
                                                              bounds: card, isHidden: false),
                     "a left click stays the card's own paste")
        suite.expect(!SuxClipboardCardClick.handlesMiddleClick(eventType: .otherMouseDown, buttonNumber: 2,
                                                              point: CGPoint(x: 300, y: 40),
                                                              bounds: card, isHidden: false),
                     "a middle click beside the card is not its preview")
        suite.expect(!SuxClipboardCardClick.handlesMiddleClick(eventType: .otherMouseDown, buttonNumber: 2,
                                                              point: CGPoint(x: 40, y: 40),
                                                              bounds: card, isHidden: true),
                     "a card in a hidden branch claims no middle click")

        // The preview's own closing gestures, read from the panel's source:
        // a single click on the card or the backdrop closes, a right click over
        // the preview closes, and a double click is answered by an explicit
        // no-op so it closes nothing and its second click cannot fall through
        // to the card underneath and paste it.
        let panelSource = (try? String(contentsOfFile:
                "Sources/Vorssaint/UI/Clipboard/SuxClipboardHistoryPanelView.swift", encoding: .utf8)) ?? ""
        let panelCode = panelSource.components(separatedBy: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
        suite.expect(!panelCode.isEmpty, "the clipboard panel source is readable from the repo root")
        func occurrences(of needle: String) -> Int {
            panelCode.components(separatedBy: needle).count - 1
        }
        suite.expect(occurrences(of: "TapGesture(count: 2).onEnded { model.dismissPreview() }") == 0,
                     "a double click on the preview closes nothing")
        suite.expect(occurrences(of: ".highPriorityGesture(TapGesture(count: 2).onEnded { })") == 2,
                     "the preview card and its backdrop each consume a double click")
        suite.expect(occurrences(of: ".highPriorityGesture(TapGesture().onEnded { model.dismissPreview() })") == 1,
                     "the preview card closes on a single click")
        suite.expect(occurrences(of: ".onTapGesture { model.dismissPreview() }") == 1,
                     "the preview backdrop closes on a single click")
        suite.expect(occurrences(of: "SuxClipboardPreviewRightClick(onClose: { model.dismissPreview() })") == 1,
                     "a right click over the preview closes it")
        suite.expect(occurrences(of: "event.type == .rightMouseDown") == 1,
                     "the preview's right-click target claims only the right click")
    }

    // MARK: - The keyboard walk

    private static func keyboard(_ suite: TestSuite) {
        let context = SuxClipboardKeyboardRouter.Context(filterCount: 5, cardUIDs: ["a", "b", "c"], columns: 2)
        var router = SuxClipboardKeyboardRouter()
        suite.expect(router.handle(.tab(forward: false), context: context) == .none,
                     "Shift+Tab at the search box has nowhere behind it to go")
        suite.expect(router.handle(.tab(forward: true), context: context) == .focusFilter(0),
                     "Tab leaves the search box for the first chip")
        suite.expect(router.handle(.tab(forward: true), context: context) == .focusCard(0),
                     "Tab leaves the chips for the newest result")
        suite.expect(router.handle(.tab(forward: true), context: context) == .focusCard(1),
                     "Tab walks to the next result")
        suite.expect(router.area == .cards && router.cardIndex == 1, "the caret sits on the second card")
        suite.expect(router.handle(.tab(forward: true), context: context) == .focusCard(2),
                     "Tab reaches the last result")
        suite.expect(router.handle(.tab(forward: true), context: context) == .focusSearch,
                     "Tab past the last result returns to the search box")
        suite.expect(router.handle(.tab(forward: true), context: context) == .focusFilter(0),
                     "and Tab from there starts the walk again")
        suite.expect(router.handle(.tab(forward: false), context: context) == .focusSearch,
                     "Shift+Tab steps back from the chips to the search box")

        router = SuxClipboardKeyboardRouter()
        suite.expect(router.handle(.arrow(.up), context: context) == .none,
                     "Arrow Up in the search box stays in the search box")
        suite.expect(router.handle(.arrow(.down), context: context) == .focusFilter(0),
                     "Arrow Down in the search box enters the chips")
        suite.expect(router.area == .filters && router.filterIndex == 0, "the caret is on the first chip")
        suite.expect(router.handle(.arrow(.up), context: context) == .focusSearch,
                     "Arrow Up leaves the chips for the search box")
        _ = router.setFilterFocus(1, context: context)
        suite.expect(router.handle(.arrow(.right), context: context) == .focusFilter(2),
                     "Arrow Right moves to the next chip")
        suite.expect(router.handle(.arrow(.left), context: context) == .focusFilter(1),
                     "Arrow Left moves to the previous chip")
        suite.expect(router.handle(.arrow(.right),
                                   context: SuxClipboardKeyboardRouter.Context(filterCount: 2,
                                                                              cardUIDs: ["a"], columns: 1)) == .focusFilter(1),
                     "the chip caret stops at the last chip")
        suite.expect(router.handle(.arrow(.down), context: context) == .focusCard(0),
                     "Arrow Down from the chips enters the newest result")
        var visited = SuxClipboardKeyboardRouter()
        _ = visited.focusCard(2, context: context)
        _ = visited.setFilterFocus(1, context: context)
        suite.expect(visited.handle(.arrow(.down), context: context) == .focusCard(2),
                     "Arrow Down from the chips returns to the card the caret last visited")

        // Five cards in two columns: the vertical arrow steps a row.
        let wide = SuxClipboardKeyboardRouter.Context(filterCount: 5, cardUIDs: ["a", "b", "c", "d", "e"], columns: 2)
        router = SuxClipboardKeyboardRouter()
        _ = router.focusCard(1, context: context)
        suite.expect(router.handle(.arrow(.up), context: context) == .focusFilter(0),
                     "Arrow Up from the first card row climbs back to the chips it last touched")
        router = SuxClipboardKeyboardRouter()
        _ = router.focusCard(3, context: wide)
        suite.expect(router.handle(.arrow(.up), context: wide) == .focusCard(1),
                     "Arrow Up steps one row of the grid up")
        suite.expect(router.handle(.arrow(.down), context: wide) == .focusCard(3),
                     "Arrow Down steps one row of the grid down")
        suite.expect(router.handle(.arrow(.left), context: wide) == .focusCard(2),
                     "Arrow Left steps to the previous card")
        _ = router.focusCard(0, context: wide)
        suite.expect(router.handle(.arrow(.left), context: wide) == .focusCard(0),
                     "the caret stops at the first card")
        _ = router.focusCard(4, context: wide)
        suite.expect(router.handle(.arrow(.right), context: wide) == .focusCard(4),
                     "the caret stops at the last card")
        suite.expect(router.handle(.arrow(.right),
                                   context: SuxClipboardKeyboardRouter.Context(filterCount: 5,
                                                                              cardUIDs: [], columns: 2)) == .focusResults,
                     "arrows over an emptied list keep focus on the results")

        router = SuxClipboardKeyboardRouter()
        _ = router.focusCard(2, context: context)
        suite.expect(router.handle(.activate, context: context) == .pasteCard(2),
                     "Space on a card pastes it")
        _ = router.focusCard(1, context: context)
        suite.expect(router.handle(.activate, context: context) == .pasteCard(1),
                     "Space pastes the card the caret sits on")
        suite.expect(router.handle(.searchReturn, context: context) == .none,
                     "Return on a card is not a paste: Enter belongs to the search box")
        var quiet = SuxClipboardKeyboardRouter()
        suite.expect(quiet.handle(.activate, context: context) == .none,
                     "Space in the search box types a space")
        suite.expect(quiet.handle(.searchReturn, context: context) == .none,
                     "Return in the search box is the field's own commit")
        _ = router.setFilterFocus(2, context: context)
        suite.expect(router.handle(.activate, context: context) == .activateFilter(2),
                     "Space on a chip presses it")
        suite.expect(router.handle(.searchReturn, context: context) == .activateFilter(2),
                     "Return on a chip presses it, and pastes nothing")

        // Escape peels off the menu, then the preview, then the search, then
        // closes the panel.
        var escaping = SuxClipboardKeyboardRouter()
        suite.expect(escaping.handle(.escape, context: context, menuOpen: true) == .dismissMenu,
                     "Escape closes the context menu first")
        suite.expect(escaping.handle(.escape, context: context, previewOpen: true) == .dismissPreview,
                     "then the manual preview")
        suite.expect(escaping.handle(.escape, context: context, searchDraft: "typed") == .clearSearch,
                     "then the text typed in the search box")
        suite.expect(escaping.handle(.escape, context: context) == .closePanel,
                     "and with nothing left to clear, Escape closes the panel")

        // The caret follows the card it was on across a filter that rewrites
        // the list, and lands on its old row when the card is gone.
        var kept = SuxClipboardKeyboardRouter()
        _ = kept.focusCard(1, context: context)
        kept.reconcile(cardUIDs: ["c", "b", "a"])
        suite.expect(kept.cardUID == "b" && kept.cardIndex == 1,
                     "the caret stays on the same row when a filter reorders the list")
        _ = kept.focusCard(2, context: context)
        kept.reconcile(cardUIDs: ["a"])
        suite.expect(kept.cardIndex == 0 && kept.cardUID == "a",
                     "when the card under the caret is filtered out, the caret takes the row it was on")
        var reset = SuxClipboardKeyboardRouter()
        _ = reset.focusCard(2, context: context)
        reset.reset()
        suite.expect(reset.area == .search && reset.cardIndex == -1 && reset.lastCardIndex == -1,
                     "an opening puts the caret in the search box, so the first Tab reaches the newest result")
    }

    // MARK: - Grid geometry

    private static func columns(_ suite: TestSuite) {
        let model = SuxClipboardHistoryViewModel()
        suite.expect(model.columns == 1, "an unmeasured grid steps one column")
        model.noteGridWidth(496)
        suite.expect(model.columns == 2, "a 496-point grid fits two 230-point cards")
        model.noteGridWidth(738)
        suite.expect(model.columns == 3, "a 738-point grid fits three, so Arrow Down steps three cards")
        model.noteGridWidth(100)
        suite.expect(model.columns == 1, "a grid narrower than one card still steps one column")
    }

    // MARK: - The view model

    private static func viewModel(_ suite: TestSuite) {
        // Anchored at today's noon, so the panel's Today chip names the day
        // every fixture entry is on, whatever the machine's clock and zone are.
        let calendar = Calendar.current
        let noon = calendar.date(byAdding: .hour, value: 12, to: calendar.startOfDay(for: Date())) ?? Date()
        let entries = (0..<40).map { text("e\($0)", at: noon.addingTimeInterval(Double(40 - $0)),
                                                                  content: "note \($0)") }
            + [image("pic", at: noon.addingTimeInterval(41))]
        let model = SuxClipboardHistoryViewModel()
        model.present(entries: entries, pins: [])
        suite.expect(model.drawn.count == 32 && model.matchingCount == 41 && model.showsLoadMore,
                     "opening draws the first 32 cards and offers Load more for the rest")
        suite.expect(model.scope == .all && model.kind == .all && model.query.isEmpty
                        && model.searchDraft.isEmpty && model.selection.isEmpty && model.preview == nil
                        && model.notice == nil,
                     "opening shows the whole list with no filter, selection, preview, menu, or notice left over")
        model.loadMore()
        suite.expect(model.drawn.count == 41 && !model.showsLoadMore, "Load more draws the rest of the list once")

        // The chips: a scope chip picks a scope, a kind chip toggles its kind.
        let textChip = model.chips.firstIndex { $0.target == .kind(.text) } ?? -1
        model.activate(chip: textChip)
        suite.expect(model.kind == .text && model.matchingCount == 40,
                     "the Text chip filters the grid to text")
        model.activate(chip: textChip)
        suite.expect(model.kind == .all, "pressing the same kind chip again clears the filter")
        model.activate(chip: model.chips.firstIndex { $0.target == .scope(.pinned) } ?? -1)
        suite.expect(model.scope == .pinned && model.drawn.isEmpty,
                     "the Pinned chip switches the grid to the pins, which are empty here")
        model.activate(chip: model.chips.firstIndex { $0.target == .scope(.all) } ?? -1)
        suite.expect(model.scope == .all && model.drawn.count == 32,
                     "the All chip restores the whole list and the page")
        let todayChip = model.chips.firstIndex { chip in
            if case .scope(.date) = chip.target { return true }
            return false
        } ?? -1
        model.activate(chip: todayChip)
        suite.expect(model.scope.dateKey != nil && model.matchingCount == 41,
                     "a date chip narrows the grid to its day")
        model.activate(chip: model.chips.firstIndex { $0.target == .scope(.all) } ?? -1)

        // Search commits on Enter and is dropped by Escape.
        model.searchDraft = "note 7"
        model.commitSearch()
        suite.expect(model.query == "note 7"
                        && model.drawn.allSatisfy { ($0.content ?? "").contains("note 7") },
                     "Enter applies the search to the grid")
        model.clearSearch()
        suite.expect(model.query.isEmpty && model.searchDraft.isEmpty && model.drawn.count == 32,
                     "Escape drops the typed search and the filter it set, and restores the page")
        model.searchDraft = "  note 7  "
        model.commitSearch()
        suite.expect(model.query == "note 7", "the search box trims what is typed around the query")
        model.clearSearch()
        model.searchDraft = "nothing matches this"
        model.commitSearch()
        suite.expect(model.drawn.isEmpty && model.matchingCount == 0,
                     "a search that matches nothing draws the empty state")
        model.clearSearch()

        // The cap: 99 cards, then a beep and the limit in words.
        var beeps = 0
        model.beep = { beeps += 1 }
        let many = (0..<120).map { text("c\($0)", at: noon.addingTimeInterval(Double(120 - $0)), content: "cap") }
        model.present(entries: many, pins: [])
        for entry in many.prefix(100) { model.toggleSelection(entry) }
        suite.expect(model.selection.count == 99 && beeps == 1 && model.notice?.contains("99") == true,
                     "the card after the cap is refused with a beep and the limit in words")
        suite.expect(model.selectionOrder(for: model.selection.first ?? "") == 1,
                     "the first card ticked carries order 1")
        model.toggleSelection(many[0])
        suite.expect(model.selection.count == 98 && model.selectionOrder(for: many[1].uid) == 1,
                     "leaving the batch renumbers the cards that stayed")
        model.clearSelection()
        suite.expect(model.selection.isEmpty, "a paste clears the selection")

        // The previews.
        model.present(entries: entries, pins: [])
        model.fileExists = { _ in false }
        model.showPreview(for: image("pic", at: noon))
        suite.expect(model.preview == nil && beeps == 2, "an image whose file is gone previews as nothing, with a beep")
        model.showPreview(for: text("t", at: noon, content: "one\ntwo"))
        suite.expect(model.preview == .text("one\ntwo"), "a text preview opens over the grid")
        model.dismissPreview()
        suite.expect(model.preview == nil, "and dismissing it leaves the grid")

        // Keyboard: the model turns a routed key into focus, a paste, or a close.
        model.present(entries: entries, pins: [])
        let recorder = RecordingActions()
        model.actions = recorder
        suite.expect(model.handle(.tab(forward: true)) && model.area == .filters,
                     "Tab moves the caret to the chips")
        suite.expect(model.handle(.tab(forward: true)) && model.area == .cards && model.cursorIndex == 0,
                     "Tab from the chips puts the caret on the newest result")
        recorder.commands.removeAll()
        model.handle(.activate)
        suite.expect(recorder.commands.count == 1 && model.cursorIndex == 0,
                     "Space on the card under the caret pastes it")
        // The paste recorded above is the baseline: Return must not add one.
        recorder.commands.removeAll()
        suite.expect(!model.handle(.searchReturn) && recorder.commands.isEmpty,
                     "Return on the caret's card pastes nothing: the panel leaves it to the search box")
        // Enter the search box the way the keyboard does, then type and escape.
        suite.expect(model.handle(.tab(forward: false)) && model.area == .filters,
                     "Shift+Tab leaves the grid for the chips")
        suite.expect(model.handle(.tab(forward: false)) && model.area == .search,
                     "Shift+Tab leaves the chips for the search box")
        model.searchDraft = "note 3"
        model.handle(.escape)
        suite.expect(model.query.isEmpty && model.searchDraft.isEmpty,
                     "Escape in the search box clears what is typed there")
        recorder.commands.removeAll()
        suite.expect(model.area == .search && !model.handle(.searchReturn) && recorder.commands.isEmpty,
                     "Return in the search box is left to the field")
        model.handle(.escape)
        suite.expect(recorder.commands.contains(.close), "Escape with nothing to clear closes the panel")
        recorder.commands.removeAll()
        suite.expect(!model.handle(.arrow(.left)), "Arrow Left in the search box moves the caret in the field")

        // A capture that arrives while the panel is open joins the grid.
        model.replaceData(entries: entries + [text("fresh", at: noon.addingTimeInterval(200), content: "fresh")],
                          pins: [])
        suite.expect(model.matchingCount == 42 && model.drawn.first?.id == "fresh",
                     "a copy captured while the panel is open appears at the top of the list")
        let token = model.openToken
        model.present(entries: entries, pins: [])
        suite.expect(model.openToken == token + 1 && model.focusSearchToken > 0,
                     "an opening re-arms the entry animation and asks for the search box")
        model.toggleSelection(entries[0])
        model.showPreview(for: entries[0])
        model.resetForClose()
        suite.expect(model.selection.isEmpty && model.preview == nil && model.cursorIndex == -1
                        && model.area == .search && model.focusedChip == nil,
                     "closing drops the selection, the preview, and the caret, so the next opening is clean")
    }

    // MARK: - Commands the service must carry out

    private static func commands(_ suite: TestSuite) {
        let old = text("old", at: base.addingTimeInterval(-100), content: "old")
        let mid = text("mid", at: base.addingTimeInterval(-50), content: "mid")
        let new = text("new", at: base, content: "new")
        let picture = image("pic", at: base.addingTimeInterval(10), path: "/tmp/clip.png")
        let entries = [new, mid, old, picture]
        let model = SuxClipboardHistoryViewModel()
        let recorder = RecordingActions()
        model.actions = recorder
        var beeps = 0
        model.beep = { beeps += 1 }
        model.present(entries: entries, pins: [])
        suite.expect(model.drawn.map(\.id) == ["pic", "new", "mid", "old"],
                     "the grid is newest first, so Paste from Current to First has a defined first")

        model.paste(new)
        suite.expect(recorder.commands.last == .paste(entries: [new], selectionOrder: false, pathsOnly: false),
                     "clicking a card pastes that card")
        model.copy(old)
        suite.expect(recorder.commands.last == .copy(old), "Copy writes one entry to the pasteboard")
        model.copyPath(picture)
        suite.expect(recorder.commands.last == .copyPath(picture),
                     "Copy Path puts the image's file path on the pasteboard")
        model.pastePath(picture)
        suite.expect(recorder.commands.last == .pastePath(picture), "Paste Path sends that path to the target app")
        model.togglePin(mid)
        suite.expect(recorder.commands.last == .togglePin(mid), "Pin and Unpin ask the store")
        model.markTop(mid, marked: true)
        suite.expect(recorder.commands.last == .markTop(mid, marked: true), "Top marks a pinned item")
        model.restart()
        suite.expect(recorder.commands.last == .restart, "Restart asks the app to relaunch")
        model.requestClearAll()
        suite.expect(model.confirmsClearAll, "Clear All asks before deleting the history")
        model.confirmClearAll()
        suite.expect(recorder.commands.contains(.clearAll) && !model.confirmsClearAll,
                     "confirming clears the history, and the sheet's cancel leaves it alone")

        // Batch actions: the menu builds them from the whole selection.
        recorder.commands.removeAll()
        model.toggleSelection(new)
        model.toggleSelection(old)
        model.pasteSelection(selectionOrder: false, pathsOnly: false)
        suite.expect(recorder.commands.last == .paste(entries: [old, new], selectionOrder: false, pathsOnly: false),
                     "Paste All Selected sends the batch oldest first")
        recorder.commands.removeAll()
        model.pasteSelection(selectionOrder: true, pathsOnly: false)
        suite.expect(recorder.commands.last == .paste(entries: [new, old], selectionOrder: true, pathsOnly: false),
                     "Paste Selected in Selection Order sends it in the tick order")
        suite.expect(!model.hasSelectedImage, "a batch of text alone unlocks no path action")
        recorder.commands.removeAll()
        model.toggleSelection(picture)
        model.pasteSelection(selectionOrder: false, pathsOnly: true)
        suite.expect(recorder.commands.last == .paste(entries: [old, new, picture],
                                                      selectionOrder: false, pathsOnly: true),
                     "Paste All Selected Paths sends the same batch as paths")
        suite.expect(model.hasSelectedImage, "a ticked image unlocks the path-only batch actions")

        recorder.commands.removeAll()
        model.pasteRange(from: picture, pathsOnly: false)
        suite.expect(recorder.commands.last == .pasteRange(entries: [picture], pathsOnly: false),
                     "the range action on the newest card is that card alone")
        model.pasteRange(from: old, pathsOnly: true)
        suite.expect(recorder.commands.last == .pasteRange(entries: [old, mid, new, picture], pathsOnly: true),
                     "and from an older card it walks up through every card drawn above it")

        // A batch that no longer resolves is refused, not partly pasted.
        recorder.commands.removeAll()
        model.toggleSelection(text("gone", at: base, content: "gone"))
        model.pasteSelection(selectionOrder: false, pathsOnly: false)
        suite.expect(recorder.commands.isEmpty && beeps == 1,
                     "a selection holding a card that has left the history sends no paste and says so")

        // A card deleted from the history leaves the batch.
        model.clearSelection()
        model.toggleSelection(new)
        model.replaceData(entries: [mid, old, picture], pins: [])
        suite.expect(model.selection.isEmpty,
                     "a card deleted from the history leaves the batch instead of stalling it")
    }
}

private final class RecordingActions: SuxClipboardHistoryActions {
    var commands: [SuxClipboardHistoryCommand] = []

    func suxClipboardHistory(_ model: SuxClipboardHistoryViewModel, didSend command: SuxClipboardHistoryCommand) {
        commands.append(command)
    }
}
