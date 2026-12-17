// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Sadoyo shim for the SDWebImage package. The vendored OpenClip sources decode
// custom action icons and pasted SVG payloads through SDImageSVGCoder; the real
// package (Objective-C + C) is not vendored. This shim keeps the two entry
// points the sources call: SVG decode returns nothing (PNG/JPEG/ICNS icons keep
// working through NSImage), and coder registration is a no-op.
import AppKit

public protocol SDImageCoder: Sendable {}

public final class SDImageSVGCoder: Sendable {
    public static let shared = SDImageSVGCoder()
    public init() {}

    public func decodedImage(with data: Data, options: [AnyHashable: Any]?) -> NSImage? {
        NSImage(data: data)
    }
}

public final class SDImageCodersManager: @unchecked Sendable {
    public static let shared = SDImageCodersManager()
    public init() {}

    public func addCoder(_ coder: SDImageCoder) {}
    public func removeCoder(_ coder: SDImageCoder) {}
}
