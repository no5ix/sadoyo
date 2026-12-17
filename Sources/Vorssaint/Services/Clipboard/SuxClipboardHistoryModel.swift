// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// One entry of the legacy (sux-mac) clipboard history store.
///
/// The shape is the on-disk shape: the day indexes and the pinned index are
/// read and written verbatim, so the field names, the `type` strings, and the
/// ISO-8601 date strategy stay as the Hammerspoon original wrote them.
struct SuxClipboardHistoryEntry: Codable, Identifiable, Equatable {
    static let textKind = "text"
    static let imageKind = "image"

    var id: String
    var type: String
    var timestamp: Date
    var content: String?
    var imagePath: String?
    var sourceImagePath: String?
    var thumbnailPath: String?
    var sourceID: String?
    var pinnedAt: Date?
    var topMarkedAt: Date?

    var isPinned: Bool { pinnedAt != nil }
    var isImage: Bool { type == Self.imageKind }
    var dateKey: String { Self.dateFormatter.string(from: timestamp) }
    var displayStamp: String { Self.stampFormatter.string(from: timestamp) }

    /// The identity the panel and the selection list use.
    ///
    /// A pinned copy points at the entry it was made from, so the same card
    /// keeps one identity in every scope. Selections, context menus, batch
    /// ranges, and pins all speak this identifier, never a row index.
    var uid: String { sourceID ?? id }

    /// Shared by the store's day folders and the panel's date chips, so a
    /// day's key is the same string in both.
    static let dateFormatter: DateFormatter = {
        let value = DateFormatter()
        value.locale = Locale(identifier: "en_US_POSIX")
        value.timeZone = .current
        value.dateFormat = "yyyy-MM-dd"
        return value
    }()

    static let stampFormatter: DateFormatter = {
        let value = DateFormatter()
        value.locale = Locale(identifier: "en_US_POSIX")
        value.timeZone = .current
        value.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return value
    }()
}

/// Which slice of the history the panel is showing.
enum SuxClipboardHistoryScope: Equatable {
    case all
    case pinned
    case date(String)

    var dateKey: String? {
        guard case .date(let key) = self else { return nil }
        return key
    }
}

/// Content-type filter, kept as the store's own `type` strings.
enum SuxClipboardHistoryKindFilter: Equatable {
    case all
    case text
    case image

    /// The store's `type` value, or nil when every kind passes.
    var kind: String? {
        switch self {
        case .all: return nil
        case .text: return SuxClipboardHistoryEntry.textKind
        case .image: return SuxClipboardHistoryEntry.imageKind
        }
    }
}

/// A date chip in the panel header.
struct SuxClipboardHistoryDateChip: Identifiable, Equatable {
    let key: String
    let label: String
    var id: String { key }
}

/// Which of the three keyboard regions owns the caret: the search box, the
/// filter chips, or the result cards.
enum SuxClipboardNavArea: Equatable {
    case search
    case filters
    case cards
}

/// The panel's list rules: scope, kind, search, paging, and the date chips.
///
/// These were the collection rules the web document asked the host for. They
/// are pure so the exact matching semantics (folded case and diacritics, the
/// stamp and the `[image]`/`[text]` markers inside the searchable text, the
/// pinned-copy precedence at an equal timestamp) stay checkable without a
/// window.
enum SuxClipboardHistoryFilter {
    /// Cards rendered per page, and the step `Load more` adds.
    static let pageSize = 32

    /// Pinned copies first, newest first; a pinned copy outranks the entry it
    /// was made from when both carry the same timestamp.
    static func pinSort(_ lhs: SuxClipboardHistoryEntry, _ rhs: SuxClipboardHistoryEntry) -> Bool {
        switch (lhs.topMarkedAt, rhs.topMarkedAt) {
        case let (left?, right?) where left != right: return left > right
        case (_?, nil): return true
        case (nil, _?): return false
        default: return lhs.timestamp > rhs.timestamp
        }
    }

    static func collections(entries: [SuxClipboardHistoryEntry],
                            pins: [SuxClipboardHistoryEntry],
                            scope: SuxClipboardHistoryScope,
                            kind: SuxClipboardHistoryKindFilter,
                            query: String) -> [SuxClipboardHistoryEntry] {
        let pinnedIDs = Set(pins.compactMap(\.sourceID))
        let all = (pins + entries.filter { !pinnedIDs.contains($0.id) })
            .sorted { $0.timestamp == $1.timestamp ? $0.isPinned && !$1.isPinned : $0.timestamp > $1.timestamp }
        let base: [SuxClipboardHistoryEntry]
        switch scope {
        case .all: base = all
        case .pinned: base = pins.sorted { pinSort($0, $1) }
        case .date(let key): base = entries.filter { $0.dateKey == key }
        }
        let wanted = kind.kind
        let typed = wanted == nil ? base : base.filter { $0.type == wanted }
        guard !query.isEmpty else { return typed }
        return typed.filter { matches(entry: $0, query: query) }
    }

