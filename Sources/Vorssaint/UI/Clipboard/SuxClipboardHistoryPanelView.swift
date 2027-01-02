// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The native clipboard history panel: the header (title, Clear All at the
/// trailing edge, the search box, the scope and kind chips), the result grid,
/// and the footer.
///
/// It replaces the HTML document the panel used to load in a `WKWebView`. The
/// presentation is the same one - the rounded shell, the dark and light
/// palettes, the meta strip with its selection tick, order number, stamp, and
/// pin markers, the 230-point card grid, the manual preview, the right-click
/// menu - and every interaction is native: the state lives in
/// `SuxClipboardHistoryViewModel` and the work goes back to the service as a
/// `SuxClipboardHistoryCommand`, so no script bridge and no WebKit process is
/// involved.
struct SuxClipboardHistoryPanelView: View {
    @ObservedObject var model: SuxClipboardHistoryViewModel
    @Environment(\.colorScheme) private var colorScheme

    @FocusState private var searchFocused: Bool
    @FocusState private var chipFocus: Int?

    @State private var entered = false

    private var palette: SuxClipboardPalette { SuxClipboardPalette(scheme: colorScheme) }

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                header
                results
                footer
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .font(.system(size: 13))
            .foregroundStyle(palette.foreground)
            .background(palette.panel)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            // No shadow here: the shell is edge to edge in the window, so a
            // SwiftUI shadow would be clipped at the window bounds. The panel's
            // shadow is the window's (`hasShadow` in the service).
            .opacity(entered && !model.isLeaving ? 1 : 0)
            .scaleEffect(entered && !model.isLeaving ? 1 : (model.isLeaving ? 0.985 : 0.965))
            .offset(y: entered && !model.isLeaving ? 0 : (model.isLeaving ? 6 : 10))
            .overlay(alignment: .bottom) { notice }
            .overlay { previewOverlay(size: CGSize(width: proxy.size.width, height: proxy.size.height)) }
            .allowsHitTesting(!model.isLeaving)
        }
        .alert("Delete all clipboard history and pinned items?", isPresented: $model.confirmsClearAll) {
            Button("Clear All", role: .destructive) { model.confirmClearAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes every entry and every pinned item.")
        }
        .onChange(of: model.openToken) { _, _ in enter() }
        .onChange(of: model.focusSearchToken) { _, _ in searchFocused = true }
        .onChange(of: model.focusedChip) { _, index in chipFocus = index }
        .onAppear { enter() }
    }

    /// The shell fades and settles in, as the document's enter classes did.
    /// Every opening replays it, because the window itself is kept.
    private func enter() {
        if reducesMotion {
            entered = true
            return
        }
        entered = false
        DispatchQueue.main.async {
            withAnimation(.timingCurve(0.22, 0.72, 0.24, 1, duration: 0.22)) { entered = true }
        }
    }

    private var reducesMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                Text("Clipboard History")
                    .font(.system(size: 14, weight: .semibold))
                Spacer(minLength: 12)
                Button("⚠️ Clear All") { model.requestClearAll() }
                    .buttonStyle(SuxClipboardChipStyle(palette: palette, foreground: palette.danger, bold: true))
                    .accessibilityLabel("Clear all clipboard history")
            }
            .padding(.bottom, 2)

            TextField("Search clipboard history here... Press Enter to search.", text: $model.searchDraft)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 9).fill(searchFocused ? palette.selected : palette.control))
                .foregroundStyle(palette.foreground)
                .accessibilityLabel("Search clipboard history")
                .focused($searchFocused)
                .onSubmit { model.commitSearch() }

            chips
        }
        .padding(EdgeInsets(top: 14, leading: 16, bottom: 12, trailing: 16))
        // The drag surface sits behind the header's SwiftUI content: empty header space
        // and the title can move the window, while buttons, chips, and the
        // search field keep their normal mouse and text-selection behavior.
        .background(SuxClipboardPanelDragHandle())
        .background(palette.header)
    }

    private var chips: some View {
        FlowLayoutLite(spacing: 8) {
            ForEach(Array(model.chips.enumerated()), id: \.element.id) { index, chip in
                if index > 0, isKind(chip) != isKind(model.chips[index - 1]) {
                    Rectangle()
                        .fill(palette.muted.opacity(0.55))
                        .frame(width: 1, height: 24)
                        .padding(.horizontal, 3)
                        .accessibilityHidden(true)
                }
                Button(chip.label) { model.activate(chip: index) }
                    .buttonStyle(SuxClipboardChipStyle(palette: palette,
                                                      pressed: chip.isPressed(scope: model.scope, kind: model.kind),
                                                      focused: model.focusedChip == index))
                    .focused($chipFocus, equals: index)
                    .accessibilityLabel(chip.accessibilityLabel)
                    .accessibilityValue(chip.isPressed(scope: model.scope, kind: model.kind) ? "on" : "off")
            }
        }
    }

    private func isKind(_ chip: SuxClipboardHistoryChip) -> Bool {
        if case .kind = chip.target { return true }
        return false
    }

    // MARK: - Results

    private var results: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                topAnchor
                resultsGrid(in: proxy)
            }
                .background(palette.panel)
                // The panel window is kept between openings, and with it the
                // scroll view's offset. The newest cards are the ones a fresh
                // opening adds, and the lazy grid has not drawn them while the
                // list is scrolled down, so a `scrollTo` aimed at them lands on
                // nothing and the top row stays above the fold. Re-keying the
                // scroll view on each opening builds a fresh one, and a fresh
                // scroll view starts at its top.
                .id(model.openToken)
                .onChange(of: model.cursorIndex) { _, index in
                    guard index >= 0, index < model.drawn.count else { return }
                    let uid = model.drawn[index].uid
                    withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(uid, anchor: .center) }
                }
                .onChange(of: model.scrollResetToken) { _, _ in scrollToTop(in: proxy) }
                .onAppear { scrollToTop(in: proxy) }
        }
    }

    /// Put the grid back at its newest row: once now, for the cards already
    /// drawn, and once after the layout pass, for the cards the lazy grid
    /// renders together with the data the opening just installed.
    ///
    /// The anchor is the marker above the grid, never the newest card: aiming
    /// at a card puts its top edge on the scroll view's top edge and pulls the
    /// grid's top padding above the fold, so the first row sits flush against
    /// the filter chips.
    private func scrollToTop(in proxy: ScrollViewProxy) {
        proxy.scrollTo(Self.topID, anchor: .top)
        DispatchQueue.main.async {
            proxy.scrollTo(Self.topID, anchor: .top)
        }
    }

    /// The invisible anchor at the very top of the scroll content, above the
    /// grid's own top padding. Scrolling to it leaves that padding in view, so
    /// the newest row opens with the gap under the chips.
    private var topAnchor: some View {
        Color.clear
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 1)
            .id(Self.topID)
    }

    private static let topID = "sux-top"

    private static let emptyID = "sux-empty"

    private func resultsGrid(in proxy: ScrollViewProxy) -> some View {
        LazyVGrid(columns: gridColumns, alignment: .leading,
                  spacing: SuxClipboardHistoryViewModel.gridSpacing) {
            if model.drawn.isEmpty {
                emptyState
            } else {
                cardCells
                if model.showsLoadMore { loadMore }
            }
        }
        .padding(EdgeInsets(top: 16, leading: 12, bottom: 16, trailing: 12))
        .background(gridMeasurer)
    }

    /// The grid asks for as many 230-point columns as the row fits, the way the
    /// document's `auto-fill` grid did, and the view model's column count is
    /// the same number, so the vertical arrow steps one row of what is drawn.
    private var gridColumns: [GridItem] {
        let count = max(1, model.columns)
        return (0..<count).map { _ in
            GridItem(.flexible(minimum: SuxClipboardHistoryViewModel.gridMinimumCardWidth,
                               maximum: .infinity),
                     spacing: SuxClipboardHistoryViewModel.gridSpacing)
        }
    }

    private var emptyState: some View {
        Text("No clipboard items")
            .font(.system(size: 13))
            .foregroundStyle(palette.muted)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 40)
            .id(Self.emptyID)
    }

    @ViewBuilder
    private var cardCells: some View {
        ForEach(Array(model.drawn.enumerated()), id: \.element.uid) { index, entry in
            SuxClipboardHistoryCardView(model: model, entry: entry, index: index, palette: palette)
                .id(entry.uid)
        }
    }

    private var loadMore: some View {
        Button("Load more") { model.loadMore() }
            .buttonStyle(SuxClipboardChipStyle(palette: palette))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The grid's own width, measured after its padding, so the vertical arrow
    /// step matches the columns the grid drew.
    private var gridMeasurer: some View {
        GeometryReader { measure in
            Color.clear
                .onChange(of: measure.size.width) { _, width in model.noteGridWidth(width - 24) }
                .onAppear { model.noteGridWidth(measure.size.width - 24) }
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            footerHint
            Spacer(minLength: 12)
            footerCount
        }
        .padding(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        .background(palette.footer)
    }

    private var footerHint: some View {
        Text(hintText)
            .font(.system(size: 10))
            .foregroundStyle(palette.subtle)
    }

    private var footerCount: some View {
        Text(countText)
            .font(.system(size: 11))
            .foregroundStyle(palette.muted)
    }

    /// The footer's help line. It names the two card zones and follows the
    /// panel's mode, because the body's click means the paste only while no
    /// batch is live.
    private var hintText: String {
        let body = model.isBatchActive ? "Click body: add to selection" : "Click body: paste"
        return "Tab: next result · Shift+Tab: previous · Arrow keys: navigate · Enter: search · Click header: select · \(body) · Middle click: preview · Esc: close"
    }

    private var countText: String {
        "\(model.matchingCount) matching items"
    }

    // MARK: - Overlays

    @ViewBuilder
    private var notice: some View {
        if let notice = model.notice {
            Text(notice)
                .font(.system(size: 12))
                .foregroundStyle(palette.foreground)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(palette.card))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.selectedBorder, lineWidth: 1))
                .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
                .padding(.bottom, 24)
                .transition(.opacity)
                .accessibilityLabel(notice)
        }
    }

    @ViewBuilder
    private func previewOverlay(size: CGSize) -> some View {
        if let preview = model.preview {
            ZStack {
                Color.black.opacity(0.34)
                    .onTapGesture { model.dismissPreview() }
                    .accessibilityLabel("Close preview")
                previewCard(preview, size: size)
            }
            .overlay {
                SuxClipboardPreviewRightClick(onClose: { model.dismissPreview() })
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .transition(.opacity)
        }
    }

    /// The preview card. It closes on its backdrop, on its own close button,
    /// on a right click anywhere over the preview, and on a single click on the
    /// previewed content itself: a click on what is being previewed is the
    /// shortest way back to the grid, for a text preview exactly as for an
    /// image preview. The close fires on the click itself: no double-click
    /// gesture is registered anywhere over the preview, because a registered
    /// one makes every single click wait out the double-click window before it
    /// closes, which reads as lag. The tap is high-priority because selectable
    /// text's own selection machinery consumes a plain click before an
    /// ancestor's tap gesture ever sees it; dragging to select text is a drag,
    /// not a tap, so the text preview stays selectable.
    @ViewBuilder
    private func previewCard(_ preview: SuxClipboardHistoryPreview, size: CGSize) -> some View {
        Group {
            switch preview {
            case .image(let path):
                imagePreview(path: path, size: size)
            case .text(let text):
                textPreview(text: text, size: size)
            }
        }
        .contentShape(Rectangle())
        .highPriorityGesture(TapGesture().onEnded { model.dismissPreview() })
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Close preview") { model.dismissPreview() }
    }

    private func imagePreview(path: String, size: CGSize) -> some View {
        ZStack {
            previewPlate
            ClipboardThumbnailImage(source: .file(path: path, maxPixelSize: 2000),
                                    failureText: "The image could not be read")
                .contentShape(Rectangle())
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .padding(14)
        }
        .overlay(alignment: .topTrailing) {
            previewClose
        }
        .frame(width: min(1120, size.width - 32), height: max(120, size.height - 64))
        .accessibilityLabel("Clipboard image preview")
    }

    private func textPreview(text: String, size: CGSize) -> some View {
        ZStack(alignment: .topTrailing) {
            previewPlate
            VStack(alignment: .leading, spacing: 10) {
                Text("Clipboard text")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.muted)
                ScrollView(.vertical) {
                    Text(text)
                        .font(.system(size: 14))
                        .foregroundStyle(palette.foreground)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16)
            previewClose
        }
        .frame(width: min(720, size.width - 32))
        .frame(maxHeight: max(120, size.height - 32))
        .accessibilityLabel("Clipboard text preview")
    }

    private var previewPlate: some View {
        RoundedRectangle(cornerRadius: 12).fill(palette.card)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.cardBorder, lineWidth: 1))
            .shadow(color: .black.opacity(0.85), radius: 24, y: 18)
    }

    private var previewClose: some View {
        Button {
            model.dismissPreview()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.foreground)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 6).fill(palette.button))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close preview")
        .padding(7)
    }
}

