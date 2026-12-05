// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics
import ImageIO
import Foundation
import UniformTypeIdentifiers

/// The file-backed store behind X Clipboard History: a metadata JSON plus an
/// image directory, both under the app's own Application Support container in
/// a directory of their own, so this history never shares a file with — or
/// touches — the clipboard history the app already ships.
///
/// Writes go through `PrivateFileStore`, the app's owner-only atomic writer,
/// so a capture can never leave a world-readable clipboard behind and a crash
/// mid-write can never leave a half-written index. Images are kept as PNG with
/// a bounded JPEG thumbnail beside them, exactly as the spoon kept a full
/// image and a 112 px thumb per capture.
final class XClipboardHistoryStore {
    /// The feature's own directory, separate from the existing clipboard
    /// history's `ClipboardHistory.json`.
    static var rootURL: URL? {
        PrivateFileStore.containerURL?.appendingPathComponent("XClipboardHistory", isDirectory: true)
    }

    static var historyURL: URL? { rootURL?.appendingPathComponent("history.json") }
    static var imagesURL: URL? { rootURL?.appendingPathComponent("images", isDirectory: true) }

    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init() { Self.ensureDirectories() }

    @discardableResult
    static func ensureDirectories() -> Bool {
        guard let root = rootURL, let images = imagesURL else { return false }
        return PrivateFileStore.createDirectory(at: root) && PrivateFileStore.createDirectory(at: images)
    }

    // MARK: - Entries

    /// Reads the index. A missing or unreadable file is an empty history, not
    /// an error; a corrupt one is treated the same way, so one bad write can
    /// never make the feature refuse to start.
    func loadEntries() -> [XClipboardHistorySupport.Entry] {
        guard let url = Self.historyURL, let data = try? Data(contentsOf: url),
              let entries = try? decoder.decode([XClipboardHistorySupport.Entry].self, from: data)
        else { return [] }
        return entries
    }

    @discardableResult
    func saveEntries(_ entries: [XClipboardHistorySupport.Entry]) -> Bool {
        guard let url = Self.historyURL else { return false }
        guard let data = try? encoder.encode(entries) else { return false }
        return PrivateFileStore.write(data, to: url)
    }

    // MARK: - Images

    /// Stores one captured image: validates its dimensions against the spoon's
    /// bound, writes the PNG, and writes a bounded thumbnail beside it. Returns
    /// the PNG's file name, or nil when the image was refused or could not be
    /// written.
    func addImage(_ data: Data) -> String? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        // The spoon refused an image past its sanity bound before writing it.
        // The bound is checked on the decoded image's dimensions, which are
        // metadata and cost nothing to read, so an absurd capture is still
        // refused before its pixels are ever written or thumbnailed.
        guard XClipboardHistorySupport.isAcceptableImageSize(width: image.width, height: image.height) else { return nil }

        let fileName = UUID().uuidString
        guard let pngURL = imageURL(fileName: fileName), writePNG(image, to: pngURL) else { return nil }
        if let thumbnailURL = thumbnailURL(fileName: fileName) {
            writeThumbnail(of: image, to: thumbnailURL)
        }
        return fileName
    }

    private func writePNG(_ image: CGImage, to url: URL) -> Bool {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return false }
        CGImageDestinationAddImage(destination, image, nil)
        let ok = CGImageDestinationFinalize(destination)
        // Owner-only, like every other file this feature writes.
        if ok { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path) }
        return ok
    }

    /// The bounded thumbnail: the image drawn into a context no larger than the
    /// spoon's 112 px bound, as JPEG. A failure here is not fatal — the full
    /// image is already stored — so the card simply has no thumbnail.
    private func writeThumbnail(of image: CGImage, to url: URL) {
        let maxSide = XClipboardHistorySupport.thumbnailMaxDimension
        let scale = min(maxSide / CGFloat(image.width), maxSide / CGFloat(image.height), 1)
        let width = max(1, Int((CGFloat(image.width) * scale).rounded()))
        let height = max(1, Int((CGFloat(image.height) * scale).rounded()))
        guard let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let thumbnail = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { return }
        CGImageDestinationAddImage(destination, thumbnail, nil)
        if CGImageDestinationFinalize(destination) {
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        }
    }

    func imageURL(fileName: String) -> URL? {
        Self.imagesURL?.appendingPathComponent(fileName, isDirectory: false)
    }

    func thumbnailURL(fileName: String) -> URL? {
        Self.imagesURL?.appendingPathComponent("thumb-\(fileName)", isDirectory: false)
    }

    /// Loads the thumbnail for a card, falling back to nothing when it is
    /// missing; the card then shows a placeholder rather than re-decoding the
    /// full image.
    func loadThumbnail(fileName: String) -> NSImage? {
        guard let url = thumbnailURL(fileName: fileName), let data = try? Data(contentsOf: url) else { return nil }
        return NSImage(data: data)
    }

    /// Loads the full image for a preview, from the stored PNG.
    func loadImage(fileName: String) -> NSImage? {
        guard let url = imageURL(fileName: fileName) else { return nil }
        return NSImage(contentsOf: url)
    }

    /// The on-disk path of a stored image, for the spoon's "copy path" /
    /// "paste path" actions.
    func imagePath(fileName: String) -> String? {
        imageURL(fileName: fileName)?.path
    }

    /// Removes a stored image and its thumbnail. Called when the entry that
    /// owned them is deleted or swept.
    func removeImage(fileName: String?) {
        guard let fileName, !fileName.isEmpty else { return }
        if let url = imageURL(fileName: fileName) { try? FileManager.default.removeItem(at: url) }
        if let url = thumbnailURL(fileName: fileName) { try? FileManager.default.removeItem(at: url) }
    }
}
