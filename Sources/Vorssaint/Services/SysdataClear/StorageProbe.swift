// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Adapted from "System Data Unpacked" v0.3.7 (MIT License,
// Copyright (c) 2026 Yigit Can Polat); see ThirdPartyNotices.

import Foundation

/// One category scanner. Probes run concurrently and must not mutate anything.
protocol SysdataClearStorageProbe: Sendable {
    func probe() async -> [SysdataClearStorageItem]
}

enum SysdataClearProbeSupport {
    /// Builds an item for a directory, or `nil` when it is missing or smaller
    /// than `minimumBytes`.
    static func directoryItem(
        id: String,
        category: SysdataClearStorageCategory,
        name: String,
        detail: String,
        url: URL,
        safety: SysdataClearSafety,
        action: SysdataClearReclaimAction,
        minimumBytes: Int64 = 1
    ) async -> SysdataClearStorageItem? {
        guard url.sysdataClearExists else { return nil }
        let size = await SysdataClearDiskSize.allocated(at: url)
        guard size >= minimumBytes else { return nil }
        return SysdataClearStorageItem(
            id: id,
            category: category,
            name: name,
            detail: detail,
            sizeBytes: size,
            safety: safety,
            action: action,
            revealURL: url
        )
    }

    /// Runs a JSON-producing command and decodes its top-level object.
    static func json(_ executable: String, _ arguments: [String]) async -> [String: Any]? {
        guard let result = try? await SysdataClearShell.run(executable, arguments, mergeStderr: false),
              result.succeeded,
              let data = result.output.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return object
    }

    static let megabyte: Int64 = 1_048_576
}
