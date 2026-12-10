// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// One result card, divided into exactly two click zones:
///
/// - the header band, edge to edge, carrying the meta strip (selection tick,
///   selection order, stamp, pin and Top markers): a click anywhere in it
///   toggles this card's selection;
/// - the body band, carrying the text excerpt or the image thumbnail: a click
///   pastes the card, and once a batch is live it ticks the card instead.
///
/// Middle clicking the card opens its preview, and the menu carries the actions
/// that need words: Preview, Copy, Pin, Top, the batch pastes, and the image
/// path actions. The caret the keyboard moves draws the same background as a
/// ticked card, as the web document did.
struct SuxClipboardHistoryCardView: View {
    @ObservedObject var model: SuxClipboardHistoryViewModel
    let entry: SuxClipboardHistoryEntry
    let index: Int
    let palette: SuxClipboardPalette

    @State private var hovered = false
    /// True while the pointer is over the header band: the band lifts a little,
    /// so the zone that selects is visible before the click.
    @State private var headerHovered = false
    /// True while the pointing-hand cursor is pushed for the header band, so the
    /// push and its pop stay paired.
    @State private var headerCursorPushed = false

    private var uid: String { entry.uid }
    private var selected: Bool { model.isSelected(uid) }
    private var isCaret: Bool { model.cursorIndex == index }
    private var pinned: Bool { model.isPinned(entry) }

    var body: some View {
        VStack(spacing: 0) {
            headerZone
            bodyZone
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(cardBackground)
        // Each zone fills its own corners square, so the card clips them to its
        // shell. The caret ring is drawn after the clip and stays whole.
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .onHover { hovered = $0 }
        // Middle click previews the card: the wheel button's answer to the
        // menu's Preview item. It is an `NSView` over the card because
        // SwiftUI has no middle-click gesture, and it claims nothing else.
        .overlay { middleClickTarget }
        .contextMenu { menuContent }
        .overlay(caretRing)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilitySummary)
        .accessibilityAction(.default) { activateBody() }
        .accessibilityAction(named: "Paste") { model.paste(entry) }
        .accessibilityAction(named: "Preview") { model.showPreview(for: entry) }
        .accessibilityAction(named: "Toggle selection") { model.toggleSelection(entry) }
    }

    // MARK: - The two click zones

