// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

// The data of the imported Media Downloader feature, ported from the
// standalone MediaDownloader app (github.com/pixel-point/media-downloader).
// The shapes are the original ones, namespaced for this app's single-target
// compile.

/// One finished download, as kept in the local history file.
struct MediaDownloaderItem: Identifiable, Codable, Hashable {
    let id: UUID
    let sourceURL: String
    let title: String
    let filePath: String
    let thumbnailPath: String?
    let createdAt: Date

    init(
        id: UUID = UUID(),
        sourceURL: String,
        title: String,
        filePath: String,
        thumbnailPath: String?,
        createdAt: Date
    ) {
        self.id = id
        self.sourceURL = sourceURL
        self.title = title
        self.filePath = filePath
        self.thumbnailPath = thumbnailPath
        self.createdAt = createdAt
    }

    var displayName: String {
        if !title.isEmpty {
            return title
        }

        return fileName
    }

    var fileName: String {
        URL(fileURLWithPath: filePath).lastPathComponent
    }

    var sourceName: String {
        guard let host = URLComponents(string: sourceURL)?.host else {
            return "Web"
        }

        let normalizedHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let source = normalizedHost.split(separator: ".").first.map(String.init) ?? normalizedHost

        switch source.lowercased() {
        case "instagram":
            return "Instagram"
        case "youtube", "youtu":
            return "YouTube"
        case "tiktok":
            return "TikTok"
        case "x", "twitter":
            return "X"
        case "vimeo":
            return "Vimeo"
        default:
            return source.prefix(1).uppercased() + source.dropFirst()
        }
    }
}

/// What a successful `yt-dlp` run produced.
struct MediaDownloaderDownload {
    let fileURL: URL
    let title: String
}

/// The downloaded file the trim panel is currently working on.
struct MediaDownloaderTrimSession: Identifiable, Equatable {
    let id = UUID()
    let item: MediaDownloaderItem

    var fileURL: URL {
        URL(fileURLWithPath: item.filePath)
    }
}

/// The chosen start and end of a trim, in seconds.
struct MediaDownloaderTrimSelection: Equatable {
    var start: Double
    var end: Double

    func clamped(to duration: Double) -> MediaDownloaderTrimSelection {
        guard duration > 0 else {
            return MediaDownloaderTrimSelection(start: 0, end: 0)
        }

        let safeStart = min(max(start, 0), duration)
        let safeEnd = min(max(end, safeStart + 0.25), duration)
        return MediaDownloaderTrimSelection(start: safeStart, end: safeEnd)
    }
}

/// A scroll request for the keyboard selection in the history list.
struct MediaDownloaderScrollTarget: Equatable {
    enum Edge {
        case top
        case bottom
    }

    let index: Int
    let edge: Edge
}

/// Keeps the keyboard-selected history row inside the visible window of rows.
struct MediaDownloaderHistoryViewport {
    let visibleRowLimit: Int
    private(set) var visibleStartIndex = 0

    mutating func clamp(itemCount: Int) {
        visibleStartIndex = min(visibleStartIndex, max(itemCount - visibleRowLimit, 0))
    }

    mutating func scrollTarget(for selectedIndex: Int?, itemCount: Int) -> MediaDownloaderScrollTarget? {
        guard let selectedIndex, itemCount > visibleRowLimit else {
            visibleStartIndex = 0
            return nil
        }

        guard selectedIndex >= 0, selectedIndex < itemCount else {
            clamp(itemCount: itemCount)
            return nil
        }

        if selectedIndex < visibleStartIndex {
            visibleStartIndex = selectedIndex
            return MediaDownloaderScrollTarget(index: selectedIndex, edge: .top)
        }

        let visibleEndIndex = visibleStartIndex + visibleRowLimit - 1
        if selectedIndex > visibleEndIndex {
            visibleStartIndex = min(selectedIndex - visibleRowLimit + 1, itemCount - visibleRowLimit)
            return MediaDownloaderScrollTarget(index: selectedIndex, edge: .bottom)
        }

        return nil
    }
}

enum MediaDownloaderURLValidator {
    static func looksLikeWebURL(_ value: String) -> Bool {
        guard let components = URLComponents(string: value.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return false
        }

        guard let scheme = components.scheme?.lowercased(), ["http", "https"].contains(scheme) else {
            return false
        }

        return components.host?.isEmpty == false
    }
}

/// The download window's clipboard write: the file itself, plus its path as
/// plain text. Ported from the standalone app's ClipboardService.
enum MediaDownloaderClipboard {
    static func copyFile(_ url: URL) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([url as NSURL])
        pasteboard.setString(url.path, forType: .string)
    }
}
