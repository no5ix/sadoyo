// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Adapted from "System Data Unpacked" v0.3.7 (MIT License,
// Copyright (c) 2026 Yigit Can Polat); see ThirdPartyNotices.

import Foundation

/// Groups in the menu, in display order.
enum SysdataClearStorageCategory: String, CaseIterable, Identifiable, Sendable {
    case snapshots, simulators, runtimes, xcode, packages, tools, logs, temp, docker
    case vms, trash, backups, shared, android, apps, projects, system, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .snapshots: SysdataClearL("Time Machine snapshots")
        case .simulators: SysdataClearL("Simulator devices")
        case .runtimes: SysdataClearL("Simulator runtimes")
        case .xcode: SysdataClearL("Xcode")
        case .packages: SysdataClearL("Package managers")
        case .tools: SysdataClearL("Developer tool data")
        case .logs: SysdataClearL("Logs & diagnostics")
        case .temp: SysdataClearL("Temporary files")
        case .docker: SysdataClearL("Docker")
        case .vms: SysdataClearL("Virtual machines")
        case .trash: SysdataClearL("Trash")
        case .backups: SysdataClearL("iOS device backups")
        case .shared: SysdataClearL("Shared & other users")
        case .android: SysdataClearL("Android")
        case .apps: SysdataClearL("App data & caches")
        case .projects: SysdataClearL("Project build folders")
        case .system: SysdataClearL("System")
        case .other: SysdataClearL("Other large folders")
        }
    }
}

/// How much thought a deletion needs. Drives the badge and the confirmation copy.
enum SysdataClearSafety: Sendable {
    /// Regenerated automatically by macOS or the owning tool.
    case safe
    /// Deletable, but the user loses something they may want (a device, a login, a download).
    case review
    /// Cannot be removed by this app; instructions are shown instead.
    case manual

    var label: String {
        switch self {
        case .safe: SysdataClearL("Safe")
        case .review: SysdataClearL("Review")
        case .manual: SysdataClearL("Manual")
        }
    }
}

enum SysdataClearReclaimAction: Sendable {
    case removePaths([URL])
    case emptyDirectories([URL])
    case pruneOlderThan(URL, days: Int)
    case command(executable: String, arguments: [String])
    case privilegedScript(String)
    /// Shuts every simulator down, ignoring the result. Files a booted
    /// simulator has mapped cannot be deleted, not even by root.
    case shutdownSimulators
    /// Runs several actions in order, stopping at the first failure.
    indirect case steps([SysdataClearReclaimAction])
    case manual(String)

    var isManual: Bool {
        if case .manual = self { return true }
        return false
    }

    var manualInstructions: String? {
        if case .manual(let text) = self { return text }
        return nil
    }

    /// Filesystem locations this action touches.
    var paths: [URL] {
        switch self {
        case .removePaths(let urls), .emptyDirectories(let urls): urls
        case .pruneOlderThan(let url, _): [url]
        case .steps(let actions): actions.flatMap(\.paths)
        case .command, .privilegedScript, .shutdownSimulators, .manual: []
        }
    }
}

struct SysdataClearStorageItem: Identifiable, Sendable {
    let id: String
    let category: SysdataClearStorageCategory
    let name: String
    let detail: String
    /// `nil` when the size cannot be measured (APFS snapshots).
    let sizeBytes: Int64?
    let safety: SysdataClearSafety
    let action: SysdataClearReclaimAction
    let revealURL: URL?
    /// Locations this item accounts for beyond its action and reveal paths
    /// (for example the second half of the unified log store).
    let alsoClaims: [URL]

    init(
        id: String,
        category: SysdataClearStorageCategory,
        name: String,
        detail: String,
        sizeBytes: Int64?,
        safety: SysdataClearSafety,
        action: SysdataClearReclaimAction,
        revealURL: URL? = nil,
        alsoClaims: [URL] = []
    ) {
        self.id = id
        self.category = category
        self.name = name
        self.detail = detail
        self.sizeBytes = sizeBytes
        self.safety = safety
        self.action = action
        self.revealURL = revealURL
        self.alsoClaims = alsoClaims
    }

    /// Every location this item accounts for, so the catch-all scan can skip it.
    var claimedURLs: [URL] {
        action.paths + (revealURL.map { [$0] } ?? []) + alsoClaims
    }
}

/// Row ordering inside a category. The raw value is persisted.
enum SysdataClearSortOrder: String, CaseIterable, Identifiable, Sendable {
    /// Largest first: what frees the most space sits on top.
    case size
    /// Oldest content first: what has sat untouched the longest comes first.
    case age

    var id: String { rawValue }
}

extension Int64 {
    /// File-style byte count; "0 bytes" rather than "Zero KB".
    var sysdataClearByteString: String {
        formatted(.byteCount(style: .file, spellsOutZero: false))
    }
}