    /// The card's upper zone: the tick, the order number, the stamp, the pin and
    /// Top markers, and every point of empty strip between and beside them. The
    /// band spans the card from edge to edge, so no part of the header is left
    /// that pastes instead of selecting.
    private var headerZone: some View {
        metaStrip
            .frame(minHeight: 26)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10))
            .background(headerBand)
            .contentShape(Rectangle())
            .onTapGesture { model.toggleSelection(entry) }
            .help("Click to select this card")
            // The header is a click target (it toggles the selection), so the
            // pointer says so, as a link does.
            .onHover { setHeaderCursor(inside: $0) }
            .onDisappear { setHeaderCursor(inside: false) }
            .accessibilityElement(children: .contain)
    }

    /// The card's lower zone: the excerpt or the thumbnail and the padding around
    /// it. A click here is the direct action, and the direct action follows the
    /// panel's mode: pasting on its own, joining the batch once one is live.
    private var bodyZone: some View {
        preview
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(EdgeInsets(top: 9, leading: 10, bottom: 10, trailing: 10))
            .contentShape(Rectangle())
            .onTapGesture(perform: activateBody)
            .help(model.isBatchActive
                  ? "Click to add this card to the selection"
                  : "Click to paste this card")
    }

    /// The header's own ground: a faint lift while the pointer is over it, and a
    /// hairline where the card divides into its two zones. `Color.opacity` keeps
    /// the tint a `Color`, so the two branches of the test share a type.
    private var headerBand: some View {
        ZStack(alignment: .bottom) {
            (headerHovered ? palette.control.opacity(0.55) : .clear)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            palette.cardBorder.opacity(0.6)
                .frame(height: 1)
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 12).fill(background)
    }

    /// The card's middle-click target, spelled out on its own: the body's
    /// modifier chain is long enough that the compiler is glad of one less
    /// expression to infer.
    private var middleClickTarget: SuxClipboardCardMiddleClick {
        SuxClipboardCardMiddleClick(onPreview: previewFromCard)
    }

    /// What a click on the card's body means.
    ///
    /// With nothing ticked it is the paste, the shortest path from a card to the
    /// application the panel opened over. Once the panel is in a batch, at least
    /// one card ticked, the same click ticks this card as well, so a batch is
    /// built by clicking cards and never by accident. The paste keeps its
    /// keyboard path (`Enter` pastes the card under the caret) and its menu
    /// items, and clearing the last tick returns the bodies to pasting.
    private func activateBody() {
        model.noteCardCaret(index)
        if model.isBatchActive {
            model.toggleSelection(entry)
        } else {
            model.paste(entry)
        }
    }

    /// Middle click: this card's preview. The caret follows the card the pointer
    /// touched, as a click's paste does, so the arrows carry on from the card the
    /// user last looked at.
    private func previewFromCard() {
        model.noteCardCaret(index)
        model.showPreview(for: entry)
    }

    private var background: Color {
        if selected || isCaret { return palette.selected }
        if hovered { return palette.hover }
        return palette.card
    }

    /// The keyboard caret: the card under it is tinted, and a thin ring marks
    /// it, as the document's focused card was.
    @ViewBuilder
    private var caretRing: some View {
        if isCaret {
            SuxClipboardCaretRing(color: palette.selectedBorder)
        }
    }

    private var accessibilitySummary: String {
        let kind = entry.isImage ? "image" : "text"
        let order = model.selectionOrder(for: uid).map { ", selection position \($0)" } ?? ""
        return "\(kind) clipboard item, \(entry.displayStamp)\(order)"
    }

    // MARK: - Meta strip

    private var metaStrip: some View {
        ZStack {
            HStack(spacing: 5) {
                SuxClipboardSelectionTick(selected: selected, palette: palette)
                    .frame(width: 16, alignment: .leading)
                Text(model.selectionOrder(for: uid).map(String.init) ?? "")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.foreground)
                    .frame(width: 22, alignment: .leading)
                Spacer(minLength: 0)
                HStack(spacing: 3) {
                    if pinned {
                        Text("📍").font(.system(size: 12)).frame(width: 16, height: 16)
                    }
                    if entry.topMarkedAt != nil {
                        Text("⬆️").font(.system(size: 12)).frame(width: 16, height: 16)
                    }
                }
                .frame(minWidth: 32, alignment: .trailing)
                .accessibilityHidden(true)
            }
            Text(entry.displayStamp)
                .font(.system(size: 10))
                .foregroundStyle(palette.muted)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 54)
                .allowsHitTesting(false)
        }
    }

    /// Pushes the pointing-hand cursor, and with it the header's lift, while the
    /// pointer is over the header band, and pops both when the pointer leaves,
    /// the card scrolls away, or the panel closes. The flag keeps the cursor
    /// stack balanced: an unpaired push leaves a pointing hand over everything
    /// the pointer reaches next.
    private func setHeaderCursor(inside: Bool) {
        guard inside != headerCursorPushed else { return }
        headerCursorPushed = inside
        headerHovered = inside
        if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
    }

    // MARK: - Preview

    @ViewBuilder
    private var preview: some View {
        if entry.isImage {
            ClipboardThumbnailImage(source: .file(path: entry.thumbnailPath ?? entry.imagePath ?? "",
                                                  maxPixelSize: 224),
                                    failureText: "The image could not be read")
                .frame(maxWidth: .infinity)
                .frame(height: 160)
                .background(RoundedRectangle(cornerRadius: 7).fill(palette.control))
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .accessibilityLabel("Clipboard image from \(entry.displayStamp)")
        } else {
            Text(String((entry.content ?? "").prefix(350)))
                .font(.system(size: 13))
                .lineSpacing(6)
                .foregroundStyle(palette.foreground)
                .frame(maxWidth: .infinity, minHeight: 70, maxHeight: 120, alignment: .topLeading)
                .lineLimit(8)
                .truncationMode(.tail)
                .clipped()
                .padding(.top, 10)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Menu

    /// Type-erased so the card's body and its eleven-item menu each type-check
    /// on their own: the menu's builder tuple is wide enough that the body's
    /// modifier chain cannot be inferred alongside it.
    private var menuContent: AnyView { AnyView(menu) }

    @ViewBuilder
    private var menu: some View {
        Button("👁️ Preview") { model.showPreview(for: entry) }
        Button("📋 Copy") { model.copy(entry) }
        Button(pinned ? "📌 Unpin" : "📍 Pin") { model.togglePin(entry) }
        if pinned {
            Button("⬆️ Top") { model.markTop(entry, marked: true) }
            if entry.topMarkedAt != nil {
                Button("⬇️ Remove from Top") { model.markTop(entry, marked: false) }
            }
        }
        Button("🧴 Paste from Current to First") { model.pasteRange(from: entry, pathsOnly: false) }
        if !model.selection.isEmpty {
            Button("📥 Paste All Selected") { model.pasteSelection(selectionOrder: false, pathsOnly: false) }
            Button("🔢 Paste Selected in Selection Order") {
                model.pasteSelection(selectionOrder: true, pathsOnly: false)
            }
        }
        if entry.isImage {
            Button("🖼️ Paste Path") { model.pastePath(entry) }
            Button("📋 Copy Path") { model.copyPath(entry) }
            if model.hasSelectedImage {
                Button("🖼️ Paste All Selected Paths") { model.pasteSelection(selectionOrder: false, pathsOnly: true) }
                Button("🔢 Paste Selected Paths in Order") { model.pasteSelection(selectionOrder: true, pathsOnly: true) }
            }
            Button("🖼️ Paste Paths from Current to First") { model.pasteRange(from: entry, pathsOnly: true) }
        }
    }
}

/// Which pointer events a card's middle-click target claims: the wheel button
/// only. Left clicks, drags, and the right-click menu keep reaching the SwiftUI
/// card underneath, and the rule is stated here, away from the view, so it can
/// be tested. The Dock Preview card's middle click is the same shape.
enum SuxClipboardCardClick {
    static func handlesMiddleClick(eventType: NSEvent.EventType, buttonNumber: Int,
                                   point: CGPoint, bounds: CGRect, isHidden: Bool) -> Bool {
        (eventType == .otherMouseDown || eventType == .otherMouseUp)
            && buttonNumber == 2
            && !isHidden
            && bounds.contains(point)
    }
}

/// The card's middle-click target: a transparent view over the card that takes
/// the wheel button and opens that card's preview. It answers `hitTest` only for
/// a middle click, so every other pointer event, the paste, the selection strip,
/// the drag, and the context menu belong to the card as before.
private struct SuxClipboardCardMiddleClick: NSViewRepresentable {
    let onPreview: () -> Void

    func makeNSView(context: Context) -> MiddleClickView { MiddleClickView() }

    func updateNSView(_ view: MiddleClickView, context: Context) {
        view.onPreview = onPreview
    }

    final class MiddleClickView: NSView {
        var onPreview: (() -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent,
                  SuxClipboardCardClick.handlesMiddleClick(eventType: event.type,
                                                          buttonNumber: event.buttonNumber,
                                                          point: point,
                                                          bounds: bounds,
                                                          isHidden: isHiddenOrHasHiddenAncestor)
            else { return nil }
            return self
        }

        // The panel is a non-activating panel: the wheel button works over it
        // without the app being brought forward first.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func otherMouseDown(with event: NSEvent) {
            guard event.buttonNumber == 2 else { return }
            onPreview?()
        }

        override func otherMouseUp(with event: NSEvent) {}
    }
}

