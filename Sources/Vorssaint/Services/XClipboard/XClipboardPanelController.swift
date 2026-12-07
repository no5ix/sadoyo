// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

/// The clipboard history window: search, scope chips, a grid of cards, and the
/// footer that says which keys work.
///
/// A non-activating panel, because opening it must not take the front app: the
/// application the paste has to land in is the one that was frontmost before the
/// panel appeared, and that is recorded on the way in.
final class XClipboardPanelController {
    private static let gridInset: CGFloat = 22

    private var panel: XClipboardPanel?
    private var model: XClipboardPanelModel?
    private var keyMonitor: Any?
    private var localClickMonitor: Any?
    private var globalClickMonitor: Any?
    /// The app the paste goes to. While the panel is on screen this app is not
    /// frontmost, so asking later asks the wrong question.
    private(set) var pasteTarget: NSRunningApplication?
    private(set) var isShowing = false
    /// Runs on every dismissal, including the ones a paste chain starts.
    var onDismiss: (() -> Void)?

    var columns: Int {
        XClipboardSupport.gridColumns(width: XClipboardSupport.panelWidth - Self.gridInset)
    }

    func show(actions: XClipboardPanelActions, strings: XClipboardStrings) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.show(actions: actions, strings: strings) }
            return
        }
        if panel == nil { buildPanel() }
        guard let panel, let model = self.model else { return }
        // Taken before anything is shown: a panel that is already open belongs
        // to the app that was in front when it opened.
        if !isShowing {
            pasteTarget = Self.pasteTargetApplication()
        }
        model.strings = strings
        model.actions = actions
        model.resetForOpen()
        position(panel: panel)
        installMonitors(for: panel)
        panel.orderFrontRegardless()
        panel.makeKey()
        isShowing = true
        // The window has to be key before a field in it can take the keys, and
        // the panel opens on the search box: that is where a filter is typed.
        model.focus = .search
        model.focusRequest += 1
        model.beginSearch()
    }

    /// Takes the panel away and releases every monitor with it. The window is
    /// kept for a fast reopen; the model is emptied, so no page of the user's
    /// copied text is held in memory while the panel is closed.
    func close() {
        removeMonitors()
        model?.clearForClose()
        panel?.orderOut(nil)
        isShowing = false
        pasteTarget = nil
        onDismiss?()
    }

    /// Hides the window for a paste, keeping the target app: the chain needs it
    /// afterwards, and the panel is not the window the keystroke is for.
    func hideForPaste() {
        removeMonitors()
        panel?.orderOut(nil)
        isShowing = false
    }

    /// Full teardown: window, model and monitors, for a stop of the feature.
    func teardown() {
        removeMonitors()
        model?.clearForClose()
        panel?.contentViewController = nil
        panel?.orderOut(nil)
        panel = nil
        model = nil
        isShowing = false
        pasteTarget = nil
    }

    /// A refusal the user has to see where they acted: the panel stays open for
    /// a paste that did not happen, so the reason goes on the footer.
    func showNotice(_ text: String) {
        model?.notice = text
    }

    /// Re-reads the page the panel is showing, after a pin, a delete or a clear.
    func reload() {
        model?.load(append: false)
    }

    func clearSelection() {
        model?.clearSelection()
    }

    // MARK: - Building

    private func buildPanel() {
        let model = XClipboardPanelModel(strings: .enUS, columns: columns)
        self.model = model
        let host = NSHostingController(rootView: XClipboardPanelView(model: model))
        let panel = XClipboardPanel(
            contentRect: CGRect(x: 0, y: 0,
                                width: XClipboardSupport.panelWidth,
                                height: XClipboardSupport.panelHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        panel.contentViewController = host
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary,
                                    .transient, .ignoresCycle]
        panel.title = "Clipboard History"
        self.panel = panel
    }

    /// Centred on the screen that holds the pointer, in its visible frame, so a
    /// panel asked for on the second display does not open on the first, and the
    /// menu bar and Dock never cover the footer.
    private func position(panel: NSPanel) {
        let point = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let size = CGSize(width: min(XClipboardSupport.panelWidth, visible.width),
                          height: min(XClipboardSupport.panelHeight, visible.height))
        panel.setFrame(CGRect(x: visible.midX - size.width / 2,
                              y: visible.midY - size.height / 2,
                              width: size.width, height: size.height),
                       display: true)
    }

    /// The app in front, not this one. A history opened over the app's own window
    /// has no destination, and pasting into itself is never what was meant.
    private static func pasteTargetApplication() -> NSRunningApplication? {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.bundleIdentifier != Bundle.main.bundleIdentifier else { return nil }
        return front
    }

    // MARK: - Monitors

    private func installMonitors(for panel: NSPanel) {
        removeMonitors()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.window === panel else { return event }
            // Only the keys the panel owns are taken. Everything else has to
            // reach the search field, which is where the typing goes.
            return self?.handleKey(event) == true ? nil : event
        }
        localClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            if event.window !== self?.panel { self?.close() }
            return event
        }
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            if !AssistiveKeyboard.ownsCocoaPoint(NSEvent.mouseLocation) { self?.close() }
        }
    }

    private func removeMonitors() {
        for monitor in [keyMonitor, localClickMonitor, globalClickMonitor].compactMap({ $0 }) {
            NSEvent.removeMonitor(monitor)
        }
        keyMonitor = nil
        localClickMonitor = nil
        globalClickMonitor = nil
    }

    // MARK: - Keyboard

    /// True when the key is the panel's and must not go further.
    @discardableResult
    private func handleKey(_ event: NSEvent) -> Bool {
        guard let model else { return false }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        switch Int(event.keyCode) {
        case kVK_Escape:
            switch XClipboardSupport.escapeAction(searchText: model.query,
                                                 hasOpenMenu: model.previewRecord != nil) {
            case .closeMenu:
                model.previewRecord = nil
            case .clearSearch:
                model.clearSearch()
            case .close:
                close()
            }
            return true
        case kVK_Tab:
            model.tab(shift: flags.contains(.shift))
            return true
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if case .list = model.focus, let record = model.focusedRecord {
                model.activate(record)
                return true
            }
            if case .filter(let index) = model.focus {
                model.activateFilter(index)
                return true
            }
            model.load(append: false)
            return true
        case kVK_Space:
            if case .list = model.focus, let record = model.focusedRecord {
                model.activate(record)
                return true
            }
            if case .filter(let index) = model.focus {
                model.activateFilter(index)
                return true
            }
            return false
        case kVK_UpArrow, kVK_DownArrow:
            model.move(event.keyCode == UInt16(kVK_DownArrow) ? .down : .up)
            return true
        case kVK_LeftArrow, kVK_RightArrow:
            // Left and right in the search field move the caret; a card grid
            // and a row of chips take them.
            guard model.focus != .search else { return false }
            model.move(event.keyCode == UInt16(kVK_RightArrow) ? .right : .left)
            return true
        default:
            return false
        }
    }
}

