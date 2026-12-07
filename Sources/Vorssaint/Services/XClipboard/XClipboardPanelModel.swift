// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import Foundation
import SwiftUI

/// Everything the panel can ask for. The service implements it, so the panel
/// keeps no say over storage, the pasteboard or permissions, and what a card
/// does can be tested without a window.
protocol XClipboardPanelActions: AnyObject {
    func xClipboardLoad(offset: Int, count: Int, filter: XClipboardFilter, query: String,
                        completion: @escaping ([XClipboardRecord], Int) -> Void)
    func xClipboardThumbnail(_ record: XClipboardRecord, completion: @escaping (NSImage?) -> Void)
    func xClipboardPreviewText(_ record: XClipboardRecord, completion: @escaping (String?) -> Void)
    func xClipboardCopy(_ record: XClipboardRecord)
    func xClipboardPaste(_ record: XClipboardRecord)
    /// A list of cards pasted as one chain. `order` says whether the list is
    /// typed as given — the range the user is looking at, the order a selection
    /// was clicked in — or sorted oldest copy first. `paths` replaces each image
    /// card with the path of the file the store holds.
    func xClipboardPasteList(_ records: [XClipboardRecord],
                             order: XClipboardPasteOrder,
                             paths: Bool)
    func xClipboardCopyPath(_ record: XClipboardRecord)
    func xClipboardPastePath(_ record: XClipboardRecord)
    func xClipboardSetPinned(_ record: XClipboardRecord, pinned: Bool)
    func xClipboardSetTop(_ record: XClipboardRecord, top: Bool)
    func xClipboardDelete(_ records: [XClipboardRecord])
    func xClipboardClearAll()
}

/// The panel's state: what is typed, which scope is on, which cards are on
/// screen, which one the keys are on, what is selected, and which menu row was
/// chosen on which card.
///
/// Paging is bounded: the list grows by `renderBatch` on demand, so an afternoon
/// of copying cannot grow the view without limit.
///
/// It lives apart from the view and the window on purpose. Every rule the panel
/// has — what a scope shows, what a menu offers, what a row does to the list —
/// runs here against nothing but an `XClipboardPanelActions`, so each one is
/// testable without a screen, a pasteboard, or Accessibility.
final class XClipboardPanelModel: ObservableObject {
    private static let searchSettle: TimeInterval = 0.15

    @Published var query = ""
    @Published var filter: XClipboardFilter = .all
    @Published private(set) var cards: [XClipboardRecord] = []
    @Published private(set) var matchedCount = 0
    @Published var focus: XClipboardFocusArea = .search
    /// Bumped on every open, because a focus that is already `.search` would
    /// announce nothing and the field would stay unfocused.
    @Published var focusRequest = 0
    @Published var focusedIndex: Int?
    /// The selected cards, in the order they were clicked. A selection has an
    /// order because one of the paste commands is defined by it; a set cannot
    /// answer "in the order I picked them".
    @Published private(set) var selected: [UUID] = []
    @Published var previewRecord: XClipboardRecord?
    @Published var previewContent: String?
    @Published var notice: String?
    @Published private(set) var thumbnails: [UUID: NSImage] = [:]
    @Published var strings: XClipboardStrings

    weak var actions: XClipboardPanelActions?
    let columns: Int
    private var visibleLimit = XClipboardSupport.renderBatch
    private var searchWork: DispatchWorkItem?
    /// Which load the list is showing, so a page that arrives after the scope
    /// changed cannot replace what the newer one answered.
    private var loadToken = 0
    /// The scope and search the rendered list came from. An appended batch
    /// belongs to it or it belongs to nothing: a `Load more` that answers after
    /// the scope changed used to merge the new scope's page into the old
    /// scope's cards, so the Images list kept the text cards it was already
    /// showing and reported the image count under them.
    private var loadedFilter: XClipboardFilter?
    private var loadedQuery: String?

    /// True when the list on screen is the list of the scope and search now
    /// chosen, so a page can be added to it.
    private var listIsCurrentScope: Bool {
        loadedFilter == filter && loadedQuery == query
    }

