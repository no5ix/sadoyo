// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import Foundation

/// What a stored entry holds. Only these two: the spoon's RTF, HTML, file URL
/// and color flavors are deliberately not ported, because a history whose
/// payload can be a file reference pastes a path the user did not copy, and a
/// history of colors has no paste target worth the disk.
enum XClipboardKind: String, Codable {
    case text
    case image
}

/// One clipboard event.
///
/// `id` is a plain UUID assigned at capture and never derived from position,
/// timestamp or payload: it is the identity the panel selects on, the pin links
/// to, and the file name the image is stored under. The spoon identified a
/// record by joining a day key, a file position and a sequence counter, and
/// every pin carried a copy of that join, so a rewritten day index silently
/// detached a pin from the record it came from. One UUID has no such layers.
struct XClipboardRecord: Codable, Identifiable, Equatable {
    let id: UUID
    let kind: XClipboardKind
    let timestamp: Date
    /// Text payload, byte for byte. Not trimmed, not capped.
    var text: String?
    /// Store-root-relative PNG path, e.g. `2026-02-02/2026-02-02-images/<uuid>.png`.
    var imageFile: String?
    var thumbnailFile: String?
    var isPinned: Bool

    init(id: UUID = UUID(),
         kind: XClipboardKind,
         timestamp: Date,
         text: String? = nil,
         imageFile: String? = nil,
         thumbnailFile: String? = nil,
         isPinned: Bool = false) {
        self.id = id
        self.kind = kind
        self.timestamp = timestamp
        self.text = text
        self.imageFile = imageFile
        self.thumbnailFile = thumbnailFile
        self.isPinned = isPinned
    }

    var isText: Bool { kind == .text }
    var isImage: Bool { kind == .image }
}

/// The panel's scope chips.
enum XClipboardFilter: Equatable {
    case all
    case pinned
    case text
    case image
}

/// Where the panel's keyboard focus sits. Tab walks search, filters, list.
enum XClipboardFocusArea: Equatable {
    case search
    case filter(Int)
    case list
}

enum XClipboardGridMove {
    case left, right, up, down
}

/// One step of a paste chain, with the delay that precedes it. Delays are
/// relative to the previous step, which is how the spoon's nested
/// `hs.timer.doAfter` blocks read once the nesting is flattened.
struct XClipboardTimedStep: Equatable {
    let after: TimeInterval
    let step: Step

    enum Step: Equatable {
        /// Bring the app that had focus before the panel opened back to front.
        case activate
        /// Put this entry's payload on the pasteboard.
        case write
        /// Post ⌘V.
        case pasteKey
        /// Write the newline that separates a pasted image from the next entry.
        case separator
        /// Stop taking the pasteboard; the user's next copy is theirs again.
        case resume
        /// Move on to the next queued entry.
        case next
    }
}

/// What stopped a paste, so the page and the banner can say why instead of
/// leaving the shortcut to appear to do nothing.
enum XClipboardPasteBlocker: Equatable {
    case accessibility
    case secureInput
    case unavailable
    case payload
}

/// The whole rulebook of the X clipboard history, with no timers, files,
/// panels, pasteboard or permissions in it. Every decision the feature makes
/// is here so it can be tested without a running app.
enum XClipboardSupport {
    // MARK: - Capture

    /// The pasteboard is polled, not watched: a pasteboard watcher cannot be
    /// told "ignore that write", so the spoon stopped watching around its own
    /// writes and lost the user's real copy in the window. A poll with a
    /// fingerprint of our own `changeCount` needs no such window.
    static let pollInterval: TimeInterval = 0.1
    /// The RAM cache holds the newest entries, text and images combined.
    static let cacheCount = 32
    /// The panel renders this many cards at a time and appends the same
    /// batch on demand, so an afternoon of copying cannot grow the list
    /// without bound.
    static let renderBatch = 32
    /// A selection this large is a mistake, not a plan.
    static let selectionLimit = 99

    // MARK: - Images

