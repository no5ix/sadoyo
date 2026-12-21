// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The history row thumbnails. Ported from the standalone MediaDownloader
/// app's ThumbnailGenerator: one JPEG frame per video, at one second in,
/// cached under the feature's Application Support folder.
actor MediaDownloaderThumbnailGenerator {
    private let fileManager = FileManager.default

    func thumbnailPath(for videoURL: URL) async throws -> URL {
        let directory = try MediaDownloaderLayout.thumbnailsDirectory(fileManager: fileManager)
        let outputURL = directory.appendingPathComponent(videoURL.deletingPathExtension().lastPathComponent)
            .appendingPathExtension("jpg")

        if fileManager.fileExists(atPath: outputURL.path) {
            return outputURL
        }

        let asset = AVURLAsset(url: videoURL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 240, height: 160)

        let cgImage = try generator.copyCGImage(at: CMTime(seconds: 1, preferredTimescale: 600), actualTime: nil)
        let data = NSMutableData()

        guard
            let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else {
            return outputURL
        }

        CGImageDestinationAddImage(destination, cgImage, [
            kCGImageDestinationLossyCompressionQuality: 0.78
        ] as CFDictionary)
        CGImageDestinationFinalize(destination)
        try data.write(to: outputURL, options: .atomic)
        return outputURL
    }
}

/// The feature's local history file. Ported from the standalone app's
/// HistoryStore: the same JSON shape, ISO-8601 dates, atomic writes, into
/// the feature's Application Support folder.
struct MediaDownloaderHistoryStore {
    private let fileManager: FileManager

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    func load() -> [MediaDownloaderItem] {
        guard let historyURL = try? MediaDownloaderLayout.historyURL(fileManager: fileManager),
              let data = try? Data(contentsOf: historyURL) else {
            return []
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([MediaDownloaderItem].self, from: data)) ?? []
    }

    func save(_ history: [MediaDownloaderItem]) {
        do {
            let historyURL = try MediaDownloaderLayout.historyURL(fileManager: fileManager)
            try fileManager.createDirectory(
                at: historyURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(history)
            try data.write(to: historyURL, options: .atomic)
        } catch {
            NSLog("Failed to save download history: \(error.localizedDescription)")
        }
    }
}
