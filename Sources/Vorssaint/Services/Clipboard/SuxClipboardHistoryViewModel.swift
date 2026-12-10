// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Combine
import Foundation

/// A chip in the panel header: a scope chip, a date chip, or a kind chip.
struct SuxClipboardHistoryChip: Identifiable, Equatable {
    enum Target: Equatable {
        case scope(SuxClipboardHistoryScope)
        case kind(SuxClipboardHistoryKindFilter)
    }

    let id: String
    let label: String
    let target: Target

    static func chips(dates: [SuxClipboardHistoryDateChip]) -> [SuxClipboardHistoryChip] {
        var chips: [SuxClipboardHistoryChip] = [
            SuxClipboardHistoryChip(id: "scope:pinned", label: "📍", target: .scope(.pinned)),
            SuxClipboardHistoryChip(id: "scope:all", label: "All", target: .scope(.all)),
        ]
        chips += dates.map { SuxClipboardHistoryChip(id: "scope:\($0.key)", label: $0.label, target: .scope(.date($0.key))) }
        chips += [
            SuxClipboardHistoryChip(id: "kind:text", label: "Text", target: .kind(.text)),
            SuxClipboardHistoryChip(id: "kind:image", label: "Images", target: .kind(.image)),
        ]
        return chips
    }

    /// Scope chips read as pressed for the scope in force; kind chips toggle
    /// their own kind off when pressed again, as the panel's chips did.
    func isPressed(scope: SuxClipboardHistoryScope, kind: SuxClipboardHistoryKindFilter) -> Bool {
        switch target {
        case .scope(let wanted): return wanted == scope
        case .kind(let wanted): return wanted == kind
        }
    }
}

/// What the panel asks the service to do. Presentation never touches the
/// pasteboard, the store, or Accessibility itself.
enum SuxClipboardHistoryCommand: Equatable {
    case paste(entries: [SuxClipboardHistoryEntry], selectionOrder: Bool, pathsOnly: Bool)
    case pasteRange(entries: [SuxClipboardHistoryEntry], pathsOnly: Bool)
    case copy(SuxClipboardHistoryEntry)
    case togglePin(SuxClipboardHistoryEntry)
    case markTop(SuxClipboardHistoryEntry, marked: Bool)
    case copyPath(SuxClipboardHistoryEntry)
    case pastePath(SuxClipboardHistoryEntry)
    case clearAll
    case close
    case restart
}

protocol SuxClipboardHistoryActions: AnyObject {
    func suxClipboardHistory(_ model: SuxClipboardHistoryViewModel, didSend command: SuxClipboardHistoryCommand)
}

/// The panel's presentation state, and the only thing its SwiftUI view reads.
///
/// The service owns the store, the pasteboard, and the window; this owns what
/// is on screen: the scope, the kind filter, the search, the page, the
/// selection, the keyboard caret, the manual preview, and the notices. It
/// decides what a click or a key means and hands the work to the service, so
/// the rules stay testable without a window, a pasteboard, or Accessibility.
/// Main thread only, like the panel it drives.
final class SuxClipboardHistoryViewModel: ObservableObject {
    static let gridMinimumCardWidth: CGFloat = 230
    static let gridSpacing: CGFloat = 12

    /// Cards the panel draws, in newest-first order.
    @Published private(set) var drawn: [SuxClipboardHistoryEntry] = []
    @Published private(set) var chips: [SuxClipboardHistoryChip]
    @Published private(set) var matchingCount = 0
    @Published private(set) var showsLoadMore = false
    @Published private(set) var selection: [String] = []
    @Published private(set) var scope: SuxClipboardHistoryScope = .all
    @Published private(set) var kind: SuxClipboardHistoryKindFilter = .all
    @Published private(set) var cursorIndex = -1
    @Published private(set) var area: SuxClipboardNavArea = .search
    /// Index of the chip the keyboard caret is on, nil when no chip has it.
    @Published private(set) var focusedChip: Int?
    /// Bumped to put the caret in the search box.
    @Published private(set) var focusSearchToken = 0
    /// Bumped to put the list back at its top.
    @Published private(set) var scrollResetToken = 0
    /// Bumped on every opening, so the view can arm its entry animation.
    @Published private(set) var openToken = 0
    @Published var searchDraft = ""
    @Published private(set) var query = ""
    @Published var preview: SuxClipboardHistoryPreview?
    @Published var notice: String?
    @Published var confirmsClearAll = false
    /// The panel's leave animation: the shell fades out before the window is
    /// ordered out.
    @Published private(set) var isLeaving = false
    /// Measured grid width, so the vertical arrow step matches the columns the
    /// grid really drew.
    @Published private var gridWidth: CGFloat = 0

