// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Adapted from "System Data Unpacked" v0.3.7 (MIT License,
// Copyright (c) 2026 Yigit Can Polat); see ThirdPartyNotices.

import Foundation

/// Executes a `SysdataClearReclaimAction`. Every filesystem mutation in the app goes
/// through here.
enum SysdataClearReclaimer {
    /// `preferTrash` moves user-owned paths to the Trash instead of deleting
    /// them, so a Review item can be recovered for 30 days.
    static func perform(_ action: SysdataClearReclaimAction, preferTrash: Bool = false) async throws {
        switch action {
        case .removePaths(let urls):
            try await remove(urls, toTrash: preferTrash)

        case .emptyDirectories(let directories):
            for directory in directories where directory.sysdataClearExists {
                try await remove(directory.sysdataClearChildren(includeHidden: true))
            }

        case .pruneOlderThan(let directory, let days):
            await Task.detached(priority: .utility) {
                prune(directory, olderThanDays: days)
            }.value

        case .command(let executable, let arguments):
            let result = try await SysdataClearShell.run(executable, arguments)
            guard result.succeeded else {
                throw SysdataClearCommandError(command: ([executable] + arguments).joined(separator: " "), result: result)
            }

        case .privilegedScript(let script):
            let result = try await SysdataClearShell.runPrivileged(script)
            guard result.succeeded else {
                throw SysdataClearCommandError(command: script, result: result)
            }

        case .shutdownSimulators:
            _ = try? await SysdataClearShell.run("/usr/bin/xcrun", ["simctl", "shutdown", "all"])

        case .steps(let actions):
            for action in actions {
                try await perform(action, preferTrash: preferTrash)
            }

        case .manual:
            return
        }
    }

    /// Removes each path directly when the current user owns it and falls
    /// back to a single privileged `rm` for the rest.
    private static func remove(_ urls: [URL], toTrash: Bool = false) async throws {
        var needsRoot: [URL] = []
        let fileManager = FileManager.default

        for url in urls where url.sysdataClearExists {
            guard fileManager.isDeletableFile(atPath: url.path) else {
                needsRoot.append(url)
                continue
            }
            // Trashing is a rename on the same volume; it fails for system
            // volumes and some containers, in which case a real delete follows.
            if toTrash, (try? fileManager.trashItem(at: url, resultingItemURL: nil)) != nil {
                continue
            }
            do {
                try fileManager.removeItem(at: url)
            } catch {
                needsRoot.append(url)
            }
        }

        guard !needsRoot.isEmpty else { return }
        let script = "rm -rf " + needsRoot.map { SysdataClearShell.shellQuote($0.path) }.joined(separator: " ")
        let result = try await SysdataClearShell.runPrivileged(script)
        guard result.succeeded else {
            throw SysdataClearCommandError(command: script, result: result)
        }
    }

    /// Deletes files not modified in the last `days` days, then any directories
    /// left empty. Individual failures (files in use) are skipped.
    private static func prune(_ directory: URL, olderThanDays days: Int) {
        let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
        let fileManager = FileManager.default
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .contentModificationDateKey]
        guard let enumerator = fileManager.enumerator(
            at: directory, includingPropertiesForKeys: Array(keys), options: [], errorHandler: { _, _ in true }
        ) else { return }

        var directories: [URL] = []
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: keys) else { continue }
            if values.isRegularFile == true {
                if let modified = values.contentModificationDate, modified < cutoff {
                    try? fileManager.removeItem(at: url)
                }
            } else {
                directories.append(url)
            }
        }
        // Deepest directories first so empty parents can go too.
        for url in directories.sorted(by: { $0.path.count > $1.path.count })
        where url.sysdataClearChildren(includeHidden: true).isEmpty {
            try? fileManager.removeItem(at: url)
        }
    }
}