/// A native drag target behind the header's SwiftUI content. AppKit starts
/// the window drag from the original mouse-down event, preserving native
/// movement and screen-edge handling without making the result grid draggable.
private struct SuxClipboardPanelDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }

    func updateNSView(_ view: DragView, context: Context) {}

    final class DragView: NSView {
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }
}

/// The preview's right-click target, spelled the way the card's middle-click
/// target is: the NSView claims only the right click, so every other pointer
/// event - the closing single clicks, the close button, text selection - stays
/// with the SwiftUI content underneath. Over the whole preview, it answers a
/// right click by closing.
private struct SuxClipboardPreviewRightClick: NSViewRepresentable {
    let onClose: () -> Void

    func makeNSView(context: Context) -> RightClickView { RightClickView() }

    func updateNSView(_ view: RightClickView, context: Context) {
        view.onClose = onClose
    }

    final class RightClickView: NSView {
        var onClose: (() -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent, event.type == .rightMouseDown,
                  !isHiddenOrHasHiddenAncestor, bounds.contains(point) else { return nil }
            return self
        }

        // The panel is a non-activating panel: the right button works over it
        // without the app being brought forward first.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func rightMouseDown(with event: NSEvent) {
            onClose?()
        }
    }
}

extension SuxClipboardHistoryChip {
    var accessibilityLabel: String {
        switch target {
        case .scope(.pinned): return "Pinned items"
        case .scope(.all): return "All items"
        case .scope(.date(let key)): return "Items from \(label) (\(key))"
        case .scope(let scope): return "Items from \(label) (\(scope))"
        case .kind(.text): return "Text items only"
        case .kind(.image): return "Image items only"
        case .kind: return "\(label) items only"
        }
    }
}
