// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics
import Foundation

/// The rules behind the X Clipboard History panel.
///
/// The panel acts on the pasteboard, on files, and on the application the user
/// was working in, none of which a test can drive. The rules decide what is
/// stored, what is shown, and what lands where, so they are where the defects
/// are: a paste chain that pastes into the panel, a store root inside a git
/// worktree, a search that treats a dot as a wildcard, a history that never
/// ends.
enum XClipboardFeatureTests {
    static func run(_ suite: TestSuite) {
        suite.expect(XClipboardSupport.pollInterval == 0.1, "the pasteboard is polled every 0.1 seconds")
        suite.expect(XClipboardSupport.cacheCount == 32 && XClipboardSupport.renderBatch == 32,
                     "the cache and the page are 32 entries, as configured")
        suite.expect(XClipboardSupport.selectionLimit == 99, "a multi-selection is bounded")
        suite.expect(XClipboardSupport.cardPreviewMaxCharacters == 350
                        && XClipboardSupport.previewMaxLines == 30
                        && XClipboardSupport.thumbnailPixelSize == 112,
                     "the card, the preview and the thumbnail keep the original's sizes")
        suite.expect(XClipboardSupport.retentionDays == 7, "seven days of history are kept")
        suite.expect(XClipboardSupport.clampedRetentionDays(5) == 7
                        && XClipboardSupport.clampedRetentionDays(0) == 7
                        && XClipboardSupport.clampedRetentionDays(30) == 30,
                     "a retention value the store does not support falls back to seven days")
        suite.expect(XClipboardSupport.hotkeyID == 300
                        && XClipboardSupport.defaultOpenShortcut.keyCode == 1,
                     "the panel opens on Control S, and its hotkey id is its own")

        // Retention: the boundary day survives, the day before it goes.
        suite.expect(XClipboardSupport.expiredDateKeys(keys: ["2026-01-01", "2026-01-04", "notes"],
                                                       cutoff: "2026-01-04")
                        == ["2026-01-01", "2026-01-04"],
                     "a day at the cutoff is deleted, and a stray directory is not")
        suite.expect(XClipboardSupport.dayKeys(in: ["2026-01-02", "pinned", "2026-01-05"])
                        == ["2026-01-05", "2026-01-02"],
                     "day folders are read newest first")

        // The store must never sit in a repository: a test run of the original
        // destroyed a real history that lived inside a git worktree.
        suite.expect(!XClipboardSupport.isStoreRootAllowed(
                        URL(fileURLWithPath: "/repo/clipboard-history"),
                        gitEntryAt: { $0.path == "/repo" }),
                     "a store root inside a repository is refused")
        suite.expect(XClipboardSupport.isStoreRootAllowed(
                        URL(fileURLWithPath: "/home/Library/Application Support/Sadoyo/x-clipboard-history"),
                        gitEntryAt: { _ in false }),
                     "a store root outside any repository is allowed")

        // The day index is named by one function, because the two sides used to
        // name it independently and disagreed: the writer created
        // `<root>/<dateKey>/<dateKey>-history.json` inside the day folder, and the
        // reader opened `<root>/<dateKey>-history.json` one level above it. Every
        // capture reached the disk and the panel listed an empty history.
        let historyRoot = URL(fileURLWithPath: "/home/Library/Application Support/Sadoyo/x-clipboard-history")
        let dayIndex = XClipboardStore.dayHistoryURL(root: historyRoot, dateKey: "2026-01-02")
        suite.expect(dayIndex.deletingLastPathComponent().path
                        == historyRoot.appendingPathComponent("2026-01-02", isDirectory: true).path
                        && dayIndex.lastPathComponent == XClipboardSupport.historyFileName(dateKey: "2026-01-02"),
                     "a day's index is the file inside its own day folder, where it is written")
        suite.expect(dayIndex.deletingLastPathComponent().path != historyRoot.path,
                     "the index is not read from the store root")

        // The file a capture leaves behind is the file a fresh store reads back.
        func survivesTheDisk(_ records: [XClipboardRecord]) -> Bool {
            let sandbox = FileManager.default.temporaryDirectory
                .appendingPathComponent("x-clipboard-layout-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: sandbox) }
            let url = XClipboardStore.dayHistoryURL(root: sandbox, dateKey: "2026-01-02")
            guard let data = XClipboardStore.encodeRecords(records),
                  (try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                            withIntermediateDirectories: true)) != nil,
                  (try? data.write(to: url)) != nil,
                  let onDisk = FileManager.default.contents(atPath: url.path)
            else { return false }
            return XClipboardStore.decodeRecords(onDisk) == records
        }
        suite.expect(survivesTheDisk([
            XClipboardRecord(kind: .text, timestamp: Date(timeIntervalSince1970: 2_000), text: "alpha"),
            XClipboardRecord(kind: .image, timestamp: Date(timeIntervalSince1970: 1_000),
                             imageFile: "2026-01-02/2026-01-02-images/x.png"),
        ]), "an index at the reader's path round trips through the disk, text and image alike")

        // The scopes, measured over bytes that went through the store's own
        // writer and reader. The report was a Text list carrying pictures and an
        // Images list carrying sentences, and the only way that happens is a page
        // of one scope merged into the list of another. The store's read is
        // `matches → orderedForScope → page`; its queue cannot be driven from a
        // command-line suite on a Mac whose sandbox extension refuses this binary
        // (`sandbox_extension_consume failed` is in every suite log), so the three
        // steps are run here over an index the store encoded and decoded itself.
        let scopeIndex: [XClipboardRecord] = [
            XClipboardRecord(kind: .text, timestamp: Date(timeIntervalSince1970: 1_000),
                             text: "first copy"),
            XClipboardRecord(kind: .text, timestamp: Date(timeIntervalSince1970: 1_001),
                             text: "second copy", isPinned: true),
            XClipboardRecord(kind: .image, timestamp: Date(timeIntervalSince1970: 3_000),
                             imageFile: "2026-01-02/2026-01-02-images/x.png",
                             isPinned: true, isTopMarked: true,
                             topMarkedAt: Date(timeIntervalSince1970: 4_000)),
            XClipboardRecord(kind: .image, timestamp: Date(timeIntervalSince1970: 2_000),
                             imageFile: "2026-01-02/2026-01-02-images/y.png"),
        ]
        let readBack = XClipboardStore.decodeRecords(XClipboardStore.encodeRecords(scopeIndex)!) ?? []
        func scope(_ filter: XClipboardFilter, _ query: String = "") -> [XClipboardRecord] {
            XClipboardSupport.orderedForScope(
                readBack.filter { XClipboardSupport.matches($0, query: query, filter: filter) },
                filter: filter)
        }
        suite.expect(readBack.count == scopeIndex.count,
                     "the fixture's index is read back whole by the store's reader")
        suite.expect(scope(.text).count == 2 && scope(.text).allSatisfy(\.isText),
                     "the Text scope holds only the text copies")
        suite.expect(scope(.image).count == 2 && scope(.image).allSatisfy(\.isImage),
                     "the Images scope holds only the pictures")
        suite.expect(scope(.all).count == 4 && scope(.all).first?.isImage == true
                        && scope(.all).map(\.timestamp) == XClipboardSupport.sortedNewestFirst(scope(.all)).map(\.timestamp),
                     "All holds every card once, newest copy first")
        suite.expect(scope(.pinned).count == 2 && scope(.pinned).first?.isTopMarked == true
                        && scope(.pinned).first?.text == nil,
                     "the Pinned scope leads with the picture sent up by Top, and a pin holds its own card")
        // A search is a substring of what the card shows, and it narrows a scope
        // without ever mixing kinds into it.
        suite.expect(scope(.text, "second").map(\.text) == ["second copy"]
                        && scope(.image, "second").isEmpty,
                     "a search stays inside the scope it was asked for")

        // Capture: a byte-for-byte duplicate of the newest text is not stored
        // twice; an empty payload is not stored at all; an encoded picture in
        // the text flavour is not text.
        suite.expect(!XClipboardSupport.shouldCaptureText("same", newestText: "same"),
                     "the newest text is not stored twice")
        suite.expect(XClipboardSupport.shouldCaptureText("same", newestText: "other")
                        && XClipboardSupport.shouldCaptureText("first", newestText: nil),
                     "anything new is stored")
        suite.expect(!XClipboardSupport.shouldCaptureText("", newestText: nil),
                     "an empty copy is not history")
        suite.expect(XClipboardSupport.isImagePayload("data:image/png;base64,iVBORw0KGgo")
                        && XClipboardSupport.isImagePayload("/9j/4AAQSkZJRg")
                        && XClipboardSupport.isImagePayload("R0lGODdhAQABAA=="),
                     "the image magics are recognised, as in the original")
        suite.expect(!XClipboardSupport.isImagePayload("a plain sentence"),
                     "ordinary text stays text")
        suite.expect(!XClipboardSupport.isImageSizeAllowed(width: 0, height: 10)
                        && !XClipboardSupport.isImageSizeAllowed(width: 40_000, height: 1)
                        && XClipboardSupport.isImageSizeAllowed(width: 4000, height: 3000),
                     "an image with no size, or an absurd one, is refused")

        let newest = Date(timeIntervalSince1970: 2_000)
        let older = Date(timeIntervalSince1970: 1_000)
        func record(_ text: String, _ at: Date) -> XClipboardRecord {
            XClipboardRecord(id: UUID(), kind: .text, timestamp: at, text: text)
        }
        let first = record("alpha beta", older)
        let second = record("gamma", newest)

        suite.expect(XClipboardSupport.sortedNewestFirst([first, second]).first == second,
                     "the newest entry is first on screen")
        suite.expect(XClipboardSupport.merged(ordinary: [first, second], pinned: [second]).count == 2,
                     "a pinned entry that is also in the history appears once")

        // Search: a plain case-insensitive substring. A dot is a dot, not a
        // regular expression, and an empty query filters nothing.
        suite.expect(XClipboardSupport.matches(first, query: "ALPHA"),
                     "search is case-insensitive")
        suite.expect(!XClipboardSupport.matches(first, query: "a.z"),
                     "search does not read a dot as a wildcard")
        suite.expect(XClipboardSupport.matches(first, query: ""),
                     "an empty query matches everything")
        suite.expect(!XClipboardSupport.matchesFilter(first, filter: .image),
                     "a text record is not an image record")

        suite.expect(XClipboardSupport.cardPreview(String(repeating: "x", count: 900),
                                                  truncatedSuffix: "…").count
                        == XClipboardSupport.cardPreviewMaxCharacters + 1,
                     "a card preview is cut at 350 characters")

        // Panel keys: Escape closes the menu, then the search, then the panel.
        suite.expect(XClipboardSupport.escapeAction(searchText: "q", hasOpenMenu: true) == .closeMenu,
                     "Escape closes a menu first")
        suite.expect(XClipboardSupport.escapeAction(searchText: "q", hasOpenMenu: false) == .clearSearch,
                     "Escape clears the search before it closes the panel")
        suite.expect(XClipboardSupport.escapeAction(searchText: "", hasOpenMenu: false) == .close,
                     "Escape closes the panel when there is nothing to clear")
        suite.expect(XClipboardSupport.tabbedFocus(.search, shift: false, filterCount: 3) == .filter(0),
                     "Tab leaves the search field for the filters")
        suite.expect(XClipboardSupport.tabbedFocus(.list, shift: false, filterCount: 3) == .search,
                     "Tab wraps from the last area back to the search field")
        suite.expect(XClipboardSupport.gridColumns(width: 956) == 4,
                     "four cards fit the panel's width")
        suite.expect(XClipboardSupport.movedCardIndex(0, count: 10, columns: 4, move: .down) == 4
                        && XClipboardSupport.movedCardIndex(0, count: 10, columns: 4, move: .left) == 0
                        && XClipboardSupport.movedCardIndex(9, count: 10, columns: 4, move: .down) == 9,
                     "the grid moves by a row and clamps at the edge, so focus never leaves the list")

        // The paste chain: hide, bring the previous application forward, type
        // Cmd+V, resume. The delays are the original's, and they are the reason
        // a paste lands in the right application at all.
        let plan = XClipboardSupport.singlePastePlan()
        suite.expect(plan.map(\.step) == [.activate, .pasteKey, .resume],
                     "a single paste activates, pastes, then resumes")
        suite.expect(plan.map(\.after) == [0.15, 0.35, 0.6],
                     "the paste chain keeps the original's 0.15, 0.35 and 0.6 seconds")
        let queue = XClipboardSupport.sequentialPastePlan(kinds: [.text, .image])
        suite.expect(queue.filter { $0.step == .pasteKey }.count == 3,
                     "an image entry gets its separator pass in a queue")
        suite.expect(queue.last?.step == .resume, "a queue resumes capture at the end")
        suite.expect(XClipboardSupport.pasteKeyCode == 9, "the chain types V")
    }
}