    /// Cards show a disk-backed thumbnail, never the full bitmap: a
    /// Retina screenshot left decoded for every visible card is hundreds of
    /// megabytes.
    static let thumbnailPixelSize = 112
    /// Beyond this, the payload is not a screenshot a person copied; it is a
    /// tiled canvas whose decode can exhaust the process.
    static let maxImageDimension = 32768

    // MARK: - Retention

    static let retentionDays = 7
    static let allowedRetentionDays = [1, 3, 7, 14, 30]
    /// The day boundary the cutoff is anchored at. Copies made in the small
    /// hours belong to the day they were copied on, which is what the day
    /// folders, and the chips above the list, show.
    static let cutoffHour = 12

    // MARK: - Panel

    static let panelWidth: CGFloat = 980
    static let panelHeight: CGFloat = 783
    static let gridMinimumCardWidth: CGFloat = 230
    static let cardPreviewMaxCharacters = 350
    /// The Preview action shows this many lines; the full payload stays on disk.
    static let previewMaxLines = 30

    // MARK: - Paste chain

    /// The spoon's measured timings, kept exactly: macOS needs a beat after
    /// the panel goes away before the target app accepts an activation, and
    /// the synthesized ⌘V has to land after that activation, not with it.
    static let activateDelay: TimeInterval = 0.15
    static let pasteKeyDelay: TimeInterval = 0.35
    static let resumeDelay: TimeInterval = 0.6
    static let chainWriteDelay: TimeInterval = 0.15
    static let chainStepDelay: TimeInterval = 0.4
    /// A pasted image leaves the target with the insertion point wherever the
    /// image landed; a newline puts the next entry on its own line.
    static let imageSeparator = "\n"

    // MARK: - Shortcuts

    static let hotkeyID: UInt32 = 300
    /// Control S is the spoon's binding. It is a chord the user can re-record,
    /// because a global hotkey that cannot be changed takes a key from every
    /// other application with no way back.
    static let defaultOpenShortcut = GlobalShortcut(keyCode: Int64(kVK_ANSI_S),
                                                    modifiers: [.control])
    static var openShortcutStorageKey: String { DefaultsKey.xClipboardOpenShortcut }

    // MARK: - Store layout

    static let storeDirectoryName = "x-clipboard-history"
    static let pinnedDirectoryName = "pinned"
    static let pinnedHistoryFileName = "pinned-history.json"
    static let historyFileSuffix = "-history.json"
    static let imagesDirectorySuffix = "-images"
    static let thumbnailsDirectorySuffix = "-thumbnails"

    // MARK: - Enabling

    /// A feature that is off, unavailable on this Mac, or running into a login
    /// session that is not the user's own starts nothing. Availability arrives
    /// as a parameter because the catalog case is not this file's business.
    static func shouldRun(isAvailable: Bool, enabled: Bool, sessionActive: Bool) -> Bool {
        isAvailable && enabled && sessionActive
    }

    static func clampedRetentionDays(_ days: Int) -> Int {
        allowedRetentionDays.contains(days) ? days : retentionDays
    }

    // MARK: - Dates and retention

