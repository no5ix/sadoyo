// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// The X Clipboard History: a clipboard history of its own, beside — and
/// entirely separate from — the clipboard history this app already ships. It
/// keeps the sux-mac spoon's behaviour: capture text and images as they are
/// copied, keep them for a week, browse them by day or by kind, pin the ones
/// worth keeping, promote a pinned one to the top, and paste one item or a
/// whole ordered selection back into the frontmost application.
///
/// Everything here is pure: the entry shape, the duplicate rule, the image
/// payload guard, the retention cutoff, the search, the ordering, and the
/// selection rules. The store and the service build on it; none of it touches
/// the pasteboard, a file, or the UI, so all of it is testable on its own.
enum XClipboardHistorySupport {
    // MARK: - Constants (the spoon's, verbatim)

    /// Entries older than this many calendar days are removed, as the spoon's
    /// `RETENTION_DAYS`.
    static let retentionDays = 7
    /// A copied image larger than this in either dimension is refused, as the
    /// spoon's `MAX_IMAGE_DIMENSION`.
    static let maxImageDimension = 32768
    /// The card thumbnail is bounded to this many points per side, as the
    /// spoon's `THUMBNAIL_MAX_DIMENSION`.
    static let thumbnailMaxDimension: CGFloat = 112
    /// A text card previews at most this many characters, as the spoon's
    /// `TEXT_CARD_PREVIEW_MAX_CHARS`.
    static let textPreviewMaxChars = 350
    /// A preview shows at most this many lines, as `TEXT_PREVIEW_MAX_LINES`.
    static let textPreviewMaxLines = 30
    /// At most this many items may be selected for a batch paste, as the
    /// spoon's cap ("You can select up to 99 clipboard items").
    static let selectionLimit = 99
    /// The card grid renders this many at a time and loads more on demand, as
    /// the spoon's `CLIPBOARD_RENDER_BATCH_SIZE`.
    static let renderBatch = 32
    /// The in-memory capture cache holds this many entries, as the spoon's
    /// `CLIPBOARD_CACHE_SIZE`.
    static let cacheSize = 32

    // MARK: - The entry

    /// One captured clipboard item. Text and images share one shape so a
    /// unified "all" stream can hold both, exactly as the spoon's merged view
    /// does; `kind` says which payload an entry carries.
    struct Entry: Codable, Identifiable, Equatable {
        enum Kind: String, Codable {
            case text
            case image
        }

        /// Stable identity, assigned at capture and never reused, so a pin or a
        /// selection can point at an entry across a store rewrite.
        let id: UUID
        let kind: Kind
        /// The captured text, for `.text`.
        var text: String?
        /// The image file name inside the store's image directory, for `.image`.
        var imageFileName: String?
        let copiedAt: Date
        /// Pinned entries survive the retention sweep and appear in the pinned
        /// scope, as the spoon's pin store does.
        var isPinned: Bool
        /// A pinned entry promoted to the top. `topMarkedAt` is the promotion
        /// stamp that orders promoted entries, as the spoon's `topMarkedAt`.
        var isTop: Bool
        var topMarkedAt: Double?

        var isImage: Bool { kind == .image }

        /// The text shown in a card and searched: the captured text for a text
        /// entry, a stable placeholder for an image, as the spoon searched
        /// images by "[image] plus timestamp".
        var searchableText: String {
            switch kind {
            case .text: return text ?? ""
            case .image: return "[image]"
            }
        }

        /// The card preview: a text entry's text trimmed to the preview length.
        var previewText: String {
            guard kind == .text, let text else { return "" }
            let limit = XClipboardHistorySupport.textPreviewMaxChars
            return text.count > limit ? String(text.prefix(limit)) : text
        }
    }

    // MARK: - The image payload guard

    /// The prefixes the spoon used to recognise a base64 image slipped into a
    /// text flavor: a PNG, a JPEG and a GIF data URL prefix.
    private static let imagePayloadPrefixes = [
        "iVBORw0KGgo",  // base64 PNG
        "/9j/",         // base64 JPEG
        "R0lGOD",       // base64 GIF
    ]