    /// Case- and diacritic-insensitive match against the text, the timestamp,
    /// and the kind marker, exactly as the panel's search box did.
    static func matches(entry: SuxClipboardHistoryEntry, query: String) -> Bool {
        let needle = query.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        let searchable = (entry.content ?? "") + " " + entry.displayStamp
            + " " + (entry.isImage ? "[image]" : "[text]")
        return searchable.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .contains(needle)
    }

    /// The seven most recent days, newest first, with the friendly labels the
    /// header shows. Today is permanent: a panel opened before the first copy
    /// of the day has no other way to switch to today's scope.
    static func dateChips(entries: [SuxClipboardHistoryEntry],
                          now: Date = Date(),
                          calendar: Calendar = .current) -> [SuxClipboardHistoryDateChip] {
        (0..<7).compactMap { offset -> SuxClipboardHistoryDateChip? in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: now) else { return nil }
            let key = SuxClipboardHistoryEntry.dateFormatter.string(from: date)
            if offset != 0 && !entries.contains(where: { $0.dateKey == key }) { return nil }
            let label = offset == 0 ? "Today"
                : offset == 1 ? "Yesterday"
                : String(key.suffix(5)).replacingOccurrences(of: "-", with: ".")
            return SuxClipboardHistoryDateChip(key: key, label: label)
        }
    }

    /// Paging: the cards the panel draws now.
    static func page(of entries: [SuxClipboardHistoryEntry], loadedCount: Int) -> [SuxClipboardHistoryEntry] {
        Array(entries.prefix(max(0, loadedCount)))
    }
}

/// Multi-selection rules: the cap, the toggle, and the order a batch pastes
/// in.
///
/// The cap and both orders are the original's: an unticked card never joins a
/// batch, the 99th selection is refused with a beep, and a batch sent without
/// an explicit order is replayed oldest-first.
enum SuxClipboardHistorySelection {
    static let limit = 99
    static let limitMessage = "You can select up to 99 clipboard items"

    enum Outcome: Equatable {
        case added
        case removed
        case kept
        /// The cap refused the card, so the row's tick must not appear.
        case refused
    }

    static func toggle(_ selection: [String], uid: String) -> (selection: [String], outcome: Outcome) {
        if let index = selection.firstIndex(of: uid) {
            var next = selection
            next.remove(at: index)
            return (next, .removed)
        }
        guard selection.count < limit else { return (selection, .refused) }
        return (selection + [uid], .added)
    }

    static func selected(_ selection: [String], uid: String) -> Bool { selection.contains(uid) }

    /// Position shown on a selected card: 1 for the first card ticked.
    static func order(_ selection: [String], uid: String) -> Int? {
        guard let index = selection.firstIndex(of: uid) else { return nil }
        return index + 1
    }

    /// Selection order keeps the order the cards were ticked in; the default
    /// order is oldest first, with a stable tie-break on identity.
    static func ordered(entries: [SuxClipboardHistoryEntry], selection: [String], selectionOrder: Bool) -> [SuxClipboardHistoryEntry] {
        guard selectionOrder else {
            return entries.sorted {
                if $0.timestamp != $1.timestamp { return $0.timestamp < $1.timestamp }
                return $0.uid < $1.uid
            }
        }
        let byUID = Dictionary(entries.map { ($0.uid, $0) }, uniquingKeysWith: { first, _ in first })
        return selection.compactMap { byUID[$0] }
    }

    /// Kinds present in the selection, for the path-only batch actions that
    /// only make sense when an image was ticked.
    static func selectedKinds(_ selection: Set<String>, entries: [SuxClipboardHistoryEntry]) -> Set<String> {
        Set(entries.filter { selection.contains($0.uid) }.map(\.type))
    }
}

/// Batch plans: which entries a context-menu action resolves to.
///
/// Every batch is all-or-nothing. The original refused a multi-paste when any
/// selected identifier had gone away, and a "paste from current to first"
/// walked the cards the panel actually drew, newest to oldest, reversed into
/// the paste order.
enum SuxClipboardHistoryPastePlan {
    /// Resolve ticked identifiers against the history. A stale identifier
    /// voids the whole batch instead of pasting a silent subset.
    static func resolvedSelection(uids: [String],
                                  entries: [SuxClipboardHistoryEntry],
                                  pins: [SuxClipboardHistoryEntry]) -> [SuxClipboardHistoryEntry]? {
        guard !uids.isEmpty else { return nil }
        var byUID = Dictionary(entries.map { ($0.uid, $0) }, uniquingKeysWith: { first, _ in first })
        for pin in pins { byUID[pin.uid] = pin }
        var seen = Set<String>()
        var result: [SuxClipboardHistoryEntry] = []
        for uid in uids {
            guard seen.insert(uid).inserted else { continue }
            guard let entry = byUID[uid] else { return nil }
            result.append(entry)
        }
        return result.count == seen.count ? result : nil
    }

