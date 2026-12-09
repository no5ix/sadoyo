// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// A key the clipboard panel routes through its own navigation rules.
enum SuxClipboardKey: Equatable {
    case tab(forward: Bool)
    case arrow(SuxClipboardDirection)
    /// Return (or the keypad's Enter) pressed anywhere in the panel. It is the
    /// search box's keystroke: it confirms the query that was typed there, and
    /// on a chip it presses the chip. It never pastes.
    case searchReturn
    /// Space pressed on a card, or Space pressed on a filter chip.
    case activate
    case escape
}

enum SuxClipboardDirection: Equatable {
    case left, right, up, down
}

/// The caret that moves between the search box, the filter chips, and the
/// result cards.
///
/// This is the panel's Tab-and-arrow walk: Tab goes search → filters → the
/// last card visited (or the newest) → search, Shift+Tab reverses, the arrows
/// move inside one region, Up from the first card row climbs back to the chips
/// it last touched, Space pastes the card under the caret, Return stays the
/// search box's own commit (it presses the chip the caret sits on, and does
/// nothing on a card), and Escape peels off the menu, then the preview, then
/// the search, then the panel. The card caret is kept by identity, so a search,
/// a filter, or `Load more` that removes the card under it lands on its old row
/// when it can and on nothing when it cannot - the behaviour the web document
/// had, stated where it can be tested.
struct SuxClipboardKeyboardRouter {
    /// What the panel must show.
    enum Action: Equatable {
        case none
        case focusSearch
        case focusFilter(Int)
        case focusCard(Int)
        /// The caret left the cards while there were none: results keep focus.
        case focusResults
        case pasteCard(Int)
        case activateFilter(Int)
        /// Clear the search box and the filter it set.
        case clearSearch
        case closePanel
        case dismissMenu
        case dismissPreview
    }

    struct Context {
        var filterCount: Int
        /// The cards the panel drew, newest first: their count is the card
        /// count and their identities are what the caret reconciles against.
        var cardUIDs: [String]
        /// Columns in the grid, for the vertical arrow step.
        var columns: Int

        var cardCount: Int { cardUIDs.count }

        init(filterCount: Int, cardUIDs: [String], columns: Int) {
            self.filterCount = filterCount
            self.cardUIDs = cardUIDs
            self.columns = columns
        }
    }

    private(set) var area: SuxClipboardNavArea = .search
    private(set) var filterIndex = 0
    private(set) var lastFilterIndex = 0
    private(set) var cardIndex = -1
    private(set) var lastCardIndex = -1
    private(set) var cardUID: String?

    /// Called on every opening: the caret goes to the search box, so the first
    /// Tab reaches the newest result and not the card visited last time.
    mutating func reset() {
        area = .search
        filterIndex = 0
        lastFilterIndex = 0
        cardIndex = -1
        lastCardIndex = -1
        cardUID = nil
    }

    /// Re-point the caret at the card it was on after the list changed.
    mutating func reconcile(cardUIDs: [String]) {
        let oldIndex = cardIndex
        var last = cardUID.flatMap { uid in cardUIDs.firstIndex(of: uid) } ?? -1
        if last < 0 { last = Self.clamp(lastCardIndex >= 0 ? lastCardIndex : oldIndex, count: cardUIDs.count) }
        lastCardIndex = last
        cardUID = last >= 0 ? (cardUIDs.indices.contains(last) ? cardUIDs[last] : nil) : nil
        cardIndex = oldIndex < 0 ? -1 : (last >= 0 ? last : -1)
    }

    /// Move the caret for one key, against the cards and chips the panel drew.
    ///
    /// `menuOpen` is the caller's answer about a menu the panel itself draws.
    /// The card menu is an AppKit menu, which owns the keyboard while it is
    /// open, so the native panel never reports one; the rule stays because
    /// Escape must peel a menu before it peels the preview and the search.
    mutating func handle(_ key: SuxClipboardKey,
                         context: Context,
                         menuOpen: Bool = false,
                         previewOpen: Bool = false,
                         searchDraft: String = "") -> Action {
        switch key {
        case .escape:
            return escape(menuOpen: menuOpen, previewOpen: previewOpen, searchDraft: searchDraft)
        case .tab(let forward):
            return moveTab(forward: forward, context: context)
        case .arrow(let direction):
            return arrow(direction, context: context)
        case .searchReturn:
            // Enter is the search box's keystroke, whatever region holds the
            // caret: it confirms the query the user typed and must never paste
            // the card under the caret, because the field keeps the responder
            // while the arrows walk the grid. On a chip Enter presses the chip,
            // where it has no other meaning.
            switch area {
            case .filters:
                guard filterIndex < context.filterCount else { return .none }
                return .activateFilter(filterIndex)
            case .cards, .search:
                return .none
            }
        case .activate:
            switch area {
            case .cards:
                guard cardIndex >= 0, cardIndex < context.cardCount else { return .none }
                return .pasteCard(cardIndex)
            case .filters:
                guard filterIndex < context.filterCount else { return .none }
                return .activateFilter(filterIndex)
            case .search:
                return .none
            }
        }
    }