    init(strings: XClipboardStrings, columns: Int) {
        self.strings = strings
        self.columns = max(1, columns)
    }

    /// The scope chips, in the order Tab walks them.
    var chips: [(label: String, filter: XClipboardFilter)] {
        [(strings.pinnedTitle, .pinned), (strings.textEntry, .text), (strings.imageEntry, .image)]
    }

    var filterCount: Int { 3 }

    var canLoadMore: Bool { cards.count < matchedCount }

    var focusedRecord: XClipboardRecord? {
        guard let focusedIndex, focusedIndex >= 0, focusedIndex < cards.count else { return nil }
        return cards[focusedIndex]
    }

    var hasSelection: Bool { !selected.isEmpty }

    /// The selected cards, in the order the list shows them.
    var selectedRecords: [XClipboardRecord] {
        cards.filter { selected.contains($0.id) }
    }

    /// The selected cards, in the order they were clicked. A selection is a list
    /// of ids, so a card whose record is no longer on screen has no record to
    /// type: it drops out, and the chain stays the cards the panel can name.
    var selectedRecordsInClickOrder: [XClipboardRecord] {
        selected.compactMap { id in cards.first(where: { $0.id == id }) }
    }

    private var selectedImages: [XClipboardRecord] {
        selectedRecords.filter(\.isImage)
    }

    var hasSelectedImage: Bool { !selectedImages.isEmpty }

    // MARK: - Opening and closing

    func resetForOpen() {
        query = ""
        filter = .all
        focus = .search
        focusedIndex = nil
        selected.removeAll()
        previewRecord = nil
        previewContent = nil
        notice = nil
        visibleLimit = XClipboardSupport.renderBatch
        loadedFilter = nil
        loadedQuery = nil
    }

    func clearForClose() {
        searchWork?.cancel()
        searchWork = nil
        cards = []
        thumbnails.removeAll()
        selected.removeAll()
        previewRecord = nil
        previewContent = nil
        notice = nil
        matchedCount = 0
        visibleLimit = XClipboardSupport.renderBatch
        loadedFilter = nil
        loadedQuery = nil
        query = ""
        focus = .search
        focusedIndex = nil
    }

    // MARK: - Loading