/// A borderless panel that can take key focus without activating the app, so the
/// keys reach it while the app the paste is for stays where it was. It is an
/// `OverlayPanel`, so the window keeps the overlay subrole the tiling window
/// managers leave alone.
private final class XClipboardPanel: OverlayPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

// MARK: - View

private struct XClipboardPanelView: View {
    @ObservedObject var model: XClipboardPanelModel
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var searchIsFocused: Bool

    private var palette: XClipboardPalette { XClipboardPalette.palette(for: colorScheme) }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(palette.border)
            list
            Divider().overlay(palette.border)
            footer
        }
        .frame(width: XClipboardSupport.panelWidth, height: XClipboardSupport.panelHeight)
        .background(palette.background)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .stroke(palette.border, lineWidth: 1))
        .overlay(alignment: .top) {
            if let record = model.previewRecord {
                previewPanel(record)
            }
        }
        .onChange(of: model.focus) { _, focus in
            searchIsFocused = focus == .search
        }
        .onChange(of: model.focusRequest) { _, _ in
            searchIsFocused = model.focus == .search
        }
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(model.strings.title)
                    .font(.system(size: 14, weight: .semibold))
                Spacer(minLength: 8)
                // The page's selection in one click: the card menu's batch rows
                // (`Paste All Selected`) need a selection, and clicking a dozen
                // cards is not a workflow in a twelve-column grid. The label and
                // the word are read once, so this row adds no inference to the
                // header's body.
                let selectAll = model.selectAllLabel
                Button(action: { model.toggleSelectAll() }) {
                    Text(selectAll)
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.text)
                .accessibilityLabel(selectAll)
                Button {
                    model.clearSelection()
                    model.actions?.xClipboardClearAll()
                } label: {
                    Text(model.strings.clearAll)
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.danger)
                .accessibilityLabel(model.strings.clearAll)
            }
            TextField(model.strings.searchPlaceholder, text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($searchIsFocused)
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(palette.control, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .onChange(of: model.query) { _, _ in model.beginSearch() }
            HStack(spacing: 8) {
                ForEach(Array(model.chips.enumerated()), id: \.offset) { index, chip in
                    chipButton(index: index, label: chip.label, isOn: model.filter == chip.filter)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .background(palette.header)
    }

    private func chipButton(index: Int, label: String, isOn: Bool) -> some View {
        Button {
            model.setFilter(model.chips[index].filter)
            model.focus = .filter(index)
        } label: {
            Text(label)
                .font(.system(size: 12, weight: isOn ? .semibold : .regular))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
        }
        .buttonStyle(.plain)
        .background(isOn ? palette.chipSelected : palette.chip,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .foregroundStyle(isOn ? palette.chipSelectedText : palette.text)
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .stroke(model.focus == .filter(index) ? palette.accent : Color.clear, lineWidth: 2))
        .accessibilityAddTraits(model.focus == .filter(index) ? .isSelected : [])
    }

    private var list: some View {
        Group {
            if model.cards.isEmpty {
                Text(model.strings.emptyState)
                    .font(.system(size: 13))
                    .foregroundStyle(palette.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)],
                                  spacing: 12) {
                            ForEach(Array(model.cards.enumerated()), id: \.element.id) { index, record in
                                XClipboardCardView(record: record,
                                                   index: index,
                                                   isFocused: model.focusedIndex == index,
                                                   isSelected: model.selected.contains(record.id),
                                                   thumbnail: model.thumbnails[record.id],
                                                   strings: model.strings,
                                                   palette: palette,
                                                   model: model)
                                    .id(index)
                            }
                            if model.canLoadMore {
                                Button(model.strings.loadMoreAction) { model.loadMore() }
                                    .buttonStyle(.plain)
                                    .padding(.vertical, 8)
                                    .foregroundStyle(palette.accent)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 16)
                    }
                    .onChange(of: model.focusedIndex) { _, index in
                        if let index { proxy.scrollTo(index, anchor: .center) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.background)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text(model.notice ?? model.strings.pasteHint)
                .font(.system(size: 11))
                .foregroundStyle(model.notice == nil ? palette.muted : palette.danger)
                .lineLimit(2)
            Spacer(minLength: 8)
            Text(String(format: model.strings.matchCount, model.matchedCount))
                .font(.system(size: 11))
                .foregroundStyle(palette.muted)
                .monospacedDigit()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(palette.background)
    }

    private func previewPanel(_ record: XClipboardRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(XClipboardSupport.timestampText(record.timestamp))
                    .font(.system(size: 12))
                    .foregroundStyle(palette.muted)
                Spacer()
                Button {
                    model.previewRecord = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .accessibilityLabel(model.strings.closePreview)
            }
            if record.isImage {
                if let image = model.thumbnails[record.id] {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 420)
                } else {
                    Text(model.strings.previewUnavailable)
                        .font(.system(size: 12))
                        .foregroundStyle(palette.muted)
                }
            } else {
                Text(model.previewContent ?? model.strings.previewUnavailable)
                    .font(.system(size: 13))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, maxHeight: 420, alignment: .leading)
            }
        }
        .padding(16)
        .frame(width: 620)
        .background(palette.card)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(palette.border, lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
        .padding(.top, 24)
    }
}

private struct XClipboardCardView: View {
    let record: XClipboardRecord
    let index: Int
    let isFocused: Bool
    let isSelected: Bool
    let thumbnail: NSImage?
    let strings: XClipboardStrings
    let palette: XClipboardPalette
    let model: XClipboardPanelModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Toggle("", isOn: Binding(
                    get: { isSelected },
                    set: { _ in model.toggleSelection(record) }))
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .accessibilityLabel(strings.selectAction)
                Text(XClipboardSupport.timestampText(record.timestamp))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if record.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.accent)
                        .accessibilityLabel(record.isPinned ? strings.unpinAction : strings.pinAction)
                }
                if record.isTopMarked {
                    // A card sitting at the head of the pinned list says so: the
                    // menu can take it back off, and the row is only findable
                    // when the state is on the card.
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.accent)
                        .accessibilityLabel(strings.topAction)
                }
            }
            if record.isImage {
                Group {
                    if let thumbnail {
                        Image(nsImage: thumbnail)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .frame(height: 120)
                    } else {
                        // A thumbnail that could not be read leaves the card and
                        // its original; only the preview is missing.
                        Text(strings.previewUnavailable)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.muted)
                            .frame(maxWidth: .infinity, minHeight: 120)
                    }
                }
                .background(palette.control)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            } else {
                Text(XClipboardSupport.cardPreview(record.text ?? "",
                                                   truncatedSuffix: "\n" + strings.previewTruncated))
                    .font(.system(size: 12))
                    .foregroundStyle(palette.text)
                    .lineLimit(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isFocused || isSelected ? palette.cardSelected : palette.card)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(isFocused ? palette.accent : Color.clear, lineWidth: 2))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture {
            model.focusedIndex = index
            model.activate(record)
        }
        .contextMenu {
            // The rows, their order, and what each one does are the model's, so
            // the card draws the rule in `XClipboardSupport.cardMenuItems` and
            // keeps none of it.
            ForEach(model.menuItems(for: record), id: \.self) { item in
                if item == .divider {
                    Divider()
                } else {
                    Button(model.menuLabel(item)) { model.perform(item, on: record) }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isFocused ? .isSelected : [])
    }
}

