// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

struct TalkifyTranscriptCardView: View {
    let url: URL
    let text: String
    let wordCount: Int
    let duration: TimeInterval
    let remaining: Double
    let isHovered: Bool
    var palette: TalkifyHUDPalette = .graphite
    var onEvent: (TalkifyTranscriptDragView.Event) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "doc.text")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(palette.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(url.lastPathComponent)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(isHovered ? "Click to copy · Drag to save" : "\(wordCount) words · \(Int(duration)) sec")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: isHovered ? "hand.point.up.left.fill" : "arrow.up.forward")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentColor.opacity(0.75))
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(palette.accentColor.opacity(isHovered ? 0.18 : 0.10), in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                TalkifyTranscriptDragView(url: url, text: text, onEvent: onEvent)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            GeometryReader { proxy in
                Capsule()
                    .fill(palette.accentColor.opacity(0.45))
                    .frame(width: proxy.size.width * remaining)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 2)
            .padding(.top, 5)
            .opacity(remaining > 0 ? 1 : 0)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .foregroundStyle(.white)
    }
}

struct TalkifyTranscriptDragView: NSViewRepresentable {
    enum Event {
        case hover(Bool)
        case clicked
        case dragBegan
        case dragEnded(handled: Bool)
    }

    let url: URL
    let text: String
    var onEvent: (Event) -> Void

    func makeNSView(context: Context) -> TalkifyTranscriptDragSourceView {
        TalkifyTranscriptDragSourceView()
    }

    func updateNSView(_ view: TalkifyTranscriptDragSourceView, context: Context) {
        view.url = url
        view.text = text
        view.onEvent = onEvent
    }
}

final class TalkifyTranscriptDragSourceView: NSView, NSDraggingSource {
    private static let dragSlack: CGFloat = 4
    var url: URL?
    var text = ""
    var onEvent: ((TalkifyTranscriptDragView.Event) -> Void)?
    private var trackingArea: NSTrackingArea?
    private var pressOrigin: CGPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) { onEvent?(.hover(true)) }
    override func mouseExited(with event: NSEvent) { onEvent?(.hover(false)) }
    override func mouseDown(with event: NSEvent) { pressOrigin = event.locationInWindow }

    override func mouseUp(with event: NSEvent) {
        guard pressOrigin != nil else { return }
        pressOrigin = nil
        onEvent?(.clicked)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let url, let origin = pressOrigin else { return }
        let distance = hypot(event.locationInWindow.x - origin.x, event.locationInWindow.y - origin.y)
        guard distance > Self.dragSlack else { return }
        pressOrigin = nil

        let itemContents = NSPasteboardItem()
        itemContents.setString(url.absoluteString, forType: .fileURL)
        itemContents.setString(text, forType: .string)
        let item = NSDraggingItem(pasteboardWriter: itemContents)
        let image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil)
        let size = image?.size ?? bounds.size
        item.setDraggingFrame(
            CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                   width: size.width, height: size.height),
            contents: image ?? NSImage(size: size)
        )
        onEvent?(.dragBegan)
        _ = beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        onEvent?(.dragEnded(handled: operation != []))
    }
}
