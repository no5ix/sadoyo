// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Whether the command line tools the feature shells out to are installed.
struct MediaDownloaderDependencyStatus: Equatable {
    let missingTools: [String]

    var isSatisfied: Bool {
        missingTools.isEmpty
    }
}

/// Finds `ffmpeg` and `yt-dlp` and builds the environment the download and
/// trim processes run in. Ported from the standalone app's DependencyChecker;
/// the install prompt text comes from the feature's localized strings.
enum MediaDownloaderDependencies {
    static var installPrompt: String {
        FeatureStrings.mediaDownloader(L10n.shared.language).installPrompt
    }

    static func check() -> MediaDownloaderDependencyStatus {
        let missing = ["ffmpeg", "yt-dlp"].filter { executablePath(named: $0) == nil }
        return MediaDownloaderDependencyStatus(missingTools: missing)
    }

    static func executablePath(named tool: String) -> String? {
        let fileManager = FileManager.default

        for directory in searchDirectories {
            let path = URL(fileURLWithPath: directory).appendingPathComponent(tool).path
            if fileManager.isExecutableFile(atPath: path) {
                return path
            }
        }

        return nil
    }

    static var processEnvironment: [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = searchDirectories.joined(separator: ":")
        return environment
    }

    private static var searchDirectories: [String] {
        let pathDirectories = (ProcessInfo.processInfo.environment["PATH"] ?? "")
            .split(separator: ":")
            .map(String.init)

        let commonDirectories = [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/opt/local/bin",
            "/usr/bin",
            "/bin"
        ]

        var result: [String] = []
        for directory in pathDirectories + commonDirectories where !directory.isEmpty && !result.contains(directory) {
            result.append(directory)
        }
        return result
    }
}
