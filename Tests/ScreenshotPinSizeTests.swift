// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// A pin opens at the size the capture covered on screen. Only the display it
/// opens on may make it smaller, and the one fit factor keeps the picture's
/// proportions. Sizes are values; no window is created and nothing is shown.
enum ScreenshotPinSizeTests {
    /// A 1512 x 982 point Retina display with the menu bar taken.
    private static let visible = CGRect(x: 0, y: 0, width: 1512, height: 944)

    static func run(_ suite: TestSuite) {
        // The reported bug: a Retina capture pinned as a small square. The
        // capture is 756 x 491 points on screen, and a pin has to be that size,
        // not a fraction of the display.
        let crop = ScreenshotSupport.PinPlacement.initialSize(pixelWidth: 1512, pixelHeight: 982,
                                                             scale: 2, in: visible)
        suite.expectClose(crop.width, 756, "a pinned Retina capture keeps the capture's point width")
        suite.expectClose(crop.height, 491, "a pinned Retina capture keeps the capture's point height")
        suite.expect(crop.width > ScreenshotSupport.PinPlacement.screenMargin * 2,
                     "a pin opens big enough to read, not as a thumbnail")

        // A crop of a third of a Retina display is a third of it as a pin too.
        let small = ScreenshotSupport.PinPlacement.initialSize(pixelWidth: 800, pixelHeight: 500,
                                                             scale: 2, in: visible)
        suite.expectClose(small.width, 400, "a small crop pins at its own width")
        suite.expectClose(small.height, 250, "a small crop pins at its own height")

        // A capture of the whole display: the largest pin the display can show,
        // and the capture's own proportions.
        let whole = ScreenshotSupport.PinPlacement.initialSize(pixelWidth: 3024, pixelHeight: 1964,
                                                             scale: 2, in: visible)
        suite.expect(whole.width <= visible.width && whole.height <= visible.height,
                     "a pin of a whole-display capture stays inside the display it opens on")
        suite.expectClose(Double(whole.height), 896,
                          "the fit uses the space the display leaves, not half of it")
        suite.expectClose(Double(whole.width / whole.height), 3024.0 / 1964.0,
                          "the fit keeps the capture's proportions", tol: 0.01)

        // The old cap was 55% of the display's smaller side. A capture of the
        // whole display has to be well past it, which is what made the pin look
        // like a thumbnail of the screenshot.
        let cap = min(visible.width, visible.height) * 0.55
        suite.expect(whole.width > cap && whole.height > cap,
                     "a pin is not capped at a fraction of the display")

        // A capture smaller than the usable minimum grows on one factor, so its
        // picture is not squashed to fit the minimum.
        let tiny = ScreenshotSupport.PinPlacement.initialSize(pixelWidth: 100, pixelHeight: 40,
                                                            scale: 1, in: visible)
        suite.expectClose(Double(tiny.height), Double(ScreenshotSupport.PinPlacement.minimumSize.height),
                          "a capture thinner than the minimum grows to it")
        suite.expectClose(Double(tiny.width / tiny.height), 100.0 / 40.0,
                          "growing to the minimum keeps the capture's proportions", tol: 0.01)

        // A capture on a display that cannot show it: the display wins, and the
        // picture keeps its proportions.
        let cramped = ScreenshotSupport.PinPlacement.initialSize(pixelWidth: 1000, pixelHeight: 500,
                                                               scale: 1,
                                                               in: CGRect(x: 0, y: 0, width: 200, height: 120))
        suite.expect(cramped.width <= 200 && cramped.height <= 120,
                     "a pin fits a display too small for the capture")
        suite.expectClose(Double(cramped.width / cramped.height), 1000.0 / 500.0,
                          "fitting a small display keeps the capture's proportions", tol: 0.01)

        // A capture whose scale was never read is already in points, and a
        // capture with no pixels still yields a size that can be shown.
        let unscaled = ScreenshotSupport.PinPlacement.initialSize(pixelWidth: 640, pixelHeight: 360,
                                                                scale: 0, in: visible)
        suite.expectClose(unscaled.width, 640, "a capture with no scale pins at its pixel width")
        suite.expectClose(unscaled.height, 360, "a capture with no scale pins at its pixel height")
        for scale in [CGFloat.zero, -1, .nan, .infinity, .greatestFiniteMagnitude] {
            let size = ScreenshotSupport.PinPlacement.initialSize(pixelWidth: 2000, pixelHeight: 1200,
                                                                scale: scale, in: visible)
            suite.expect(size.width.isFinite && size.height.isFinite
                         && size.width >= ScreenshotSupport.PinPlacement.minimumSize.width
                         && size.height >= ScreenshotSupport.PinPlacement.minimumSize.height
                         && size.width <= visible.width && size.height <= visible.height,
                         "an unreadable scale at \(scale) still opens a pin that fits the display")
        }
        let empty = ScreenshotSupport.PinPlacement.initialSize(pixelWidth: 0, pixelHeight: 0,
                                                             scale: 2, in: visible)
        suite.expect(empty.width >= ScreenshotSupport.PinPlacement.minimumSize.width
                     && empty.height >= ScreenshotSupport.PinPlacement.minimumSize.height,
                     "an image with no pixels opens a pin that can be seen and closed")

        // The natural size is the capture in points at its own scale.
        suite.expectClose(ScreenshotSupport.PinPlacement.naturalSize(pixelWidth: 3024, pixelHeight: 1964,
                                                                      scale: 2).width,
                          1512, "a Retina capture's natural width is half its pixels")
        suite.expectClose(ScreenshotSupport.PinPlacement.naturalSize(pixelWidth: 1512, pixelHeight: 982,
                                                                      scale: 1).height,
                          982, "a 1x capture's natural height is its pixels")

        // The window reads this sizing: a fixed fraction of the display is what
        // shrank every pin in the first place.
        let source = (try? String(contentsOfFile: "Sources/Vorssaint/Services/QuickTools/ScreenshotPinController.swift",
                                 encoding: .utf8)) ?? ""
        suite.expect(source.contains("ScreenshotSupport.PinPlacement.initialSize(pixelWidth:"),
                     "the pin window sizes itself from the capture, through the shared fit")
        suite.expect(!source.contains("* 0.55") && !source.contains("min(screen.width, screen.height)"),
                     "the pin window keeps no fraction-of-the-display cap")
    }
}