    func beginSearch() {
        searchWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.load(append: false) }
        searchWork = work
        // One read per pause in typing. Searching a week of copied text on every
        // keystroke reads every day file per character.
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.searchSettle, execute: work)
    }

    func load(append: Bool) {
        guard let actions else {
            cards = []
            matchedCount = 0
            loadedFilter = nil
            loadedQuery = nil
            return
        }
        let scope = (filter: filter, query: query)
        // Appending is only ever an append to the list that is on screen. A
        // scope change that has not answered yet, or a `Load more` that started
        // under a scope the user has since left, replaces the list instead: the
        // page it carries is the new scope's page, and its count is the new
        // scope's count.
        let merging = append && listIsCurrentScope
        if !merging { visibleLimit = XClipboardSupport.renderBatch }
        let token = loadToken + 1
        loadToken = token
        let offset = merging ? cards.count : 0
        actions.xClipboardLoad(offset: offset,
                               count: XClipboardSupport.renderBatch,
                               filter: scope.filter,
                               query: scope.query) { [weak self] page, total in
            guard let self, self.loadToken == token else { return }
            self.loadedFilter = scope.filter
            self.loadedQuery = scope.query
            if merging {
                var merged = self.cards
                let known = Set(merged.map(\.id))
                merged.append(contentsOf: page.filter { !known.contains($0.id) })
                self.cards = merged
            } else {
                self.cards = Array(XClipboardSupport.page(page, offset: 0, count: self.visibleLimit))
                self.focusedIndex = self.focusedIndex
                    .map { min($0, max(0, self.cards.count - 1)) }
            }
            self.matchedCount = total
            self.loadThumbnails()
        }
    }

    func loadMore() {
        // An append extends the list that is on screen, so it is only ever asked
        // for under the scope that list came from. A `Load more` tapped after a
        // scope was chosen belongs to the scope the user left: its offset is a
        // position in a list no longer shown, and appending its page is what
        // filled the Images list with the text cards of the scope before it.
        guard listIsCurrentScope else { return }
        visibleLimit += XClipboardSupport.renderBatch
        load(append: true)
    }

    func setFilter(_ next: XClipboardFilter) {
        filter = next
        focusedIndex = nil
        // A search already scheduled for the scope being left must not answer
        // after this one: it would read the new scope, and it would reset the
        // page the user is scrolling.
        searchWork?.cancel()
        searchWork = nil
        load(append: false)
    }

    func clearSearch() {
        query = ""
        focus = .search
        focusRequest += 1
        load(append: false)
    }

    /// Thumbnails for the visible cards only, and only the ones not decoded yet.
    private func loadThumbnails() {
        guard let actions else { return }
        let visible = Set(cards.map(\.id))
        thumbnails = thumbnails.filter { visible.contains($0.key) }
        for record in cards where record.isImage && thumbnails[record.id] == nil {
            let id = record.id
            actions.xClipboardThumbnail(record) { [weak self] image in
                guard let self, visible.contains(id), let image else { return }
                guard self.cards.contains(where: { $0.id == id }) else { return }
                self.thumbnails[id] = image
            }
        }
    }

    // MARK: - Keys

    func tab(shift: Bool) {
        focus = XClipboardSupport.tabbedFocus(focus, shift: shift, filterCount: filterCount)
        focusRequest += 1
        if focus == .list, focusedIndex == nil {
            focusedIndex = cards.isEmpty ? nil : 0
        }
    }

    func move(_ move: XClipboardGridMove) {
        switch focus {
        case .search:
            // Down from the search box enters the chips. There is no third stop
            // between them, and the list is one more Down away.
            if move == .down, filterCount > 0 { focus = .filter(0) }
        case .filter(let index):
            switch move {
            case .left: focus = .filter(max(0, index - 1))
            case .right: focus = .filter(min(filterCount - 1, index + 1))
            case .up: focus = .search
            case .down:
                focus = .list
                focusedIndex = XClipboardSupport.movedCardIndex(focusedIndex, count: cards.count,
                                                                columns: columns, move: .down)
            }
        case .list:
            focusedIndex = XClipboardSupport.movedCardIndex(focusedIndex, count: cards.count,
                                                            columns: columns, move: move)
        }
    }

    func activateFilter(_ index: Int) {
        guard index >= 0, index < chips.count else { return }
        setFilter(chips[index].filter)
    }

    func activate(_ record: XClipboardRecord) {
        actions?.xClipboardPaste(record)
    }

    func toggleSelection(_ record: XClipboardRecord) {
        if let index = selected.firstIndex(of: record.id) {
            selected.remove(at: index)
        } else if selected.count < XClipboardSupport.selectionLimit {
            selected.append(record.id)
        }
    }

    /// Every card the user is looking at, as one selection.
    ///
    /// This is how a `Paste All Selected` row becomes reachable in a twelve-
    /// column panel: clicking a dozen cards by hand is not a workflow. The
    /// selection is capped, and so this selects the page on screen and never the
    /// whole history — a chain the user cannot see the length of is a chain they
    /// cannot decide to cancel.
    func toggleSelectAll() {
        if allVisibleSelected {
            selected.removeAll()
            return
        }
        selected = Array(cards.prefix(XClipboardSupport.selectionLimit).map(\.id))
    }

    /// True when every card on screen is selected: the state the header's own
    /// row takes back off.
    var allVisibleSelected: Bool {
        !cards.isEmpty && cards.allSatisfy { selected.contains($0.id) }
    }

    /// The header's word for the page's selection: `Select All` while a card is
    /// left out, `Deselect` once the page is all selected.
    var selectAllLabel: String {
        allVisibleSelected ? strings.deselectAction : strings.selectAllAction
    }

    func clearSelection() {
        selected.removeAll()
    }

    func showPreview(_ record: XClipboardRecord) {
        previewRecord = record
        previewContent = nil
        let id = record.id
        actions?.xClipboardPreviewText(record) { [weak self] text in
            guard let self, self.previewRecord?.id == id else { return }
            self.previewContent = text
        }
    }

    // MARK: - Card menu

    /// The rows one card's menu holds: the scope's rules, the card's kind,
    /// whether the card is selected, and what the selection holds.
    func menuItems(for record: XClipboardRecord) -> [XClipboardMenuItem] {
        XClipboardSupport.cardMenuItems(isPinned: record.isPinned,
                                        isImage: record.isImage,
                                        isSelected: selected.contains(record.id),
                                        hasSelection: hasSelection,
                                        hasSelectedImage: hasSelectedImage,
                                        isTopMarked: record.isTopMarked)
    }

    /// The word on one row. Every row of the menu is in this table, so a row
    /// that reaches the screen has a label in every language the panel speaks.
    func menuLabel(_ item: XClipboardMenuItem) -> String {
        switch item {
        case .preview: return strings.previewAction
        case .pasteFromFirst, .pastePathsFromFirst: return strings.pasteFromFirstAction
        case .pin: return strings.pinAction
        case .unpin: return strings.unpinAction
        case .top: return strings.topAction
        case .removeFromTop: return strings.removeFromTopAction
        case .copy: return strings.copyAction
        case .paste: return strings.pasteAction
        case .select: return strings.selectAction
        case .deselect: return strings.deselectAction
        case .pasteAllSelected, .pasteAllSelectedPaths: return strings.pasteAllSelectedAction
        case .pasteAllSelectedInOrder, .pasteAllSelectedInOrderPaths:
            return strings.pasteAllSelectedInOrderAction
        case .pastePath: return strings.pastePathAction
        case .copyPath: return strings.copyPathAction
        case .delete: return strings.deleteAction
        case .divider: return ""
        }
    }

    /// Carries one chosen row out. The menu is a list of rows and this is the
    /// only place their meaning lives, so a row cannot be drawn that does
    /// nothing, and what a row does is testable without a window.
    func perform(_ item: XClipboardMenuItem, on record: XClipboardRecord) {
        switch item {
        case .preview:
            showPreview(record)
        case .pasteFromFirst:
            actions?.xClipboardPasteList(XClipboardSupport.visibleRangeToFirst(cards, clicked: record),
                                          order: .selection, paths: false)
        case .pastePathsFromFirst:
            actions?.xClipboardPasteList(XClipboardSupport.visibleRangeToFirst(cards, clicked: record),
                                          order: .selection, paths: true)
        case .pin:
            actions?.xClipboardSetPinned(record, pinned: true)
        case .unpin:
            actions?.xClipboardSetPinned(record, pinned: false)
        case .top:
            actions?.xClipboardSetTop(record, top: true)
        case .removeFromTop:
            actions?.xClipboardSetTop(record, top: false)
        case .copy:
            actions?.xClipboardCopy(record)
        case .paste:
            actions?.xClipboardPaste(record)
        case .select, .deselect:
            toggleSelection(record)
        case .pasteAllSelected:
            actions?.xClipboardPasteList(selectedRecords, order: .chronological, paths: false)
        case .pasteAllSelectedInOrder:
            actions?.xClipboardPasteList(selectedRecordsInClickOrder, order: .selection, paths: false)
        case .pastePath:
            actions?.xClipboardPastePath(record)
        case .copyPath:
            actions?.xClipboardCopyPath(record)
        case .pasteAllSelectedPaths:
            actions?.xClipboardPasteList(selectedRecords, order: .chronological, paths: true)
        case .pasteAllSelectedInOrderPaths:
            actions?.xClipboardPasteList(selectedRecordsInClickOrder, order: .selection, paths: true)
        case .delete:
            actions?.xClipboardDelete([record])
        case .divider:
            break
        }
    }
}