    /// `YYYY-MM-DD` in the user's calendar. Built from components rather than
    /// a formatter: the string is a file name and a sort key, and a
    /// `DateFormatter` follows the user's locale, which can put a non-breaking
    /// space and era marker into what has to be an ISO-shaped directory.
    static func dateKey(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else {
            return ""
        }
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func isDateKey(_ name: String) -> Bool {
        let parts = name.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2 else {
            return false
        }
        return parts.allSatisfy { group in group.allSatisfy(\.isNumber) }
    }

    /// The newest key that survives. Everything at or before this key is
    /// deleted, which is the spoon's rule.
    ///
    /// The cutoff counts whole calendar days back from today's local noon,
    /// not 86400 seconds: on a DST change a day is 23 or 25 hours, and second
    /// arithmetic moves the boundary key and deletes a day the user can see.
    static func cutoffDateKey(today: Date = Date(),
                              retentionDays: Int = retentionDays,
                              calendar: Calendar = .current) -> String {
        let noon = calendar.date(bySettingHour: cutoffHour, minute: 0, second: 0, of: today) ?? today
        let cutoff = calendar.date(byAdding: .day, value: -clampedRetentionDays(retentionDays), to: noon) ?? noon
        return dateKey(for: cutoff, calendar: calendar)
    }

    /// Day keys at or before the cutoff, compared as strings: both sides are
    /// zero-padded ISO dates, so a string compare is an exact date compare.
    static func expiredDateKeys(keys: [String], cutoff: String) -> [String] {
        keys.filter { isDateKey($0) && $0 <= cutoff }
    }

    /// Directory names that are day folders, newest first.
    static func dayKeys(in names: [String]) -> [String] {
        names.filter(isDateKey).sorted(by: >)
    }

    // MARK: - Paths

    static func storeRoot(in container: URL) -> URL {
        container.appendingPathComponent(storeDirectoryName, isDirectory: true)
    }

    static func historyFileName(dateKey: String) -> String {
        "\(dateKey)\(historyFileSuffix)"
    }

    static func imagesDirectoryName(dateKey: String) -> String {
        "\(dateKey)\(imagesDirectorySuffix)"
    }

    static func thumbnailsDirectoryName(dateKey: String) -> String {
        "\(dateKey)\(thumbnailsDirectorySuffix)"
    }

    /// The stored path is relative to the store root, so one record carries
    /// everything needed to find its file, in one piece, in both the day
    /// folders and the pinned folder.
    static func relativeImagePath(dateKey: String, id: UUID) -> String {
        "\(dateKey)/\(imagesDirectoryName(dateKey: dateKey))/\(id.uuidString).png"
    }

    static func relativeThumbnailPath(dateKey: String, id: UUID) -> String {
        "\(dateKey)/\(thumbnailsDirectoryName(dateKey: dateKey))/\(id.uuidString).jpg"
    }

    static func relativePinnedImagePath(id: UUID) -> String {
        "\(pinnedDirectoryName)/\(pinnedImagesDirectoryName)/\(id.uuidString).png"
    }

    static func relativePinnedThumbnailPath(id: UUID) -> String {
        "\(pinnedDirectoryName)/\(pinnedThumbnailsDirectoryName)/\(id.uuidString).jpg"
    }

    static let pinnedImagesDirectoryName = "pinned-images"
    static let pinnedThumbnailsDirectoryName = "pinned-thumbnails"

    /// The store must never live inside a checkout. The spoon kept its history
    /// under `~/Documents/github/<repo>/clipboard-history`, so every copy
    /// dirtied the worktree, was swept up by a `git add .`, and a retention
    /// sweep could delete files a clone owns. Any ancestor that carries a
    /// `.git` entry is therefore refused, and the feature runs with no store.
    static func isStoreRootAllowed(_ root: URL, gitEntryAt: (URL) -> Bool) -> Bool {
        var directory = root.deletingLastPathComponent()
        while true {
            if gitEntryAt(directory) { return false }
            let parent = directory.deletingLastPathComponent()
            if parent.path == directory.path { return true }
            directory = parent
        }
    }

    // MARK: - Capture rules

    /// Text is stored byte for byte, so the only thing capture may drop is a
    /// copy of exactly what is already the newest text entry: an app that
    /// re-writes the pasteboard, and a ⌘C pressed twice, would otherwise fill
    /// the list with identical cards. Whitespace-only text is content (a
    /// copied indent is a real copy), so an empty string is the sole skip.
    static func shouldCaptureText(_ text: String, newestText: String?) -> Bool {
        if text.isEmpty { return false }
        guard let newestText else { return true }
        return newestText != text
    }

    /// Text that is really an encoded picture. Some apps put image bytes on
    /// the pasteboard as text; recording that as a text entry produces a card
    /// that pastes a wall of base64 into the user's document.
    static func isImagePayload(_ text: String) -> Bool {
        let signatures = ["data:image/", "iVBORw0KGgo", "/9j/", "R0lGOD"]
        return signatures.contains { text.hasPrefix($0) }
    }

    /// A pasted image is written back out as PNG, so an image whose decoded
    /// size is beyond `maxImageDimension` is refused at capture rather than
    /// stored and re-decoded on every view.
    static func isImageSizeAllowed(width: Int, height: Int) -> Bool {
        width > 0 && height > 0 && width <= maxImageDimension && height <= maxImageDimension
    }

    // MARK: - Display

    /// Control characters are dropped, newlines and tabs kept: a card is drawn
    /// as text with the panel's own layout, and a payload carrying a bell, an
    /// escape sequence or a NUL has no meaning on screen and breaks selection
    /// in a text view.
    static func displayText(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { scalar in
            scalar == "\n" || scalar == "\t" || scalar.value >= 0x20
        }))
    }

    /// The card preview: the first 350 graphemes of the payload, with a local
    /// marker when it is longer. Cards show a preview, not the payload: a
    /// copied 2 MB document turned the list into 2 MB of text layout per card.
    static func cardPreview(_ text: String, truncatedSuffix: String) -> String {
        let display = displayText(text)
        guard display.count > cardPreviewMaxCharacters else { return display }
        let prefix = String(display.prefix(cardPreviewMaxCharacters))
        return prefix + truncatedSuffix
    }

    /// The Preview action: the first 30 lines.
    static func previewText(_ text: String, ellipsis: String = "…") -> String {
        let lines = displayText(text).components(separatedBy: "\n")
        guard lines.count > previewMaxLines else { return displayText(text) }
        return lines.prefix(previewMaxLines).joined(separator: "\n") + "\n" + ellipsis
    }

    // MARK: - Search and order

    /// Plain, case-insensitive substring search over the payload plus the
    /// displayed timestamp. No regular expressions: a search box that treats a
    /// copied path's `.` or `+` as syntax answers with nothing while the text
    /// is plainly on screen. Images match on `[image]` and their stamp.
    static func matches(_ record: XClipboardRecord,
                        query: String,
                        filter: XClipboardFilter = .all,
                        calendar: Calendar = .current) -> Bool {
        if !matchesFilter(record, filter: filter) { return false }
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return true }
        return searchableText(record, calendar: calendar)
            .range(of: needle, options: .caseInsensitive) != nil
    }

    static func matchesFilter(_ record: XClipboardRecord, filter: XClipboardFilter) -> Bool {
        switch filter {
        case .all: return true
        case .pinned: return record.isPinned
        case .text: return record.isText
        case .image: return record.isImage
        }
    }

    static func searchableText(_ record: XClipboardRecord,
                              calendar: Calendar = .current) -> String {
        let stamp = timestampText(record.timestamp, calendar: calendar)
        if record.isImage { return "[image] \(stamp)" }
        return "\(record.text ?? "") \(stamp)"
    }

    /// `2026-02-02 14:03:22`. Fixed shape on purpose: it is a searchable key
    /// as well as a label, so it must not change with the user's locale.
    static func timestampText(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day,
              let hour = parts.hour, let minute = parts.minute, let second = parts.second
        else { return "" }
        return String(format: "%04d-%02d-%02d %02d:%02d:%02d", year, month, day, hour, minute, second)
    }

    /// Newest first. A pin takes the position on an exact timestamp tie, so a
    /// pinned event never loses its marker by sorting under its own twin.
    static func sortedNewestFirst(_ records: [XClipboardRecord]) -> [XClipboardRecord] {
        records.sorted { left, right in
            if left.timestamp != right.timestamp { return left.timestamp > right.timestamp }
            if left.isPinned != right.isPinned { return left.isPinned }
            return left.id.uuidString < right.id.uuidString
        }
    }

    /// One list, pins merged in at their own timestamps. A record that is
    /// pinned appears once, as the pinned copy, because both copies carry the
    /// same UUID: the spoon keyed this on a payload hash and a source key, and
    /// a pinned record whose text was edited out of the day file showed twice.
    static func merged(ordinary: [XClipboardRecord], pinned: [XClipboardRecord]) -> [XClipboardRecord] {
        var seen = Set<UUID>()
        var out: [XClipboardRecord] = []
        for record in pinned {
            if seen.insert(record.id).inserted { out.append(record) }
        }
        for record in ordinary where !seen.contains(record.id) {
            out.append(record)
        }
        return sortedNewestFirst(out)
    }

    /// One page of a bounded list.
    static func page<T>(_ items: [T], offset: Int, count: Int = renderBatch) -> ArraySlice<T> {
        let start = max(0, min(offset, items.count))
        return items[start..<min(items.count, start + max(1, count))]
    }

    // MARK: - Panel keyboard

    static func gridColumns(width: CGFloat, minimumCardWidth: CGFloat = gridMinimumCardWidth) -> Int {
        guard width > 0, minimumCardWidth > 0 else { return 1 }
        return max(1, Int((width / minimumCardWidth).rounded()))
    }

    /// Arrow motion over the card grid. Nothing is auto-selected when the
    /// panel opens, so the first arrow lands on the first card.
    static func movedCardIndex(_ index: Int?,
                              count: Int,
                              columns: Int,
                              move: XClipboardGridMove) -> Int? {
        guard count > 0 else { return nil }
        let step: Int
        switch move {
        case .left: step = -1
        case .right: step = 1
        case .up: step = -max(1, columns)
        case .down: step = max(1, columns)
        }
        guard let current = index else { return 0 }
        return max(0, min(count - 1, current + step))
    }

    /// Tab cycles search, the filter chips, then the list.
    static func tabbedFocus(_ focus: XClipboardFocusArea,
                            shift: Bool,
                            filterCount: Int) -> XClipboardFocusArea {
        let chips = max(0, filterCount)
        func forward(_ area: XClipboardFocusArea) -> XClipboardFocusArea {
            switch area {
            case .search: return chips > 0 ? .filter(0) : .list
            case .filter(let index): return index + 1 < chips ? .filter(index + 1) : .list
            case .list: return .search
            }
        }
        func backward(_ area: XClipboardFocusArea) -> XClipboardFocusArea {
            switch area {
            case .search: return .list
            case .filter(0): return .search
            case .filter(let index): return .filter(index - 1)
            case .list: return chips > 0 ? .filter(chips - 1) : .search
            }
        }
        return shift ? backward(focus) : forward(focus)
    }

    /// Escape closes transient surfaces first, then the search, then the panel.
    static func escapeAction(searchText: String, hasOpenMenu: Bool) -> XClipboardEscapeAction {
        if hasOpenMenu { return .closeMenu }
        if !searchText.isEmpty { return .clearSearch }
        return .close
    }

    enum XClipboardEscapeAction {
        case closeMenu
        case clearSearch
        case close
    }

    // MARK: - Paste chain plans

    /// One entry: write, hide, bring the destination forward, paste, resume.
    static func singlePastePlan() -> [XClipboardTimedStep] {
        [
            XClipboardTimedStep(after: activateDelay, step: .activate),
            XClipboardTimedStep(after: pasteKeyDelay, step: .pasteKey),
            XClipboardTimedStep(after: resumeDelay, step: .resume),
        ]
    }

    /// A queue walks entry by entry: activate, then per entry write, ⌘V, and
    /// the next entry. An image gets a separator pass so the entry after it
    /// does not land against the picture.
    static func sequentialPastePlan(kinds: [XClipboardKind]) -> [XClipboardTimedStep] {
        var steps = [XClipboardTimedStep(after: activateDelay, step: .activate)]
        for (offset, kind) in kinds.enumerated() {
            steps.append(XClipboardTimedStep(after: offset == 0 ? pasteKeyDelay : chainStepDelay,
                                             step: .write))
            steps.append(XClipboardTimedStep(after: chainWriteDelay, step: .pasteKey))
            if kind == .image {
                steps.append(XClipboardTimedStep(after: chainStepDelay, step: .separator))
                steps.append(XClipboardTimedStep(after: chainWriteDelay, step: .pasteKey))
            }
        }
        steps.append(XClipboardTimedStep(after: chainStepDelay, step: .resume))
        return steps
    }

    /// The ⌘V key code. Kept here so a test can see the chain types V.
    static var pasteKeyCode: Int64 { Int64(kVK_ANSI_V) }
}