    /// True when a text payload is really an image encoded as text — a data URL
    /// or a bare base64 image. Such a payload is never recorded as text; the
    /// spoon dropped it for exactly this reason.
    static func looksLikeImagePayload(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return false }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("data:image/") { return true }
        return imagePayloadPrefixes.contains { trimmed.hasPrefix($0) }
    }

    /// Whether an image's dimensions are usable: positive, finite, and within
    /// the spoon's bound. An image beyond it is refused rather than decoded.
    static func isAcceptableImageSize(width: Int, height: Int) -> Bool {
        width > 0 && height > 0
            && width <= maxImageDimension && height <= maxImageDimension
    }

    // MARK: - The duplicate rule

    /// The spoon skipped a copy only when it equalled the newest entry, and the
    /// newest was the newer of the two kinds. Re-copying an older item still
    /// appended a fresh record. This is that rule, so the common "copy the same
    /// thing twice" does not clutter the list while a genuinely re-copied older
    /// item is kept.
    static func isDuplicate(of candidate: String, newest: Entry?) -> Bool {
        guard let newest, newest.kind == .text, let newestText = newest.text else { return false }
        return newestText == candidate
    }

    // MARK: - Retention

    /// The calendar-day cutoff the spoon computed: today at noon minus
    /// `retentionDays`, compared as calendar dates so the seven-day window is
    /// exact across daylight-saving boundaries.
    static func retentionCutoff(today: Date = Date(),
                                calendar: Calendar = .current) -> Date {
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: today) ?? today
        return calendar.date(byAdding: .day, value: -retentionDays, to: noon) ?? today
    }

    /// Whether an entry is old enough to sweep. Pinned entries never expire,
    /// exactly as the spoon's pin store sat outside the daily directories.
    static func isExpired(_ entry: Entry, cutoff: Date) -> Bool {
        guard !entry.isPinned else { return false }
        return entry.copiedAt < cutoff
    }

    // MARK: - Search

    /// The spoon's search was a case-insensitive plain substring over the full
    /// text and the formatted timestamp. This is that, with the timestamp
    /// rendered by the caller so the format matches the card.
    static func matches(_ entry: Entry, query: String, timestampString: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        let needle = trimmed.lowercased()
        return entry.searchableText.lowercased().contains(needle)
            || timestampString.lowercased().contains(needle)
    }

    // MARK: - Ordering

    /// The unified ordering: promoted (top-marked) entries lead, ordered by
    /// their promotion stamp with the most recently promoted first; everything
    /// else follows newest-first. This is the spoon's "top tier leads, the rest
    /// by time" merged stream.
    static func sorted(_ entries: [Entry]) -> [Entry] {
        entries.sorted { lhs, rhs in
            if lhs.isTop != rhs.isTop { return lhs.isTop }
            if lhs.isTop, let a = lhs.topMarkedAt, let b = rhs.topMarkedAt, a != b {
                return a > b
            }
            if lhs.copiedAt != rhs.copiedAt { return lhs.copiedAt > rhs.copiedAt }
            // A stable tiebreak so equal timestamps keep a fixed order.
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    // MARK: - The date scopes

    /// The day chips the spoon showed: a pinned scope, "all", then today and
    /// the six days before it that have entries. This returns the seven day
    /// keys (today back six), newest first; the caller hides an empty day.
    static func recentDayKeys(today: Date = Date(),
                              calendar: Calendar = .current,
                              count: Int = retentionDays) -> [String] {
        (0..<count).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return dayKey(day, calendar: calendar)
        }
    }

    /// The `yyyy-MM-dd` calendar key the spoon used to partition its directories
    /// and its chips.
    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d",
                      components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }

    /// Whether an entry falls on a given day key, in the given calendar.
    static func isOnDay(_ entry: Entry, dayKey: String, calendar: Calendar = .current) -> Bool {
        Self.dayKey(entry.copiedAt, calendar: calendar) == dayKey
    }

    // MARK: - Selection

    /// Whether one more item may join the selection without passing the spoon's
    /// cap.
    static func canAddToSelection(currentCount: Int) -> Bool {
        currentCount < selectionLimit
    }

    // MARK: - The sequential paste plan

    /// The batch paste walks the selection one item at a time. This returns the
    /// entries in the order they should be pasted: either the list order
    /// (chronological) or the order the user picked them, as the spoon offered
    /// both.
    static func pasteOrder(_ entries: [Entry], bySelectionOrder order: [UUID]) -> [Entry] {
        guard !order.isEmpty else { return entries }
        let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        return order.compactMap { byID[$0] }
    }
}
