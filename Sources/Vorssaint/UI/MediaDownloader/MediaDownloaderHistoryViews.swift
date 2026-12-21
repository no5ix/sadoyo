// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The history panel of the download window, ported from the standalone
/// MediaDownloader app's HistoryListView: a keyboard-scrolled list of four
/// visible rows over the local history file.
struct MediaDownloaderHistoryListView: View {
    let items: [MediaDownloaderItem]
    let text: MediaDownloaderFeatureStrings
    let onCopy: (MediaDownloaderItem) -> Void
    let onReveal: (MediaDownloaderItem) -> Void
    let onOpenSource: (MediaDownloaderItem) -> Void
    let onDelete: (MediaDownloaderItem) -> Void
    let onEdit: (MediaDownloaderItem) -> Void
    let selectedIndex: Int?
    let selectedItemID: MediaDownloaderItem.ID?
    let copiedItemID: MediaDownloaderItem.ID?
    let onMarkCopied: (MediaDownloaderItem.ID) -> Void
    let onHoverItem: (MediaDownloaderItem.ID) -> Void
    let suppressHoverHighlight: Bool
    @State private var viewport = MediaDownloaderHistoryViewport(visibleRowLimit: 4)
    private let rowHeight: CGFloat = 74
    private let verticalPadding: CGFloat = 20
    private let visibleRowLimit = 4

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in
                        MediaDownloaderHistoryRowView(
                            item: item,
                            text: text,
                            isKeyboardSelected: selectedItemID == item.id,
                            copySucceeded: copiedItemID == item.id,
                            suppressHoverHighlight: suppressHoverHighlight,
                            onCopy: { onCopy(item) },
                            onMarkCopied: { onMarkCopied(item.id) },
                            onReveal: { onReveal(item) },
                            onOpenSource: { onOpenSource(item) },
                            onDelete: { onDelete(item) },
                            onEdit: { onEdit(item) },
                            onHoverChange: { isHovering in
                                if isHovering {
                                    onHoverItem(item.id)
                                }
                            }
                        )
                        .id(item.id)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .scrollIndicators(.hidden)
            .onChange(of: selectedIndex) { _, index in
                scrollIfNeeded(to: index, proxy: proxy)
            }
            .onChange(of: items.count) { _, _ in
                viewport.clamp(itemCount: items.count)
            }
        }
        .frame(width: 680)
        .frame(height: panelHeight)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(.white.opacity(0.16), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.16), radius: 24, x: 0, y: 14)
    }

    private var panelHeight: CGFloat {
        let visibleCount = min(max(items.count, 1), 4)
        let cappedListAdjustment: CGFloat = items.count > 4 ? 4 : 0
        return CGFloat(visibleCount) * rowHeight + verticalPadding - cappedListAdjustment
    }

    private func scrollIfNeeded(to index: Int?, proxy: ScrollViewProxy) {
        guard let target = viewport.scrollTarget(for: index, itemCount: items.count),
              items.indices.contains(target.index) else {
            return
        }

        let anchorY = target.edge == .top ? rowTopAnchorY : rowBottomAnchorY
        proxy.scrollTo(items[target.index].id, anchor: UnitPoint(x: 0.5, y: anchorY))
    }

    private var rowTopAnchorY: CGFloat {
        10 / rowHeight
    }

    private var rowBottomAnchorY: CGFloat {
        1 - 10 / rowHeight
    }
}

struct MediaDownloaderHistoryRowView: View {
    let item: MediaDownloaderItem
    let text: MediaDownloaderFeatureStrings
    let isKeyboardSelected: Bool
    let copySucceeded: Bool
    let suppressHoverHighlight: Bool
    let onCopy: () -> Void
    let onMarkCopied: () -> Void
    let onReveal: () -> Void
    let onOpenSource: () -> Void
    let onDelete: () -> Void
    let onEdit: () -> Void
    let onHoverChange: (Bool) -> Void
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 14) {
            MediaDownloaderThumbnailView(path: item.thumbnailPath)
                .frame(width: 72, height: 54)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.sourceURL)
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(item.sourceName)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 14)

            HStack(spacing: 4) {
                MediaDownloaderIconButton(systemName: "scissors", help: text.helpEditTrim, action: onEdit)
                MediaDownloaderIconButton(
                    systemName: copySucceeded ? "checkmark" : "doc.on.doc",
                    help: text.helpCopyFile,
                    action: copyFile
                )
                MediaDownloaderMoreButton(
                    text: text,
                    onReveal: onReveal,
                    onOpenSource: onOpenSource,
                    onDelete: onDelete
                )
            }
            .opacity(isKeyboardSelected ? 1 : 0.72)
        }
        .padding(.horizontal, 8)
        .frame(height: 74)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isKeyboardSelected ? Color.primary.opacity(0.055) : Color.clear)
        }
        .contentShape(Rectangle())
        .onHover {
            isHovering = $0
            onHoverChange($0)
        }
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .animation(.easeOut(duration: 0.12), value: isKeyboardSelected)
    }

    private func copyFile() {
        onCopy()
        onMarkCopied()
    }
}

private struct MediaDownloaderMoreButton: View {
    let text: MediaDownloaderFeatureStrings
    let onReveal: () -> Void
    let onOpenSource: () -> Void
    let onDelete: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: showMenu) {
            Image(systemName: "ellipsis")
                .font(.system(size: 14, weight: .medium))
                .frame(width: 30, height: 30)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isHovering ? Color.primary.opacity(0.095) : Color.primary.opacity(0.04))
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(text.helpMore)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.1), value: isHovering)
    }

    private func showMenu() {
        guard let contentView = NSApp.keyWindow?.contentView,
              let window = contentView.window else {
            return
        }

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(actionItem(title: text.menuOpenInFinder, systemImage: "folder", action: onReveal))
        menu.addItem(actionItem(title: text.menuOpenLink, systemImage: "arrow.up.right.square", action: onOpenSource))
        menu.addItem(.separator())
        menu.addItem(actionItem(title: text.menuDelete, systemImage: "trash", action: onDelete))

        let pointInWindow = NSPoint(
            x: NSEvent.mouseLocation.x - window.frame.minX,
            y: NSEvent.mouseLocation.y - window.frame.minY
        )
        let pointInView = contentView.convert(pointInWindow, from: nil)
        menu.popUp(positioning: nil, at: pointInView, in: contentView)
    }

    private func actionItem(title: String, systemImage: String, action: @escaping () -> Void) -> NSMenuItem {
        let target = MediaDownloaderMenuActionTarget(action)
        let item = NSMenuItem(title: title, action: #selector(MediaDownloaderMenuActionTarget.performAction), keyEquivalent: "")
        item.target = target
        item.representedObject = target
        item.image = NSImage(systemSymbolName: systemImage, accessibilityDescription: title)
        return item
    }
}

struct MediaDownloaderIconButton: View {
    let systemName: String
    let help: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 30, height: 30)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isHovering ? Color.primary.opacity(0.095) : Color.primary.opacity(0.04))
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(help)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.1), value: isHovering)
    }
}

struct MediaDownloaderThumbnailView: View {
    let path: String?

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size

            Group {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size.width, height: size.height)
                } else {
                    ZStack {
                        Rectangle()
                            .fill(.quaternary)

                        Image(systemName: "photo")
                            .foregroundStyle(.secondary)
                    }
                    .frame(width: size.width, height: size.height)
                }
            }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .aspectRatio(4.0 / 3.0, contentMode: .fit)
    }

    private var image: NSImage? {
        guard let path else { return nil }
        return NSImage(contentsOfFile: path)
    }
}
