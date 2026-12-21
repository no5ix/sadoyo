// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The capsule input row of the download window, ported from the standalone
/// MediaDownloader app's DownloadInputView. Its gear opens the feature's
/// Sadoyo settings page, the download folder picker and the history clear.
struct MediaDownloaderInputView: View {
    @Binding var text: String
    let placeholder: String
    let isDownloading: Bool
    let folderName: String
    let folderHelpTitle: String
    let settingsTitle: String
    let changeFolderTitle: String
    let clearHistoryTitle: String
    let onSubmit: () -> Void
    let onPaste: () -> Void
    let onChooseFolder: () -> Void
    let onClearHistory: () -> Void
    let onOpenSettings: () -> Void
    let onFocusHistory: () -> Void
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 12) {
            MediaDownloaderPasteField(
                text: $text,
                placeholder: placeholder,
                onSubmit: onSubmit,
                onPaste: onPaste,
                onTab: onFocusHistory
            )
            .frame(height: 36)

            if isDownloading {
                MediaDownloaderCircularIndicator()
                    .frame(width: 24, height: 24)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }

            MediaDownloaderInputMenuButton(
                folderName: folderName,
                folderHelpTitle: folderHelpTitle,
                settingsTitle: settingsTitle,
                changeFolderTitle: changeFolderTitle,
                clearHistoryTitle: clearHistoryTitle,
                onChooseFolder: onChooseFolder,
                onClearHistory: onClearHistory,
                onOpenSettings: onOpenSettings
            )
            .opacity(isHovering ? 1 : 0)
            .allowsHitTesting(isHovering)
            .animation(.easeOut(duration: 0.14), value: isHovering)
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .frame(width: 680, height: 64)
        .background(.ultraThinMaterial, in: Capsule(style: .continuous))
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(.white.opacity(0.16), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.22), radius: 28, x: 0, y: 18)
        .onHover { isHovering = $0 }
    }
}

struct MediaDownloaderInputMenuButton: View {
    let folderName: String
    let folderHelpTitle: String
    let settingsTitle: String
    let changeFolderTitle: String
    let clearHistoryTitle: String
    let onChooseFolder: () -> Void
    let onClearHistory: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        Button(action: showMenu) {
            Image(systemName: "gearshape")
                .font(.system(size: 16, weight: .medium))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.primary.opacity(0.58))
        .help("\(folderHelpTitle): \(folderName)")
    }

    private func showMenu() {
        guard let contentView = NSApp.keyWindow?.contentView,
              let window = contentView.window else {
            return
        }

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(actionItem(title: settingsTitle, systemImage: "gearshape", action: onOpenSettings))
        menu.addItem(actionItem(title: changeFolderTitle, systemImage: "folder", action: onChooseFolder))
        menu.addItem(.separator())
        menu.addItem(actionItem(title: clearHistoryTitle, systemImage: "trash", action: onClearHistory))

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

final class MediaDownloaderMenuActionTarget: NSObject {
    private let action: () -> Void

    init(_ action: @escaping () -> Void) {
        self.action = action
    }

    @objc func performAction() {
        action()
    }
}

struct MediaDownloaderCircularIndicator: View {
    @State private var rotation: Double = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.12), lineWidth: 2.4)

            Circle()
                .trim(from: 0.08, to: 0.74)
                .stroke(
                    Color.primary.opacity(0.72),
                    style: StrokeStyle(lineWidth: 2.4, lineCap: .round)
                )
                .rotationEffect(.degrees(rotation))
        }
        .padding(3)
        .onAppear {
            withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) {
                rotation = 360
            }
        }
    }
}