/// The two palettes, at the values the source panel shipped: this list is read
/// over somebody else's window, in a dark room and in a bright one, and neither
/// is a colour-scheme afterthought.
struct XClipboardPalette {
    let background: Color
    let header: Color
    let card: Color
    let cardSelected: Color
    let control: Color
    let border: Color
    let text: Color
    let muted: Color
    let accent: Color
    let chip: Color
    let chipSelected: Color
    let chipSelectedText: Color
    let danger: Color

    static func palette(for scheme: ColorScheme) -> XClipboardPalette {
        if scheme == .dark {
            return XClipboardPalette(
                background: Color(hex: 0x1D_1F_24),
                header: Color(hex: 0x20_23_29),
                card: Color(hex: 0x27_2A_31),
                cardSelected: Color(hex: 0x29_3B_55),
                control: Color(hex: 0x15_17_1B),
                border: Color(hex: 0x3C_40_49),
                text: Color(hex: 0xF5_F6_F8),
                muted: Color(hex: 0xAA_B0_BD),
                accent: Color(hex: 0x7D_A6_FF),
                chip: Color(hex: 0x30_34_3D),
                chipSelected: Color(hex: 0xE6_E8_EC),
                chipSelectedText: Color(hex: 0x20_23_29),
                danger: Color(hex: 0xFB_92_3C))
        }
        return XClipboardPalette(
            background: Color(hex: 0xF5_F6_F8),
            header: Color(hex: 0xFF_FF_FF),
            card: Color(hex: 0xFF_FF_FF),
            cardSelected: Color(hex: 0xC8_D9_FB),
            control: Color(hex: 0xE5_E7_EB),
            border: Color(hex: 0xD8_DB_E2),
            text: Color(hex: 0x20_21_24),
            muted: Color(hex: 0x62_6B_79),
            accent: Color(hex: 0x24_63_EB),
            chip: Color(hex: 0xED_F0_F5),
            chipSelected: Color(hex: 0x45_4A_55),
            chipSelectedText: Color(hex: 0xFF_FF_FF),
            danger: Color(hex: 0xDC_26_26))
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}