    /// The cards from the clicked card up to the newest drawn card, returned
    /// in paste order: oldest first.
    static func range(drawn: [SuxClipboardHistoryEntry], startUID: String) -> [SuxClipboardHistoryEntry]? {
        guard let start = drawn.firstIndex(where: { $0.uid == startUID }) else { return nil }
        return Array(drawn[...start].reversed())
    }

    /// A batch of only text has one unambiguous result: the entries in the
    /// requested order joined by newlines, with no trailing newline. The
    /// target must not receive a simulated Return after the final item.
    static func textBatch(_ entries: [SuxClipboardHistoryEntry]) -> String? {
        guard !entries.isEmpty, entries.allSatisfy({ $0.type == SuxClipboardHistoryEntry.textKind && $0.content != nil }) else {
            return nil
        }
        return entries.compactMap(\.content).joined(separator: "\n")
    }
}

/// When the panel may hand a paste to the application it is pasting into, and
/// how long it waits to find out.
///
/// The panel is a non-activating panel of an accessory app, and `showPanel`
/// makes it key, so it can hold the key window while the application behind it
/// stays the active application in the eyes of `NSWorkspace`. The delivery this
/// rule gates is addressed to the target (`ClipboardPasteCommand`, then a
/// Cmd+V posted to the target's pid), so the window server no longer routes it
/// by keyboard focus and Safari's WebKit content no longer has to finish taking
/// focus back before the paste means anything. What is left to wait for is
/// plainer: the target has to be the application the person is in, and the
/// panel has to have left the screen so the paste reads as the panel's answer
/// rather than an event that arrives through it.
///
/// The rule answers "may the paste go now" as data the service polls, so the
/// timing it encodes can be read and tested without a window, a target
/// application, or Accessibility.
enum SuxClipboardPasteHandoff {
    /// Beat given to the panel's own close after the paste may go, before it is
    /// delivered. Shorter than the focus handoff this replaced: an addressed
    /// delivery does not wait on the target's focus handling, and the target is
    /// never activated, so the only thing left to settle is the panel's exit.
    static let settleDelay: TimeInterval = 0.12
    /// How often a waiting handoff is re-checked.
    static let pollInterval: TimeInterval = 0.05
    /// Longest a handoff waits. Past it the paste is delivered anyway: a late
    /// paste beats a paste that never happens, and the panel must not leave the
    /// pasteboard rewritten with nothing typed.
    static let timeout: TimeInterval = 1.2

    enum Step: Equatable {
        /// The target can take the paste: deliver it after `settleDelay`.
        case post
        /// Something is not ready: check again after `pollInterval`.
        case wait
        /// The wait ran out: deliver anyway, after `settleDelay`.
        case postAfterTimeout
    }

    static func step(panelHoldsFocus: Bool, targetIsFrontmost: Bool, elapsed: TimeInterval) -> Step {
        if elapsed >= timeout { return .postAfterTimeout }
        guard targetIsFrontmost, !panelHoldsFocus else { return .wait }
        return .post
    }
}

/// The manual preview the panel opens over its list.
enum SuxClipboardHistoryPreview: Equatable {
    static let maximumPreviewLines = 30
    static let truncationSuffix = "… (preview limited to first 30 lines)"

    case image(path: String)
    case text(String)

    /// Long text is capped: the panel previewed the first 30 lines and said so.
    static func textExcerpt(_ text: String) -> String {
        let lines = text.components(separatedBy: .newlines)
        let excerpt = lines.prefix(maximumPreviewLines).joined(separator: "\n")
        return lines.count > maximumPreviewLines ? excerpt + "\n" + truncationSuffix : excerpt
    }

    /// What the preview shows for an entry, and nil when the payload is gone.
    static func content(for entry: SuxClipboardHistoryEntry, fileExists: (String) -> Bool = {
        FileManager.default.fileExists(atPath: $0)
    }) -> SuxClipboardHistoryPreview? {
        if entry.isImage {
            guard let path = entry.imagePath, fileExists(path) else { return nil }
            return .image(path: path)
        }
        return .text(textExcerpt(entry.content ?? ""))
    }
}