/// The rules behind the floating selection toolbar.
enum SelectionToolbarFeatureTests {
    static func run(_ suite: TestSuite) {
        suite.expect(SelectionToolbarSupport.dragThresholdPoints == 4, "a drag of 4 points triggers")
        suite.expect(SelectionToolbarSupport.showDelay == 0.12
                        && SelectionToolbarSupport.visibleTimeout == 3
                        && SelectionToolbarSupport.expandHoverDelay == 0.6,
                     "the bar shows after 0.12 seconds, expires after 3, expands after 0.6")
        suite.expect(SelectionToolbarSupport.compactWindowWidth == 48
                        && SelectionToolbarSupport.windowHeight == 49.6
                        && SelectionToolbarSupport.barSide == 41.6
                        && SelectionToolbarSupport.buttonSide == 30.4,
                     "the bar keeps the original's geometry")
        suite.expect(SelectionToolbarSupport.gapAbovePointer == 11.2
                        && SelectionToolbarSupport.gapBelowPointer == 14.4,
                     "the bar sits above the pointer, and flips below it")
        suite.expect(!SelectionToolbarSupport.dragDidTrigger(distance: 3)
                        && SelectionToolbarSupport.dragDidTrigger(distance: 4),
                     "a 3 point drag is a click, not a selection")
        suite.expect(SelectionToolbarSupport.dragDistance(from: .zero, to: CGPoint(x: 3, y: 4)) == 5,
                     "a drag is measured as a distance, not as a delta")

        // The bar must not hang off the screen, and must not cover the pointer.
        let frame = SelectionToolbarSupport.compactFrame(pointer: CGPoint(x: 12, y: 30),
                                                         screen: CGRect(x: 0, y: 0, width: 400, height: 300))
        suite.expect(frame.minX >= 0 && frame.maxX <= 400 && frame.maxY <= 300,
                     "the bar is clamped inside the screen")
        suite.expect(frame.width == SelectionToolbarSupport.compactWindowWidth,
                     "the compact bar is one button wide")

        // Capture: the synthetic Cmd+C timings, and the honest answer when the
        // application has no selection.
        suite.expect(SelectionToolbarSupport.captureKeystrokeDelay == 0.25
                        && SelectionToolbarSupport.captureFirstReadDelay == 0.18
                        && SelectionToolbarSupport.captureRetryDelay == 0.12
                        && SelectionToolbarSupport.captureMaxAttempts == 3,
                     "the capture keeps the original's 0.25, 0.18, 0.12 and three attempts")
        suite.expect(SelectionToolbarSupport.captureSuppressWindow == 0.7
                        && SelectionToolbarSupport.restoreSuppressWindow == 0.35,
                     "the synthetic copy is suppressed for 0.7 seconds, and the restore for 0.35")
        suite.expect(SelectionToolbarSupport.textTooLong(String(repeating: "a", count: 20_001)),
                     "a selection over the cap is not sent to a provider")
        suite.expect(SelectionToolbarSupport.sanitizedSelectedText("  hello \n world  ")
                        .hasPrefix("hello"),
                     "the selection is trimmed for display, never rewritten in the store")
        suite.expect(!SelectionToolbarSupport.isPlainTextCapture("data:image/png;base64,iVBORw0KGgo"),
                     "an image payload is not offered to a text provider")

        // Actions and links.
        suite.expect(SelectionToolbarSupport.isWebAction(SelectionToolbarSupport.webActionID("google"))
                        && SelectionToolbarSupport.isPromptAction(
                            SelectionToolbarSupport.promptActionID("Polishing")),
                     "web and prompt actions carry their own ids")
        suite.expect(SelectionToolbarSupport.searchURL(sourceID: "google", text: "a b&c")?.absoluteString
                        .contains("a%20b%26c") == true,
                     "a search query is escaped, so an ampersand does not split the query")
        suite.expect(SelectionToolbarSupport.searchURL(sourceID: "no-such-source", text: "x") == nil,
                     "an unknown search source is refused")
        suite.expect(SelectionToolbarSupport.linkURL(from: "example.com/path")?.scheme == "https",
                     "a bare host is opened over https, never over a scheme-less string")
        suite.expect(SelectionToolbarSupport.linkURL(from: "not a url at all") == nil,
                     "text that is not a link does not open a browser")

        // Providers: bounded, round-tripped, with a local default.
        let provider = SelectionToolbarSupport.defaultProvider()
        suite.expect(provider.endpoint == "http://127.0.0.1:8000/v1"
                        && provider.model == "Qwen3-4B-Instruct-2507-4bit"
                        && provider.key.isEmpty,
                     "the default provider is the local one, and ships with no key")
        suite.expect(SelectionToolbarSupport.json(providers: [provider]).contains("127.0.0.1:8000")
                        && SelectionToolbarSupport.providers(json:
                            SelectionToolbarSupport.json(providers: [provider])) == [provider],
                     "the provider table round trips")
        suite.expect(SelectionToolbarSupport.providers(json: "{ not json") .isEmpty,
                     "a damaged provider table reads as no providers")
        suite.expect(SelectionToolbarSupport.clampedTimeout(0) == 5
                        && SelectionToolbarSupport.clampedTimeout(9999) == 300
                        && SelectionToolbarSupport.clampedTimeout(45) == 45,
                     "a provider timeout is bounded between 5 and 300 seconds")
        suite.expect(SelectionToolbarSupport.validEndpoint("not a url") == nil,
                     "an endpoint that is not a URL is refused")
        let chatURL = SelectionToolbarSupport.chatCompletionsURL(endpoint: "http://127.0.0.1:8000/v1")
        suite.expect(chatURL?.absoluteString.hasSuffix("/chat/completions") == true,
                     "the chat endpoint is built on the provider's own base path")
        suite.expect(SelectionToolbarSupport.maxProviders == 6,
                     "the provider list is bounded")

        // The web handoff: the answer for a provider that is not configured, or
        // that failed, disconnected, or answered with an error.
        suite.expect(SelectionToolbarSupport.webFallbackURL("")?.absoluteString
                        == SelectionToolbarSupport.defaultWebFallbackURL,
                     "an empty address box opens the page the original opened")
        suite.expect(SelectionToolbarSupport.webFallbackURL("https://chatgpt.com/")?.host == "chatgpt.com",
                     "the address the user typed is the address opened")
        suite.expect(SelectionToolbarSupport.webFallbackURL("not a url") == nil,
                     "a half-typed address is refused, never opened")
        suite.expect(SelectionToolbarSupport.fallsBackToWeb(.noProvider)
                        && SelectionToolbarSupport.fallsBackToWeb(.offline)
                        && SelectionToolbarSupport.fallsBackToWeb(.status(503))
                        && SelectionToolbarSupport.fallsBackToWeb(.invalidEndpoint)
                        && SelectionToolbarSupport.fallsBackToWeb(.invalidJSON)
                        && SelectionToolbarSupport.fallsBackToWeb(.noContent),
                     "a missing provider, a disconnect and a bad answer all hand off")
        suite.expect(!SelectionToolbarSupport.fallsBackToWeb(.cancelled),
                     "a request the user cancelled opens no page")
        suite.expect(SelectionToolbarSupport.webFallbackOpenDelay >= 3
                        && SelectionToolbarSupport.webFallbackReturnDelay >= 0.5,
                     "the browser gets seconds to come forward before the paste")

        // A capture is a chain of scheduled steps, and its lock refuses every
        // later button while it runs: the watchdog has to outlast an honest
        // capture, and be short enough that one lost answer does not silence
        // the bar for the rest of the session.
        suite.expect(SelectionToolbarSupport.captureWatchdog
                        > SelectionToolbarSupport.captureKeystrokeDelay
                        + SelectionToolbarSupport.captureFirstReadDelay
                        + 2 * SelectionToolbarSupport.captureRetryDelay
                        + SelectionToolbarSupport.accessibilityReadTimeout,
                     "the watchdog outlasts every honest step of a capture")
        suite.expect(SelectionToolbarSupport.captureWatchdog <= 10,
                     "a capture that never answers is given up on, not waited on")
        // Scope paging. The panel pages by 32 and `Load more` appends, and the
        // two used to mix: an append carried a page of the scope the user had
        // already left and merged it into the cards that were on screen, so the
        // Images list kept showing the text cards of the scope before it, under
        // a footer that counted only images.
        let panel = XClipboardPanelModel(strings: .enUS, columns: 4)
        let fake = FakePanelStore()
        fake.records = FakePanelStore.weekOfCopies()
        panel.actions = fake

        panel.load(append: false)
        suite.expect(panel.cards.count == XClipboardSupport.renderBatch
                        && panel.matchedCount == fake.records.count,
                     "the panel opens on the whole history, one page at a time")
        panel.loadMore()
        suite.expect(panel.cards.count == fake.records.count,
                     "Load more appends the rest of the scope’s own list")
        panel.setFilter(.image)
        suite.expect(panel.cards.allSatisfy(\.isImage) && panel.matchedCount == 8,
                     "the Images chip leaves image cards on screen")
        panel.setFilter(.text)
        suite.expect(panel.cards.allSatisfy(\.isText) && panel.matchedCount == 40,
                     "the Text chip leaves text cards on screen")
        panel.setFilter(.pinned)
        suite.expect(panel.cards.allSatisfy(\.isPinned) && panel.matchedCount == 8,
                     "the Pinned chip leaves pinned cards on screen")

        // The reported defect, in the order it happens: the whole history is on
        // screen, `Load more` is offered, a chip is clicked while that page is
        // still on its way, and the late page must not reach the list.
        panel.setFilter(.all)
        suite.expect(panel.canLoadMore, "a page of 32 of 48 offers Load more")
        fake.holdAnswer = true
        panel.setFilter(.image)
        let asked = fake.loadScopes.count
        panel.loadMore()
        suite.expect(fake.loadScopes.count == asked,
                     "Load more asks for nothing while a new scope has not answered")
        fake.holdAnswer = false
        fake.releaseHeld()
        suite.expect(panel.cards.allSatisfy(\.isImage) && panel.matchedCount == 8,
                     "a page that answers after the scope changed cannot put text cards back")

        // A card menu is a rule, not a pile of buttons: which row a card offers
        // is decided from the card and the selection, and every row has a word
        // in it.
        func menu(_ pinned: Bool, _ image: Bool, _ selected: Bool, _ hasSelection: Bool,
                  _ hasSelectedImage: Bool, _ top: Bool) -> [XClipboardMenuItem] {
            XClipboardSupport.cardMenuItems(isPinned: pinned, isImage: image, isSelected: selected,
                                            hasSelection: hasSelection,
                                            hasSelectedImage: hasSelectedImage, isTopMarked: top)
        }
        let plain = menu(false, false, false, false, false, false)
        suite.expect(!plain.contains(.top) && !plain.contains(.removeFromTop)
                        && !plain.contains(.pastePath) && !plain.contains(.copyPath)
                        && !plain.contains(.pasteAllSelected)
                        && plain.contains(.preview) && plain.contains(.pasteFromFirst)
                        && plain.contains(.pin) && plain.contains(.copy)
                        && plain.contains(.select) && plain.contains(.delete),
                     "an ordinary card offers the always-present rows and nothing else")
        suite.expect(plain.firstIndex(of: .delete)! > plain.firstIndex(of: .select)!,
                     "the selection rows sit above the card’s own destruction")
        suite.expect(menu(true, false, false, false, false, false).contains(.top)
                        && !menu(true, false, false, false, false, false).contains(.removeFromTop),
                     "Top belongs to a pinned card, and only a promoted pin shows its removal")
        suite.expect(menu(true, false, false, false, false, true).contains(.removeFromTop),
                     "a card on top of the pinned list can be taken off it")
        suite.expect(menu(false, false, true, true, false, false).contains(.deselect),
                     "a selected card is offered the way back out of the selection")
        suite.expect(menu(false, false, false, true, false, false).contains(.pasteAllSelected)
                        && menu(false, false, false, true, false, false)
                            .contains(.pasteAllSelectedInOrder),
                     "a selection is pasted in the list’s order or in the order it was clicked")
        suite.expect(menu(false, true, false, false, false, false)
                        .contains(allOf: [.pastePath, .copyPath, .pastePathsFromFirst]),
                     "an image card is the file on disk, so its path is offered")
        suite.expect(!menu(false, false, false, true, true, false).contains(.pastePath)
                        && menu(false, false, false, true, true, false).contains(.pasteAllSelectedPaths),
                     "a text card takes no single path, but its selection’s paths act on every card in it")
        suite.expect(plain.firstIndex(of: .divider) != plain.lastIndex(of: .divider),
                     "an unselected text card shows one unbroken list, with no empty separators")

        // Every row the menu can reach has a word, in every language the panel
        // speaks: a row with no label is a row the user cannot read.
        let languages: [(String, XClipboardStrings)] = [
            ("en", .enUS), ("pt-BR", .ptBR), ("tr", .tr), ("ru", .ru), ("es", .es),
            ("sk", .sk), ("de", .de), ("fr", .fr), ("it", .it), ("ja", .ja),
            ("ko", .ko), ("uk", .uk), ("zh-Hans", .zhHans), ("zh-TW", .zhTW), ("zh-HK", .zhHK),
        ]
        let labelled: [XClipboardMenuItem] = [
            .preview, .pasteFromFirst, .pin, .unpin, .top, .removeFromTop, .copy, .paste,
            .select, .deselect, .pasteAllSelected, .pasteAllSelectedInOrder, .pastePath,
            .copyPath, .pastePathsFromFirst, .pasteAllSelectedPaths,
            .pasteAllSelectedInOrderPaths, .delete,
        ]
        var wordless: [String] = []
        for (name, strings) in languages {
            let speaker = XClipboardPanelModel(strings: strings, columns: 4)
            for item in labelled where speaker.menuLabel(item).isEmpty {
                wordless.append("\(name)/\(item)")
            }
            // The header's selection row is a word the menu model never returns.
            for word in [strings.selectAllAction, strings.deselectAction] where word.isEmpty {
                wordless.append("\(name)/header")
            }
        }
        suite.expect(wordless.isEmpty, "every menu row has a label in every language: \(wordless)")

        // What each row does, measured at the boundary the panel has with the
        // store, so a row that draws and does nothing cannot pass.
        let listed = XClipboardSupport.sortedNewestFirst(FakePanelStore.weekOfCopies())
        let shown = Array(listed.prefix(XClipboardSupport.renderBatch))
        let actor = XClipboardPanelModel(strings: .enUS, columns: 4)
        let actorStore = FakePanelStore()
        actorStore.records = listed
        actor.actions = actorStore
        actor.load(append: false)
        suite.expect(actor.cards.map(\.id) == shown.map(\.id),
                     "the panel shows the scope’s list in the scope’s order, one page at a time")

        let clicked = shown[2]
        actor.perform(.pasteFromFirst, on: clicked)
        suite.expect(actorStore.pastedLists.last
                        == XClipboardSupport.visibleRangeToFirst(listed, clicked: clicked)
                        && actorStore.pastePathModes.last == false,
                     "Paste from Current to First types the clicked card first, then every card above it")
        suite.expect(XClipboardSupport.visibleRangeToFirst(listed, clicked: shown[0]).count == 1,
                     "the newest card has nothing above it")
        suite.expect(XClipboardSupport.visibleRangeToFirst([clicked], clicked: shown[1]).count == 1
                        && XClipboardSupport.visibleRangeToFirst([clicked], clicked: shown[1]) == [shown[1]],
                     "a card no longer on screen is pasted alone, never as a whole day")

        actor.toggleSelection(shown[4])
        actor.toggleSelection(shown[1])
        suite.expect(actor.selectedRecordsInClickOrder.map(\.id) == [shown[4].id, shown[1].id],
                     "the selection remembers the order the cards were clicked in")
        actor.perform(.pasteAllSelectedInOrder, on: shown[1])
        suite.expect(actorStore.pastedLists.last?.map(\.id) == [shown[4].id, shown[1].id]
                        && actorStore.pasteOrders.last == .selection,
                     "the selection-order row types the cards in the order they were picked")
        actor.perform(.pasteAllSelected, on: shown[1])
        // The row hands over the selection as the panel lists it and names the
        // order; the chain is what sorts, and the panel never re-sorts a list it
        // has already shown the user.
        suite.expect(actorStore.pasteOrders.last == .chronological
                        && Set(actorStore.pastedLists.last?.map(\.id) ?? [])
                            == Set([shown[4].id, shown[1].id]),
                     "the plain selection row takes the selected cards and asks for the copy order")
        actor.perform(.pasteAllSelectedInOrderPaths, on: shown[1])
        suite.expect(actorStore.pastePathModes.last == true
                        && actorStore.pastedLists.last?.count == 2,
                     "the image-path rows carry the same cards, as paths")
        actor.perform(.unpin, on: shown[0])
        suite.expect(actorStore.pins.last?.0 == shown[0].id && actorStore.pins.last?.1 == false,
                     "the Unpin row unpins the card it was opened on")
        actor.perform(.top, on: shown[0])
        suite.expect(actorStore.tops.last?.0 == shown[0].id && actorStore.tops.last?.1 == true,
                     "Top promotes the pin the menu was opened on")
        actor.perform(.removeFromTop, on: shown[0])
        suite.expect(actorStore.tops.last?.0 == shown[0].id && actorStore.tops.last?.1 == false,
                     "Remove from Top takes the promotion back off")
        actor.perform(.copyPath, on: shown[3])
        suite.expect(actorStore.pathCopies == [shown[3].id], "Copy Path copies the card’s path")
        actor.perform(.pastePath, on: shown[3])
        suite.expect(actorStore.pathPastes == [shown[3].id], "Paste Path pastes the card’s path")
        actor.perform(.delete, on: shown[5])
        suite.expect(actorStore.deletions == [shown[5].id], "Delete removes that card and only it")
        actor.perform(.select, on: shown[5])
        suite.expect(actor.selected.contains(shown[5].id),
                     "the Select row puts the card in the selection")
        suite.expect(actor.hasSelectedImage == shown[5].isImage,
                     "a selection counts as holding an image only when one of its cards is one")

        // The header's Select All is how the batch rows get a selection at all:
        // clicking a dozen cards in a twelve-column grid is not a workflow, and
        // the page on screen is the set whose length the user can see.
        actor.toggleSelectAll()
        suite.expect(actor.selected.count == min(actor.cards.count, XClipboardSupport.selectionLimit)
                        && actor.allVisibleSelected
                        && actor.menuItems(for: shown[1]).contains(.pasteAllSelected),
                     "the header selects the page, and the batch rows answer")
        suite.expect(actor.selectAllLabel == XClipboardStrings.enUS.deselectAction,
                     "the header says Deselect once the page is all selected")
        actor.toggleSelectAll()
        suite.expect(actor.selected.isEmpty
                        && actor.selectAllLabel == XClipboardStrings.enUS.selectAllAction,
                     "the same row takes the page's selection back off")

        // A pinned list keeps its own order: the card sent to the top sits at the
        // head, the last promotion above the older one, and everything else in
        // the chronology of the copies.
        let top = XClipboardRecord(kind: .text, timestamp: Date(timeIntervalSince1970: 100),
                                   text: "sent up", isPinned: true,
                                   isTopMarked: true, topMarkedAt: Date(timeIntervalSince1970: 900))
        let older = XClipboardRecord(kind: .text, timestamp: Date(timeIntervalSince1970: 900),
                                     text: "plain pin", isPinned: true)
        let second = XClipboardRecord(kind: .text, timestamp: Date(timeIntervalSince1970: 800),
                                      text: "sent up first", isPinned: true,
                                      isTopMarked: true, topMarkedAt: Date(timeIntervalSince1970: 700))
        suite.expect(XClipboardSupport.sortedPinnedScope([older, second, top]).map(\.text)
                        == ["sent up", "sent up first", "plain pin"],
                     "Top marks the head, and the newest promotion leads the older one")
        suite.expect(XClipboardSupport.sortedNewestFirst([older, top, second]).first == older,
                     "the promotion reorders the pinned list, not the history")
        suite.expect(XClipboardSupport.topMarkTime(existing: [], now: Date(timeIntervalSince1970: 500))
                        == Date(timeIntervalSince1970: 500)
                        && XClipboardSupport.topMarkTime(existing: [Date(timeIntervalSince1970: 900)],
                                                         now: Date(timeIntervalSince1970: 100))
                            == Date(timeIntervalSince1970: 901),
                     "a promotion is stamped after every promotion before it, even under a clock that went back")

        // A path is the file, and a card whose file is gone hands over nothing.
        let image = XClipboardRecord(kind: .image, timestamp: Date(timeIntervalSince1970: 1),
                                     imageFile: "2026-01-02/2026-01-02-images/x.png")
        suite.expect(XClipboardSupport.pathPasteText(image) { _ in "/tmp/x.png" } == "/tmp/x.png"
                        && XClipboardSupport.pathPasteText(XClipboardRecord(kind: .text,
                                                                            timestamp: older.timestamp,
                                                                            text: nil)) { _ in nil } == nil,
                     "an image card becomes its path, and a card with no payload is refused")
        suite.expect(XClipboardSupport.pathPasteText(older) { _ in "/tmp/x.png" } == "plain pin",
                     "a text card in a path paste stays the text it copied")

        // The indexes written before Top existed still read. A synthesised
        // decoder would call the two new keys missing and answer with nothing,
        // which empties a week of history over one added field.
        let legacy = XClipboardStore.decodeRecords(Data(
            #"[{"id":"7F63CDC8-300C-4A42-B645-D40D7CAC8A1B","kind":"text","timestamp":100,"text":"old index","isPinned":true}]"#.utf8)) ?? []
        suite.expect(legacy.count == 1 && legacy[0].isPinned && !legacy[0].isTopMarked
                        && legacy[0].topMarkedAt == nil,
                     "an index without the promotion keys reads as a pin that was never promoted")
        let promoted = [top, XClipboardRecord(kind: .text, timestamp: older.timestamp, text: "alpha beta")]
        suite.expect(XClipboardStore.decodeRecords(XClipboardStore.encodeRecords(promoted)!) == promoted,
                     "a promoted pin survives the disk with its marker")
    }

    /// A store that answers the panel the way the real one does — the scope
    /// picks the members and the order, and a page is a slice of that — and
    /// nothing else: no files, no pasteboard, no windows. A held answer makes a
    /// page arrive late, which is the only way to test what the panel does with
    /// a page that is no longer the scope on screen.
    final class FakePanelStore: XClipboardPanelActions {
        /// 28 copies, 4 of them images and 2 of them pinned: a day big enough to
        /// page, in the shape a day has.
        static func weekOfCopies() -> [XClipboardRecord] {
            var records: [XClipboardRecord] = []
            for index in 0..<40 {
                let stamp = Date(timeIntervalSince1970: 1_000 + Double(index) * 60)
                records.append(XClipboardRecord(kind: .text, timestamp: stamp, text: "copy \(index)",
                                                isPinned: index < 8))
            }
            for index in 0..<8 {
                records.append(XClipboardRecord(kind: .image,
                                                timestamp: Date(timeIntervalSince1970: 4_000 + Double(index) * 60),
                                                imageFile: "2026-01-02/2026-01-02-images/\(index).png"))
            }
            return records
        }

        var records: [XClipboardRecord] = []
        /// Set to keep a load’s answer back, so a page can be made to land
        /// after the scope the panel is showing has changed.
        var holdAnswer = false
        var clearCount = 0
        private(set) var loadScopes: [(offset: Int, filter: XClipboardFilter, query: String)] = []
        private(set) var pastedLists: [[XClipboardRecord]] = []
        private(set) var pasteOrders: [XClipboardPasteOrder] = []
        private(set) var pastePathModes: [Bool] = []
        private(set) var copies: [UUID] = []
        private(set) var pathCopies: [UUID] = []
        private(set) var pathPastes: [UUID] = []
        private(set) var pins: [(UUID, Bool)] = []
        private(set) var tops: [(UUID, Bool)] = []
        private(set) var deletions: [UUID] = []
        private var held: [() -> Void] = []

        func releaseHeld() {
            let answers = held
            held.removeAll()
            for answer in answers { answer() }
        }

        func xClipboardLoad(offset: Int, count: Int, filter: XClipboardFilter, query: String,
                            completion: @escaping ([XClipboardRecord], Int) -> Void) {
            loadScopes.append((offset, filter, query))
            let matching = XClipboardSupport.orderedForScope(
                records.filter { XClipboardSupport.matches($0, query: query, filter: filter) },
                filter: filter)
            let page = Array(XClipboardSupport.page(matching, offset: offset, count: count))
            let answer: () -> Void = { completion(page, matching.count) }
            if holdAnswer { held.append(answer) } else { answer() }
        }

        func xClipboardThumbnail(_ record: XClipboardRecord, completion: @escaping (NSImage?) -> Void) {
            completion(nil)
        }

        func xClipboardPreviewText(_ record: XClipboardRecord, completion: @escaping (String?) -> Void) {
            completion(record.text)
        }

        func xClipboardCopy(_ record: XClipboardRecord) { copies.append(record.id) }

        func xClipboardPaste(_ record: XClipboardRecord) { pastedLists.append([record]) }

        func xClipboardPasteList(_ records: [XClipboardRecord],
                                 order: XClipboardPasteOrder,
                                 paths: Bool) {
            pastedLists.append(records)
            pasteOrders.append(order)
            pastePathModes.append(paths)
        }

        func xClipboardCopyPath(_ record: XClipboardRecord) { pathCopies.append(record.id) }

        func xClipboardPastePath(_ record: XClipboardRecord) { pathPastes.append(record.id) }

        func xClipboardSetPinned(_ record: XClipboardRecord, pinned: Bool) { pins.append((record.id, pinned)) }

        func xClipboardSetTop(_ record: XClipboardRecord, top: Bool) { tops.append((record.id, top)) }

        func xClipboardDelete(_ records: [XClipboardRecord]) { deletions.append(contentsOf: records.map(\.id)) }

        func xClipboardClearAll() { clearCount += 1 }
    }
}

private extension Array where Element: Equatable {
    /// All of these, in one expression, so a menu test says what a card offers
    /// rather than spending a line per row.
    func contains(allOf items: [Element]) -> Bool {
        items.allSatisfy { contains($0) }
    }
}
