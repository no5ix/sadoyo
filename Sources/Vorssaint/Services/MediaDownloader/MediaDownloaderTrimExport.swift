// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

enum MediaDownloaderTrimExportError: LocalizedError {
    case invalidRange
    case processFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidRange:
            return "Choose a longer trim range."
        case .processFailed(let message):
            return message.isEmpty ? "Trim export failed." : message
        }
    }
}

/// The `ffmpeg` trim exporter. Ported from the standalone MediaDownloader app:
/// accurate re-encode (libx264 / aac / yuv420p / faststart), never a
/// keyframe stream copy, so a trim lands where the handles say it does.
actor MediaDownloaderTrimExporter {
    private let fileManager = FileManager.default

    func exportTrim(sourceURL: URL, selection: MediaDownloaderTrimSelection, to outputURL: URL) async throws -> URL {
        guard selection.end - selection.start >= 0.25 else {
            throw MediaDownloaderTrimExportError.invalidRange
        }

        try? fileManager.removeItem(at: outputURL)
        try fileManager.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let arguments = Self.exportArguments(sourceURL: sourceURL, selection: selection, outputURL: outputURL)

        try await runProcess(executable: "/usr/bin/env", arguments: arguments)
        return outputURL
    }

    nonisolated static func exportArguments(sourceURL: URL, selection: MediaDownloaderTrimSelection, outputURL: URL) -> [String] {
        [
            "ffmpeg",
            "-y",
            "-i", sourceURL.path,
            "-ss", formatTime(selection.start),
            "-t", formatTime(selection.end - selection.start),
            "-map", "0:v:0",
            "-map", "0:a?",
            "-c:v", "libx264",
            "-preset", "veryfast",
            "-crf", "18",
            "-pix_fmt", "yuv420p",
            "-c:a", "aac",
            "-b:a", "192k",
            "-movflags", "+faststart",
            outputURL.path
        ]
    }

    func saveURL(for sourceURL: URL, selection: MediaDownloaderTrimSelection) -> URL {
        let folder = sourceURL.deletingLastPathComponent()
        let name = sourceURL.deletingPathExtension().lastPathComponent
        let start = Int(selection.start.rounded())
        let end = Int(selection.end.rounded())
        return folder
            .appendingPathComponent("\(name) trim \(start)-\(end)s")
            .appendingPathExtension("mp4")
    }

    func temporaryURL(for sourceURL: URL) throws -> URL {
        let directory = try MediaDownloaderLayout.trimExportsDirectory()
        return directory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
    }

    private nonisolated static func formatTime(_ seconds: Double) -> String {
        String(format: "%.3f", seconds)
    }

    private func runProcess(executable: String, arguments: [String]) async throws {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            let stdout = Pipe()
            let stderr = Pipe()

            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.environment = MediaDownloaderDependencies.processEnvironment
            process.standardOutput = stdout
            process.standardError = stderr

            process.terminationHandler = { process in
                let errorData = stderr.fileHandleForReading.readDataToEndOfFile()
                let error = String(data: errorData, encoding: .utf8) ?? ""

                if process.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: MediaDownloaderTrimExportError.processFailed(error))
                }
            }

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}

/// The feature's own files under Application Support, in one place so the
/// history, the thumbnails and the trim exports stay together and leave a
/// recognizable folder behind for the uninstaller.
enum MediaDownloaderLayout {
    /// The feature's folder under Application Support, computed without side
    /// effects so the layout is testable before anything is created.
    static func layoutDirectory(fileManager: FileManager = .default) -> URL {
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return support.appendingPathComponent("Sadoyo/MediaDownloader", isDirectory: true)
    }

    static func featureDirectory(fileManager: FileManager = .default) throws -> URL {
        let directory = layoutDirectory(fileManager: fileManager)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func historyURL(fileManager: FileManager = .default) throws -> URL {
        try featureDirectory(fileManager: fileManager).appendingPathComponent("history.json")
    }

    static func thumbnailsDirectory(fileManager: FileManager = .default) throws -> URL {
        let directory = try featureDirectory(fileManager: fileManager)
            .appendingPathComponent("Thumbnails", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func trimExportsDirectory(fileManager: FileManager = .default) throws -> URL {
        let directory = try featureDirectory(fileManager: fileManager)
            .appendingPathComponent("TrimExports", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
