// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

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
    }
}