    private mutating func escape(menuOpen: Bool, previewOpen: Bool, searchDraft: String) -> Action {
        if menuOpen { return .dismissMenu }
        if previewOpen { return .dismissPreview }
        // Escape in the box clears what is typed there; from anywhere else it
        // clears the filter the box set and hands the caret back to it. With
        // nothing to clear, the panel closes.
        if !searchDraft.isEmpty {
            area = .search
            return .clearSearch
        }
        return .closePanel
    }

    private mutating func moveTab(forward: Bool, context: Context) -> Action {
        reconcile(cardUIDs: context.cardUIDs)
        switch area {
        case .search:
            guard forward else { return .none }
            return setFilterFocus(0, context: context)
        case .filters:
            if forward { return focusCard(lastCardIndex >= 0 ? lastCardIndex : 0, context: context) }
            area = .search
            return .focusSearch
        case .cards:
            let next = cardIndex + (forward ? 1 : -1)
            if next < 0 { return setFilterFocus(lastFilterIndex, context: context) }
            if next >= context.cardCount { area = .search; return .focusSearch }
            return focusCard(next, context: context)
        }
    }

    private mutating func arrow(_ direction: SuxClipboardDirection, context: Context) -> Action {
        reconcile(cardUIDs: context.cardUIDs)
        switch area {
        case .search:
            // Only Down leaves the search box; the caret keeps its own arrows.
            guard direction == .down else { return .none }
            return setFilterFocus(0, context: context)
        case .filters:
            switch direction {
            case .left: return setFilterFocus(filterIndex - 1, context: context)
            case .right: return setFilterFocus(filterIndex + 1, context: context)
            case .up:
                area = .search
                return .focusSearch
            case .down:
                return focusCard(lastCardIndex >= 0 ? lastCardIndex : 0, context: context)
            }
        case .cards:
            let columns = max(1, context.columns)
            if direction == .up, cardIndex >= 0, cardIndex < columns {
                return setFilterFocus(lastFilterIndex, context: context)
            }
            let step: Int
            switch direction {
            case .right: step = 1
            case .left: step = -1
            case .down: step = columns
            case .up: step = -columns
            }
            let current = cardIndex >= 0 ? cardIndex : (lastCardIndex >= 0 ? lastCardIndex : 0)
            return focusCard(current + step, context: context)
        }
    }

    @discardableResult
    mutating func setFilterFocus(_ index: Int, context: Context) -> Action {
        guard context.filterCount > 0 else {
            area = .search
            return .focusSearch
        }
        filterIndex = max(0, min(context.filterCount - 1, index))
        lastFilterIndex = filterIndex
        area = .filters
        return .focusFilter(filterIndex)
    }

    @discardableResult
    mutating func focusCard(_ index: Int, context: Context) -> Action {
        area = .cards
        guard context.cardCount > 0 else {
            cardIndex = -1
            lastCardIndex = -1
            cardUID = nil
            return .focusResults
        }
        let next = max(0, min(context.cardCount - 1, index))
        cardIndex = next
        lastCardIndex = next
        cardUID = nil
        return .focusCard(next)
    }

    /// Point the caret at a card the pointer touched, so the arrows carry on
    /// from the card the user last looked at.
    mutating func noteCard(index: Int, uid: String, context: Context) {
        cardIndex = Self.clamp(index, count: context.cardCount)
        lastCardIndex = cardIndex
        cardUID = uid
    }

    private static func clamp(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return -1 }
        guard index >= 0 else { return 0 }
        return min(index, count - 1)
    }
}