    weak var actions: SuxClipboardHistoryActions?
    /// The panel beeps where the original did: a refused selection, a batch
    /// that resolved to nothing. Injected so this stays free of AppKit.
    var beep: () -> Void = {}
    /// File existence for the manual preview, injected for the same reason.
    var fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }

    private var router = SuxClipboardKeyboardRouter()
    private var entries: [SuxClipboardHistoryEntry] = []
    private var pins: [SuxClipboardHistoryEntry] = []
    private var visible: [SuxClipboardHistoryEntry] = []
    private var loadedCount = SuxClipboardHistoryFilter.pageSize
    private var noticeGeneration = 0

    init() {
        chips = SuxClipboardHistoryChip.chips(dates: [])
    }

    // MARK: - Data

    /// A snapshot of the store. The service calls this on the main thread
    /// whenever the history, the pins, or the panel's paging changed.
    func replaceData(entries: [SuxClipboardHistoryEntry], pins: [SuxClipboardHistoryEntry]) {
        self.entries = entries
        self.pins = pins
        rebuild(keepCaret: true)
    }

    /// Every entry the panel can name, by the identity it shows.
    private var byUID: [String: SuxClipboardHistoryEntry] {
        var result = Dictionary(entries.map { ($0.uid, $0) }, uniquingKeysWith: { first, _ in first })
        for pin in pins { result[pin.uid] = pin }
        return result
    }

    var hasSelectedImage: Bool {
        SuxClipboardHistorySelection.selectedKinds(Set(selection), entries: Array(byUID.values))
            .contains(SuxClipboardHistoryEntry.imageKind)
    }

    /// True while a batch is live: at least one card is ticked.
    ///
    /// The panel has two modes, and this is the line between them. With nothing
    /// ticked, a click on a card's body is the paste. Once one card is ticked,
    /// a click on any card's body ticks that card too, so a batch is assembled
    /// by clicking cards, and a card can never be pasted into the application by
    /// accident. Clearing the last tick returns the bodies to pasting, and
    /// `present` and `resetForClose` clear the batch for the next opening.
    var isBatchActive: Bool { !selection.isEmpty }

    func selectionOrder(for uid: String) -> Int? {
        SuxClipboardHistorySelection.order(selection, uid: uid)
    }

    func isSelected(_ uid: String) -> Bool {
        SuxClipboardHistorySelection.selected(selection, uid: uid)
    }

    /// A card is pinned when it is a pinned copy, and an ordinary card that a
    /// pinned copy was made from reads as pinned too.
    func isPinned(_ entry: SuxClipboardHistoryEntry) -> Bool {
        entry.isPinned || pins.contains(where: { $0.sourceID == entry.id })
    }

    // MARK: - Opening

    /// Every opening starts the same way: the whole list, no filter, no
    /// selection, the caret in the search box, and the list at its top.
    func present(entries: [SuxClipboardHistoryEntry], pins: [SuxClipboardHistoryEntry]) {
        self.entries = entries
        self.pins = pins
        scope = .all
        kind = .all
        query = ""
        searchDraft = ""
        selection = []
        loadedCount = SuxClipboardHistoryFilter.pageSize
        preview = nil
        notice = nil
        isLeaving = false
        router.reset()
        focusedChip = nil
        rebuild(keepCaret: false)
        cursorIndex = -1
        area = .search
        openToken += 1
        focusSearchToken += 1
        scrollResetToken += 1
    }

    /// The panel is going away: drop what must not be carried to the next
    /// opening (menu, preview, selection, caret) and arm the leave animation.
    func resetForClose() {
        preview = nil
        notice = nil
        selection = []
        router.reset()
        focusedChip = nil
        cursorIndex = -1
        area = .search
    }

    /// The window turned key: hand the keyboard to the search box.
    func requestSearchFocus() {
        focusSearchToken += 1
    }

    func beginLeave() {
        guard !isLeaving else { return }
        isLeaving = true
    }

    // MARK: - Filters

    func activate(chip index: Int) {
        guard chips.indices.contains(index) else { return }
        switch chips[index].target {
        case .scope(let wanted):
            scope = wanted
        case .kind(let wanted):
            kind = kind == wanted ? .all : wanted
        }
        focusedChip = index
        loadedCount = SuxClipboardHistoryFilter.pageSize
        rebuild(keepCaret: true)
    }

    func setChipFocus(_ index: Int) {
        focusedChip = chips.indices.contains(index) ? index : nil
    }

    func commitSearch() {
        query = searchDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        loadedCount = SuxClipboardHistoryFilter.pageSize
        rebuild(keepCaret: true)
    }

    /// Escape in the box: what is typed there is dropped along with the filter
    /// it set, and the caret stays in the box.
    func clearSearch() {
        searchDraft = ""
        query = ""
        loadedCount = SuxClipboardHistoryFilter.pageSize
        rebuild(keepCaret: true)
    }

    func loadMore() {
        loadedCount += SuxClipboardHistoryFilter.pageSize
        rebuild(keepCaret: true)
    }

    func clearSelection() {
        selection = []
    }

    // MARK: - Selection

    func toggleSelection(_ entry: SuxClipboardHistoryEntry) {
        let outcome = SuxClipboardHistorySelection.toggle(selection, uid: entry.uid)
        switch outcome.outcome {
        case .refused:
            beep()
            showNotice(SuxClipboardHistorySelection.limitMessage)
            return
        case .kept:
            return
        case .added, .removed:
            selection = outcome.selection
        }
    }

    private func showNotice(_ message: String) {
        notice = message
        noticeGeneration += 1
        let generation = noticeGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, self.noticeGeneration == generation else { return }
            self.notice = nil
        }
    }

    // MARK: - Actions

    func paste(_ entry: SuxClipboardHistoryEntry) {
        send(.paste(entries: [entry], selectionOrder: false, pathsOnly: false))
    }

    func pasteSelection(selectionOrder: Bool, pathsOnly: Bool) {
        guard let chosen = SuxClipboardHistoryPastePlan.resolvedSelection(uids: selection,
                                                                         entries: entries,
                                                                         pins: pins) else {
            beep()
            return
        }
        let ordered = SuxClipboardHistorySelection.ordered(entries: chosen,
                                                           selection: selection,
                                                           selectionOrder: selectionOrder)
        send(.paste(entries: ordered, selectionOrder: selectionOrder, pathsOnly: pathsOnly))
    }

    func pasteRange(from entry: SuxClipboardHistoryEntry, pathsOnly: Bool) {
        guard let range = SuxClipboardHistoryPastePlan.range(drawn: drawn, startUID: entry.uid) else {
            beep()
            return
        }
        send(.pasteRange(entries: range, pathsOnly: pathsOnly))
    }

    func copy(_ entry: SuxClipboardHistoryEntry) {
        send(.copy(entry))
    }

    /// The path actions: copy puts the file path on the pasteboard, paste path
    /// sends it to the application the panel opened over.
    func copyPath(_ entry: SuxClipboardHistoryEntry) {
        send(.copyPath(entry))
    }

    func pastePath(_ entry: SuxClipboardHistoryEntry) {
        send(.pastePath(entry))
    }

    func togglePin(_ entry: SuxClipboardHistoryEntry) {
        send(.togglePin(entry))
    }

    func markTop(_ entry: SuxClipboardHistoryEntry, marked: Bool) {
        send(.markTop(entry, marked: marked))
    }

    func requestClearAll() {
        confirmsClearAll = true
    }

    func confirmClearAll() {
        confirmsClearAll = false
        send(.clearAll)
    }

    func close() {
        send(.close)
    }

    func restart() {
        send(.restart)
    }

    func showPreview(for entry: SuxClipboardHistoryEntry) {
        preview = SuxClipboardHistoryPreview.content(for: entry, fileExists: fileExists)
        if preview == nil { beep() }
    }

    func dismissPreview() {
        preview = nil
    }

    private func send(_ command: SuxClipboardHistoryCommand) {
        actions?.suxClipboardHistory(self, didSend: command)
    }

    // MARK: - Keyboard

    var columns: Int {
        guard gridWidth > 0 else { return 1 }
        let slot = Self.gridMinimumCardWidth + Self.gridSpacing
        return max(1, Int((gridWidth + Self.gridSpacing) / slot))
    }

    func noteGridWidth(_ width: CGFloat) {
        guard abs(width - gridWidth) > 0.5 else { return }
        gridWidth = width
    }

    /// Handle one routed key. Returns true when the panel consumed it, so the
    /// caller lets everything else reach the focused control.
    @discardableResult
    func handle(_ key: SuxClipboardKey) -> Bool {
        let context = SuxClipboardKeyboardRouter.Context(filterCount: chips.count,
                                                        cardUIDs: drawn.map(\.uid),
                                                        columns: columns)
        // The card menu is an AppKit menu, so it owns the keyboard while it is
        // open and the panel is never asked about a menu that is up.
        let action = router.handle(key,
                                   context: context,
                                   previewOpen: preview != nil,
                                   searchDraft: searchDraft)
        return apply(action)
    }

    private func apply(_ action: SuxClipboardKeyboardRouter.Action) -> Bool {
        switch action {
        case .none:
            return false
        case .focusSearch:
            area = .search
            cursorIndex = -1
            focusedChip = nil
            focusSearchToken += 1
            return true
        case .focusFilter(let index):
            area = .filters
            cursorIndex = -1
            focusedChip = index
            return true
        case .focusCard(let index):
            area = .cards
            // Only one thing carries the caret at a time: leaving the chips for
            // the grid takes the ring off the chip it last sat on.
            focusedChip = nil
            cursorIndex = index
            return true
        case .focusResults:
            area = .cards
            focusedChip = nil
            cursorIndex = -1
            return true
        case .pasteCard(let index):
            guard drawn.indices.contains(index) else { return true }
            cursorIndex = index
            paste(drawn[index])
            return true
        case .activateFilter(let index):
            activate(chip: index)
            return true
        case .clearSearch:
            clearSearch()
            focusSearchToken += 1
            return true
        case .closePanel:
            close()
            return true
        case .dismissMenu:
            // AppKit closes its own menu; the panel has nothing to take back.
            return true
        case .dismissPreview:
            dismissPreview()
            return true
        }
    }

    /// The pointer put the caret on a card; the arrows carry on from there.
    func noteCardCaret(_ index: Int) {
        guard index >= 0, index < drawn.count else { return }
        router.noteCard(index: index, uid: drawn[index].uid,
                        context: SuxClipboardKeyboardRouter.Context(filterCount: chips.count,
                                                                   cardUIDs: drawn.map(\.uid),
                                                                   columns: columns))
        focusedChip = nil
        cursorIndex = index
    }

    // MARK: - Rebuild

    private func rebuild(keepCaret: Bool) {
        chips = SuxClipboardHistoryChip.chips(dates: SuxClipboardHistoryFilter.dateChips(entries: entries))
        visible = SuxClipboardHistoryFilter.collections(entries: entries,
                                                        pins: pins,
                                                        scope: scope,
                                                        kind: kind,
                                                        query: query)
        drawn = SuxClipboardHistoryFilter.page(of: visible, loadedCount: loadedCount)
        matchingCount = visible.count
        showsLoadMore = visible.count > drawn.count
        let uids = drawn.map(\.uid)
        if keepCaret {
            router.reconcile(cardUIDs: uids)
            if area == .cards { cursorIndex = router.cardIndex }
        }
        // A card can leave the selection when the history is cleared.
        let known = Set(byUID.keys)
        let kept = selection.filter { known.contains($0) }
        if kept.count != selection.count { selection = kept }
    }
}