/// The card that carries the keyboard caret.
private struct SuxClipboardCaretRing: View {
    let color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 12)
            .stroke(color, lineWidth: 2)
            .padding(1)
            .allowsHitTesting(false)
    }
}

/// The card's selection tick: a 15-point box that turns solid blue with a
/// check when the card is in the batch.
private struct SuxClipboardSelectionTick: View {
    let selected: Bool
    let palette: SuxClipboardPalette

    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(selected ? palette.tick : palette.control)
            .frame(width: 15, height: 15)
            .overlay {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .accessibilityHidden(true)
    }
}

/// A panel button in the document's idiom: a quiet rounded chip that lights
/// up on hover, reads as pressed while its filter is in force, and carries the
/// keyboard caret ring while the arrow keys have it focused.
struct SuxClipboardChipStyle: ButtonStyle {
    let palette: SuxClipboardPalette
    var foreground: Color?
    var bold = false
    var pressed = false
    var focused = false

    func makeBody(configuration: Configuration) -> some View {
        SuxClipboardChipBody(configuration: configuration,
                             palette: palette,
                             foreground: foreground,
                             bold: bold,
                             pressed: pressed,
                             focused: focused)
    }

    private struct SuxClipboardChipBody: View {
        let configuration: SuxClipboardChipStyle.Configuration
        let palette: SuxClipboardPalette
        let foreground: Color?
        let bold: Bool
        let pressed: Bool
        let focused: Bool

        @State private var hovered = false

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: bold ? .bold : .regular))
                .foregroundStyle(foreground ?? (pressed ? palette.pressedForeground : palette.foreground))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 8).fill(fill))
                .overlay {
                    // The chip under the keyboard caret is tinted and ringed,
                    // the way the card under the caret is, so the arrow walk is
                    // visible on the chips and not only on the grid.
                    if focused {
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(palette.selectedBorder, lineWidth: 2)
                            .padding(0.5)
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 8))
                .onHover { hovered = $0 }
        }

        private var fill: Color {
            if pressed { return palette.pressedBackground }
            if focused || configuration.isPressed || hovered { return palette.selected }
            return palette.button
        }
    }
}

/// The panel's two palettes, kept as the CSS variables the document set: one
/// for dark, one for light, and the same names so the next reader can compare
/// them against the header of the file this view replaced.
struct SuxClipboardPalette {
    let panel: Color
    let foreground: Color
    let header: Color
    let border: Color
    let control: Color
    let card: Color
    let cardBorder: Color
    let button: Color
    let muted: Color
    let subtle: Color
    let accent: Color
    let selected: Color
    let pressedBackground: Color
    let pressedForeground: Color
    let selectedBorder: Color
    let footer: Color
    let danger: Color
    let tick: Color

    init(scheme: ColorScheme) {
        let dark = scheme == .dark
        panel = Color(suxHex: dark ? 0x1D1F24 : 0xF5F6F8)
        foreground = Color(suxHex: dark ? 0xF5F6F8 : 0x202124)
        header = Color(suxHex: dark ? 0x202329 : 0xFFFFFF)
        border = Color(suxHex: dark ? 0x3C4049 : 0xD8DBE2)
        control = Color(suxHex: dark ? 0x15171B : 0xE5E7EB)
        card = Color(suxHex: dark ? 0x272A31 : 0xFFFFFF)
        cardBorder = Color(suxHex: dark ? 0x414650 : 0xD5D9E0)
        button = Color(suxHex: dark ? 0x30343D : 0xEDF0F5)
        muted = Color(suxHex: dark ? 0xAAB0BD : 0x626B79)
        subtle = Color(suxHex: dark ? 0x8E96A5 : 0x697386)
        accent = Color(suxHex: dark ? 0x7DA6FF : 0x2463EB)
        selected = Color(suxHex: dark ? 0x293B55 : 0xC8D9FB)
        pressedBackground = Color(suxHex: dark ? 0xE6E8EC : 0x454A55)
        pressedForeground = Color(suxHex: dark ? 0x202329 : 0xFFFFFF)
        selectedBorder = Color(suxHex: dark ? 0x8CB1FF : 0x5D8DF7)
        footer = Color(suxHex: dark ? 0x1D1F24 : 0xF5F6F8)
        danger = Color(suxHex: dark ? 0xFB923C : 0xDC2626)
        tick = Color(suxHex: 0x3478E5)
    }

    /// The row's pointer-hover background: the selection tint at 42% over the
    /// card, which is the mix the document asked for.
    var hover: Color {
        SuxClipboardPalette.blend(selected, card, fraction: 0.42)
    }

    static func blend(_ top: Color, _ base: Color, fraction: Double) -> Color {
        let upper = NSColor(top).usingColorSpace(.sRGB) ?? NSColor(top)
        let lower = NSColor(base).usingColorSpace(.sRGB) ?? NSColor(base)
        let weight = max(0, min(1, fraction))
        func mix(_ from: CGFloat, _ to: CGFloat) -> Double {
            Double(from + (to - from) * CGFloat(weight))
        }
        let red = mix(lower.redComponent, upper.redComponent)
        let green = mix(lower.greenComponent, upper.greenComponent)
        let blue = mix(lower.blueComponent, upper.blueComponent)
        return Color(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }
}

extension Color {
    /// A CSS hex color, written the way the panel's stylesheet wrote it.
    init(suxHex: UInt32) {
        let red = Double((suxHex >> 16) & 0xFF) / 255
        let green = Double((suxHex >> 8) & 0xFF) / 255
        let blue = Double(suxHex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }
}
