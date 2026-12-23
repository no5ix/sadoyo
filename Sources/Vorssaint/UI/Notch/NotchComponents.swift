// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Feedback is local to a visible control. No recurring work is needed.
/// The pointer lifts a control slightly and a press settles it back, which is
/// what makes the panel feel physical rather than painted on.
struct NotchButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 10
    var lifts = true
    /// A light wash under the pointer.
    var highlights = true
    @State private var hovered = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let active = enabled && hovered
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.white.opacity(active && highlights ? 0.09 : 0))
                    .allowsHitTesting(false)
            }
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .scaleEffect(reduceMotion || !lifts ? 1
                         : configuration.isPressed ? 0.965 : (active ? 1.022 : 1))
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.7),
                       value: configuration.isPressed)
            .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.75), value: hovered)
            .onHover { hovered = $0 }
    }
}

extension NotchArtworkTint {
    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: 1) }
}

/// The bars with the live levels attached. Only this small view observes the
/// audio service, so its thirty updates a second never re-render the island.
struct NotchLiveEqualizerBars: View {
    var isPlaying = true
    var bars = 4
    var barWidth: CGFloat = 2.5
    var height: CGFloat = 14
    var tint: Color = .white
    @ObservedObject private var audio = NotchAudioLevelService.shared

    var body: some View {
        NotchEqualizerBars(isPlaying: isPlaying, bars: bars, barWidth: barWidth, height: height, tint: tint,
                           live: audio.levels)
    }
}

/// A level readout in the same language as the notch's sliders, instead of the
/// thin system bar, so every meter in the panel matches.
struct NotchMeter: View {
    let value: Double
    var height: CGFloat = 5
    var tint: Color = .white
    /// The unfilled track's and the fill's opacity, and the fill's narrowest
    /// width, so a caller can draw the track in another bar's language.
    var trackAlpha: CGFloat = 0.14
    var fillAlpha: CGFloat = 0.9
    var minimumFillWidth: CGFloat?

    var body: some View {
        let fraction = value.isFinite ? min(1, max(0, value)) : 0
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous).fill(.white.opacity(trackAlpha))
                Capsule(style: .continuous)
                    .fill(tint.opacity(fillAlpha))
                    .frame(width: max(fraction > 0 ? (minimumFillWidth ?? height) : 0, proxy.size.width * fraction))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// A clock's digits roll into the next reading, downward while it counts
/// down and upward while it counts up; Reduce Motion changes them in place.
struct NotchRollingDigits: ViewModifier {
    let value: String
    let countsDown: Bool
    /// Off in the closed island, where only the part above the seconds rolls.
    var everySecond = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .contentTransition(.numericText(countsDown: countsDown))
            .animation(reduceMotion ? nil : .smooth(duration: 0.3),
                       value: NotchTimerSupport.rollingValue(value, everySecond: everySecond))
    }
}

/// Draws a strip from what its activity reported while it was on the island.
/// An activity that ends says so before the island swaps its strip out, and
/// the strip on its way out drew the empty reading for those frames and
/// through the fade into what comes next.
struct NotchStripHold<Value: Equatable, Content: View>: View {
    private let value: Value
    private let shows: Bool
    private let content: (Value) -> Content
    @State private var held: Value

    /// `shows` is whether the activity is still on the island.
    init(_ value: Value, shows: Bool, @ViewBuilder content: @escaping (Value) -> Content) {
        self.value = value
        self.shows = shows
        self.content = content
        _held = State(initialValue: value)
    }

    var body: some View {
        content(shows ? value : held)
            .onChange(of: value) { _, value in
                if shows { held = value }
            }
    }
}

/// Swaps a strip and the companion at rest through black: the one leaving is
/// gone halfway through the island's crossfade and the one arriving comes in
/// over the rest of it, so the companion never shows half faded over the
/// strip's text in the same place.
struct NotchFadeThrough: ViewModifier, Animatable {
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(max(0, progress * 2 - 1))
    }
}

extension AnyTransition {
    static var notchFadeThrough: AnyTransition {
        .modifier(active: NotchFadeThrough(progress: 0), identity: NotchFadeThrough(progress: 1))
    }
}

struct NotchIconButton: View {
    let symbol: String
    let title: String
    var selected = false
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(selected ? .white : .white.opacity(hover ? 0.9 : 0.55))
                .contentTransition(.symbolEffect(.replace))
                .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: symbol)
                .frame(width: 28, height: 28)
                // The control's own shape, lit when the pointer is on it: the
                // rounded square is the button's size, not the card's.
                .background(.white.opacity(selected ? 0.12 : (hover ? 0.08 : 0)),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: hover)
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 9))
        .onHover { hover = $0 }
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A round icon button, the shape the island's transport uses: the circle is
/// the plate, the highlight and the hit area all at once, centred on the glyph.
/// A card's controls are built from this one view, so the pause of a timer, the
/// close of a card and the three marks of a player are the same control in
/// every way that is seen - size, circle, highlight and place in the row.
struct NotchCircularIconButton: View {
    let symbol: String
    let title: String
    /// The button's box, which is also the circle's diameter.
    var side: CGFloat = 28
    /// Filled: the plate is lit in `tint` all the time, because the control
    /// holds something. Quiet: it lights when the pointer is on it.
    var filled = false
    var tint: Color = .white
    var disabled = false
    var selected = false
    /// Whether the mark grows under the pointer and dips under the press.
    ///
    /// A mark that ends a card keeps this off. The card it lives in is the thing
    /// that moves, and a card is a whole: a mark that scales on its own springs
    /// away from the card it belongs to, and a person pressing the way out of a
    /// card sees the mark leave its place a moment before the card goes. The
    /// press is still told - the plate lights and the mark dims - and the mark
    /// stays where the card put it.
    var lifts = true
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: side * 0.4, weight: .semibold))
                .foregroundStyle(filled ? tint : .white.opacity(hover || selected ? 0.95 : 0.65))
                .contentTransition(.symbolEffect(.replace))
                .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: symbol)
                .frame(width: side, height: side)
                .background(filled ? AnyShapeStyle(tint.opacity(0.22))
                                   : AnyShapeStyle(.white.opacity(hover || selected ? 0.12 : 0)), in: Circle())
                .contentShape(Circle())
        }
        // The style's own plate is a square of the same radius, which at a
        // square box is the same circle: press and hover light the one shape.
        .buttonStyle(NotchButtonStyle(cornerRadius: side / 2, lifts: lifts))
        .disabled(disabled)
        .onHover { hover = $0 }
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: hover)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The island's way to its sections, in its top row or on a page that
/// lays out its own top, while nothing floating beside the island offers it.
struct NotchSectionsButton: View {
    let action: () -> Void
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        NotchIconButton(symbol: "square.grid.2x2", title: FeatureStrings.notch(l10n.language).sectionsTitle, action: action)
    }
}

/// A short island puts the glyph beside its message; taller ones stack them.
/// Actions, when a page has a next step to offer, follow the message.
struct NotchEmptyView<Actions: View>: View {
    let symbol: String
    let message: String
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 12) {
                glyph
                label.multilineTextAlignment(.center).frame(maxWidth: 250)
                actions()
            }
            HStack(spacing: 14) {
                glyph
                VStack(alignment: .leading, spacing: 10) {
                    label.frame(maxWidth: 260, alignment: .leading)
                    actions()
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var glyph: some View {
        Image(systemName: symbol)
            .font(.system(size: 26, weight: .light))
            .foregroundStyle(.white.opacity(0.65))
            .frame(width: 56, height: 56)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .accessibilityHidden(true)
    }

    private var label: some View {
        Text(message)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension NotchEmptyView where Actions == EmptyView {
    init(symbol: String, message: String) {
        self.init(symbol: symbol, message: message) { EmptyView() }
    }
}

/// An empty page's next step, as a word on a pill. The step the page leads
/// to is filled, and any other stays plain beside it.
struct NotchPillButton: View {
    let title: String
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: prominent ? .semibold : .medium))
                .foregroundStyle(.white.opacity(prominent ? 1 : 0.7))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(height: 28)
                .background(.white.opacity(prominent ? 0.14 : 0), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 14))
    }
}

struct NotchArtwork: View {
    let image: NSImage?
    let size: CGFloat
    /// A player that sends no cover, as Firefox and Zen do, shows its own
    /// icon in its place, so the song still says where it plays.
    var source: RadialNowPlayingSnapshot? = nil

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else if let icon = source.flatMap(RadialNowPlayingApplication.icon(for:)) {
                Color.black.overlay {
                    Image(nsImage: icon).resizable().interpolation(.high).scaledToFit().padding(size * 0.14)
                }
            } else {
                Color.black.overlay {
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.3, weight: .light))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.19, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.19, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 0.5)
        }
        .accessibilityHidden(true)
    }
}

/// Items fill each column top to bottom and continue sideways, so a short
/// island scrolls to the side and never down. Whenever everything fits
/// without scrolling, the items read left to right instead, in rows of equal
/// cells across the full width, and a short last row sits centered. A rail
/// given `leastSpacing` closes its gaps toward it before it scrolls.
struct NotchRail<Item: Identifiable, Content: View>: View {
    let items: [Item]
    let rows: Int
    let itemWidth: CGFloat
    let width: CGFloat
    var spacing: CGFloat = 8
    var leastSpacing: CGFloat? = nil
    var rowSpacing: CGFloat = 8
    var scrollTarget: Item.ID? = nil
    @ViewBuilder let content: (Item) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var columns: Int { NotchLayout.railColumns(count: items.count, rows: rows) }
    private var starts: [Int] { Array(stride(from: 0, to: items.count, by: max(1, rows))) }
    private var rowStarts: [Int] { Array(stride(from: 0, to: items.count, by: max(1, columns))) }
    /// Nil while the rail scrolls.
    private var gap: CGFloat? {
        NotchLayout.railGap(columns: columns, itemWidth: itemWidth, spacing: spacing,
                            least: leastSpacing ?? spacing, width: width)
    }

    // Scroll to the column itself: its identity is known before lazy children
    // are created, including a target well outside the current viewport.
    private var targetColumn: Int? {
        guard let scrollTarget, let index = items.firstIndex(where: { $0.id == scrollTarget }) else { return nil }
        return index / max(1, rows) * max(1, rows)
    }

    var body: some View {
        if let gap {
            let cell = (width - CGFloat(max(0, columns - 1)) * gap) / CGFloat(max(1, columns))
            VStack(spacing: rowSpacing) {
                ForEach(rowStarts, id: \.self) { start in row(start, cell: cell, gap: gap) }
            }
        } else {
            ScrollViewReader { proxy in
                // Legacy scroll bars would take a row's worth of height; the
                // column cut at the edge is the cue that more follows.
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: spacing) {
                        ForEach(starts, id: \.self) { start in column(start).frame(width: itemWidth).id(start) }
                    }
                    .contentShape(Rectangle())
                }
                .scrollIndicators(.never)
                .notchScrollEdgeFade(.horizontal)
                .onAppear {
                    if let targetColumn { proxy.scrollTo(targetColumn, anchor: .center) }
                }
                .onChange(of: targetColumn) { _, target in
                    guard let target else { return }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                        proxy.scrollTo(target, anchor: .center)
                    }
                }
            }
        }
    }

    private func row(_ start: Int, cell: CGFloat, gap: CGFloat) -> some View {
        HStack(alignment: .top, spacing: gap) {
            ForEach(items[start..<min(items.count, start + max(1, columns))]) { item in
                content(item).frame(width: cell)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func column(_ start: Int) -> some View {
        VStack(spacing: rowSpacing) {
            ForEach(items[start..<min(items.count, start + max(1, rows))]) { item in
                content(item)
            }
        }
    }
}

private struct NotchGlassSurfaceKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var notchGlassSurface: Bool {
        get { self[NotchGlassSurfaceKey.self] }
        set { self[NotchGlassSurfaceKey.self] = newValue }
    }

    /// A page drawn in Settings to preview the island. It shows what the
    /// island shows but must leave the island's state and the keyboard alone.
    var notchSettingsPreview: Bool {
        get { self[NotchSettingsPreviewKey.self] }
        set { self[NotchSettingsPreviewKey.self] = newValue }
    }
}

private struct NotchSettingsPreviewKey: EnvironmentKey {
    static let defaultValue = false
}

private struct NotchBandEnvironmentKey: EnvironmentKey {
    static let defaultValue = NotchBand()
}

private struct NotchPageDisplayKey: EnvironmentKey {
    static let defaultValue: CGDirectDisplayID? = nil
}

extension EnvironmentValues {
    /// The display whose island window draws this view: the island's own window,
    /// or a copy's window on its own display. A window is built for one display
    /// and never moves, so this answer is fixed for everything the window draws
    /// and cannot change under an open menu.
    ///
    /// Every page a view opens names this display, so the page opens on the
    /// island the interaction happened on. `nil` is the island's own display,
    /// for a view drawn outside any island window.
    var notchPageDisplay: CGDirectDisplayID? {
        get { self[NotchPageDisplayKey.self] }
        set { self[NotchPageDisplayKey.self] = newValue }
    }
}

extension EnvironmentValues {
    /// The open island's top row, where the page's own controls go: beside
    /// the camera, or across the top of an island without one.
    var notchBand: NotchBand {
        get { self[NotchBandEnvironmentKey.self] }
        set { self[NotchBandEnvironmentKey.self] = newValue }
    }
}

/// Controls a page hands the island's top row. The island names no page, so
/// the row holds what the page needs at hand, and the island adds its own
/// around them: the way back on its leading side, an update or the pin on
/// its trailing side.
struct NotchBandItems {
    var leading: AnyView?
    var trailing: AnyView?
}

struct NotchBandKey: PreferenceKey {
    static var defaultValue = NotchBandItems()

    static func reduce(value: inout NotchBandItems, nextValue: () -> NotchBandItems) {
        let next = nextValue()
        if let leading = next.leading { value.leading = leading }
        if let trailing = next.trailing { value.trailing = trailing }
    }
}

extension View {
    /// Puts controls in the island's top row, beside the camera where they
    /// fit there. The page keeps their state: they are drawn from its body.
    /// Each call sets only its own sides, so an outer call leaves the other
    /// side to what the page inside it set.
    func notchBand<Leading: View, Trailing: View>(@ViewBuilder leading: () -> Leading,
                                                  @ViewBuilder trailing: () -> Trailing) -> some View {
        let leading = AnyView(leading()), trailing = AnyView(trailing())
        return transformPreference(NotchBandKey.self) { $0.leading = leading; $0.trailing = trailing }
    }

    func notchBand<Leading: View>(@ViewBuilder leading: () -> Leading) -> some View {
        let leading = AnyView(leading())
        return transformPreference(NotchBandKey.self) { $0.leading = leading }
    }

    func notchBand<Trailing: View>(@ViewBuilder trailing: () -> Trailing) -> some View {
        let trailing = AnyView(trailing())
        return transformPreference(NotchBandKey.self) { $0.trailing = trailing }
    }
}

/// The open island's top row: a page's controls on either side of the
/// camera, each side kept clear of it, or one row across an island without
/// one, its leading controls at the start and its trailing ones at the end.
struct NotchBandRow<Leading: View, Trailing: View>: View {
    let band: NotchBand
    /// A side a level reading covers for a moment: its controls stay in place
    /// and keep their state, out of sight and out of reach.
    var covered: HorizontalEdge? = nil
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 0) {
            side(covered == .leading) {
                HStack(spacing: 6) { leading() }
            }
            .frame(width: band.besideCamera ? band.side : nil, alignment: .leading)
            .frame(maxWidth: band.besideCamera ? nil : .infinity, alignment: .leading)
            Spacer(minLength: band.besideCamera ? 0 : 12)
            side(covered == .trailing) {
                HStack(spacing: 6) { trailing() }
            }
            .frame(width: band.besideCamera ? band.side : nil, alignment: .trailing)
            // Across the top the trailing controls take what they need first,
            // measured against the room the row has, so whatever has to give
            // way (the island's own marks first) is told how much there is.
            .layoutPriority(band.besideCamera ? 0 : 1)
        }
        .frame(height: band.height)
    }

    private func side<Content: View>(_ hidden: Bool, @ViewBuilder _ content: () -> Content) -> some View {
        content()
            .opacity(hidden ? 0 : 1)
            .allowsHitTesting(!hidden)
            .accessibilityHidden(hidden)
    }
}

/// The native host publishes the same path used by its animated mask. Keeping
/// this in canvas coordinates avoids scaling the glass's corners independently.
final class NotchBackdropPresentation: ObservableObject {
    @Published var contour = Path()
    @Published var usesGlass = false
    /// The camera strip's height in points, which the translucent background
    /// keeps black at every island height.
    @Published var stripHeight: CGFloat = 0
    @Published private(set) var fade = NotchGlassFade.open
    /// The menu bar a floating capsule leaves below itself, part of the
    /// surface height a fade is planned in.
    var floatingGap: CGFloat = 0

    /// Measured from the top edge, as the fade is planned: a floating
    /// capsule's contour starts below it and ends above the surface's bottom.
    var openness: Double { Double(fade.openness(atHeight: contourBottom + floatingGap)) }
    fileprivate var contourBottom: CGFloat { contour.boundingRect.isNull ? 0 : contour.boundingRect.maxY }

    /// How much of the resting black still lies beneath the glass. It lets go
    /// as the glass opens and is gone once the glass is fully open, so an
    /// opening never settles over a black that then vanishes at once.
    var restingBlack: Double { 1 - openness }

    /// Plans a resize from `start` to `end` from what is on screen now.
    func planFade(from start: CGFloat, to end: CGFloat, endsInGlass: Bool) {
        setFade(.plan(from: start, to: end, endsInGlass: endsInGlass,
                      current: usesGlass ? fade.openness(atHeight: start) : 0))
    }

    func openFully() { setFade(.open) }

    /// The fade follows the moving contour frame by frame; SwiftUI must not
    /// add an animation of its own on top.
    private func setFade(_ next: NotchGlassFade) {
        guard fade != next else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { fade = next }
    }
}

struct NotchBackdropShape: Shape {
    var contour: Path
    func path(in rect: CGRect) -> Path { contour }
}

struct NotchWindowBackground: View {
    @ObservedObject var presentation: NotchBackdropPresentation
    @AppStorage(DefaultsKey.notchLiquidGlassEnabled) private var glass = false
    @AppStorage(DefaultsKey.notchTranslucentBackground) private var translucent = false

    var body: some View {
        NotchSurfaceBackground(presentation: presentation, glass: glass, translucent: translucent)
    }
}

/// Keep the upper content dark and open the lower surface into a refractive lip.
struct NotchSurfaceBackground: View {
    @ObservedObject var presentation: NotchBackdropPresentation
    let glass: Bool
    var translucent = false
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var offersGlass: Bool {
#if compiler(>=6.2)
        if #available(macOS 26, *) { return glass && !reduceTransparency }
#endif
        return false
    }

    private var showsGlass: Bool { offersGlass && presentation.usesGlass }
    private var showsTranslucent: Bool {
        translucent && !offersGlass && presentation.usesGlass && !reduceTransparency
    }

    var body: some View {
        ZStack {
            // The black the island rests in stays beneath the glass until
            // the glass has opened, and the glass exists only while that
            // black lets it show, so the window's resizes at either end of a
            // transition happen in plain black.
            Color.black.opacity(showsGlass || showsTranslucent ? presentation.restingBlack : 1)
#if compiler(>=6.2)
            if #available(macOS 26, *), showsGlass, presentation.restingBlack < 1 {
                let shape = NotchBackdropShape(contour: presentation.contour)
                Color.clear
                    .glassEffect(.clear, in: shape)
                    .environment(\.appearsActive, true)
                    .materialActiveAppearance(.active)
                    .overlay {
                        LinearGradient(stops: Self.shade(openness: presentation.openness, contrast: contrast),
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: presentation.contourBottom)
                            .frame(maxHeight: .infinity, alignment: .top)
                            .mask(shape)
                    }
            }
#endif
            if showsTranslucent, presentation.restingBlack < 1 {
                translucentOrBlack
            }
        }
        .environment(\.colorScheme, .dark)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The dimming over the glass, from the top of the island to its lip. Near
    /// a black strip the lip closes up, so the last frames of a collapse
    /// already match the resting island.
    static func shade(openness: Double, contrast: ColorSchemeContrast) -> [Gradient.Stop] {
        (0...64).map { index in
            let t = Double(index) / 64
            return Gradient.Stop(
                color: .black.opacity(1 - openness * (contrast == .increased ? 0.10 : 0.45) * pow(t, 2.5)),
                location: t)
        }
    }
}

extension NotchSurfaceBackground {
    /// The system's behind-window blur while the island is open, black over
    /// the camera strip so every open state meets the housing as the resting
    /// island does. Reduce Transparency keeps it black.
    @ViewBuilder var translucentOrBlack: some View {
        if translucent, presentation.usesGlass, !reduceTransparency {
            let shape = NotchBackdropShape(contour: presentation.contour)
            let height = presentation.contourBottom
            let stops = NotchTranslucentTint.stops(height: height, stripHeight: presentation.stripHeight,
                                                   openness: presentation.openness,
                                                   increasedContrast: contrast == .increased)
                .map { Gradient.Stop(color: .black.opacity($0.opacity), location: $0.location) }
            // The blur covers only the island's box. Its mask image is drawn
            // again on every frame of a resize, and at the stage's size it
            // would be as large as the largest display.
            let box = presentation.contour.boundingRect.integral
            ZStack(alignment: .topLeading) {
                if !box.isNull, box.width > 0, box.height > 0 {
                    NotchTranslucentMaterial(contour: presentation.contour.offsetBy(dx: -box.minX, dy: -box.minY).cgPath)
                        .frame(width: box.width, height: box.height)
                        .padding(EdgeInsets(top: box.minY, leading: box.minX, bottom: 0, trailing: 0))
                }
                LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
                    .frame(height: height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .mask(shape)
            }
        } else {
            Color.black
        }
    }
}

/// `NSVisualEffectView` blurs behind the window only inside its mask image,
/// so the mask follows the island's contour as it animates.
private struct NotchTranslucentMaterial: NSViewRepresentable {
    let contour: CGPath

    func makeNSView(context: Context) -> NotchTranslucentView {
        let view = NotchTranslucentView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ view: NotchTranslucentView, context: Context) {
        view.contour = contour
    }
}

private final class NotchTranslucentView: NSVisualEffectView {
    var contour: CGPath? {
        didSet { if contour != oldValue { updateMask() } }
    }

    override var isFlipped: Bool { true }

    /// The view follows the island's box, so each new size gets its mask at
    /// once. Without one the whole view would blur.
    override func setFrameSize(_ newSize: NSSize) {
        let resized = newSize != frame.size
        super.setFrameSize(newSize)
        if resized { updateMask() }
    }

    private func updateMask() {
        guard let contour, bounds.width > 0, bounds.height > 0 else {
            maskImage = nil
            return
        }
        maskImage = NSImage(size: bounds.size, flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(contour)
            context.setFillColor(.black)
            context.fillPath()
            return true
        }
    }
}

/// The mark a section wears, in one view, at the size the surface asks for.
///
/// Most sections wear the SF Symbol the section has always carried. Splash
/// reuses Claude's mark from the AI Agents page — the same menu-bar artwork or
/// app icon, with the same sparkle fallback when the Claude app is unavailable.
/// The same view is used by the card, the gallery's tile, the page's empty state,
/// and the collapsed strip, so Splash has one mark everywhere.
struct NotchSectionMark: View {
    let module: NotchModule
    /// The size of the mark, which the surface names: a card's title line, a
    /// gallery's tile, a page's empty state.
    var size: CGFloat
    /// The colour, where the surface has one of its own. `nil` leaves a section
    /// mark in its provider's own colour, as with Splash's warm orange Claude mark;
    /// ordinary SF Symbols use the tint the gallery's tiles wear.
    var tint: Color? = nil

    /// The gap a surface leaves between a mark and the name beside it, or under
    /// it: one number for every surface, because the mark is drawn with a margin
    /// of its own and a gap chosen per surface is a mark that sits tight in one
    /// place and loose in another.
    static let titleGap: CGFloat = NotchLayout.sectionMarkTitleGap

    /// The side a mark of this module is drawn at. The Codex knot is drawn
    /// larger than the type size it is asked for, because its artwork keeps a
    /// margin of its own; a surface that reserves only the type size gives the
    /// knot less room than it takes, and the overhang eats into the gap the
    /// surface left for it. Reserving what is drawn keeps the gap the surface's
    /// own, at every size and in every surface.
    static func side(size: CGFloat, module: NotchModule) -> CGFloat {
        module == .splash ? size * AgentProvider.claude.markScale : size
    }

    var body: some View {
        let side = Self.side(size: size, module: module)
        Group {
            if module == .splash {
                NotchAgentMark(provider: .claude, size: size, tint: nil)
                    .frame(width: side, height: side)
            } else {
                Image(systemName: module.symbol)
                    .font(.system(size: size, weight: .medium))
                    .foregroundStyle(tint ?? module.dashboardTint)
                    .frame(width: side, height: side)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Controls on the glass shell use quiet translucent fills, leaving the
/// refraction to the island rather than stacking separate glass lenses.
struct NotchControlSurface: ViewModifier {
    let cornerRadius: CGFloat
    var selected = false
    var interactive = true
    /// How much white the card's fill is over the island's black. A dashboard
    /// section asks for more than a control, so its cards separate from the
    /// surface and from each other; the default keeps every other card as it is.
    var fillOpacity: CGFloat = 0.065
    @AppStorage(DefaultsKey.notchLiquidGlassEnabled) private var glass = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.notchGlassSurface) private var glassSurface

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Group {
            if glassSurface {
                content
                    .background(.white.opacity(selected ? 0.11 : fillOpacity * 0.7), in: shape)
                    .overlay {
                        shape.strokeBorder(.white.opacity(selected ? 0.16 : 0.065), lineWidth: 0.5)
                            .allowsHitTesting(false)
                    }
            } else {
#if compiler(>=6.2)
                if #available(macOS 26, *), glass, !reduceTransparency {
                    content.background(.white.opacity(selected ? 0.12 : fillOpacity), in: shape)
                        .glassEffect(.regular.interactive(interactive), in: shape)
                } else {
                    content.background(.white.opacity(selected ? 0.12 : fillOpacity), in: shape)
                }
#else
                content.background(.white.opacity(selected ? 0.12 : fillOpacity), in: shape)
#endif
            }
        }
        .overlay {
            shape.strokeBorder(.white.opacity(contrast == .increased ? 0.5 : 0), lineWidth: 0.75)
                .allowsHitTesting(false)
        }
    }
}

/// One entry of a native menu popped up from a SwiftUI control.
struct NotchMenuItem {
    let title: String
    var checked = false
    var symbol: String? = nil
    var enabled = true
    var action: () -> Void = {}

    /// A line between groups of entries.
    static let separator = NotchMenuItem(title: "")
    var isSeparator: Bool { title.isEmpty }
}

/// A control SwiftUI draws in full that pops up a native menu. `Menu`
/// cannot do this: its borderless style turns the label into a pop-up
/// button title, one line cut with an ellipsis, images moved to the front
/// and frames ignored, so anything but a lone glyph loses its shape.
struct NotchMenuButton<Label: View>: View {
    let title: String
    let items: [NotchMenuItem]
    var cornerRadius: CGFloat = 6
    @ViewBuilder let label: () -> Label
    @State private var anchor = NotchMenuAnchor()

    var body: some View {
        Button { anchor.popUp(items) } label: { label() }
            .buttonStyle(NotchButtonStyle(cornerRadius: cornerRadius, lifts: false))
            .background(NotchMenuAnchorView(anchor: anchor))
            .accessibilityLabel(title)
    }
}

/// The way back in the island's top row. It names where it is, as a title
/// did above a detail before the island stopped naming its pages.
struct NotchBandBackButton: View {
    let title: String
    let action: () -> Void
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 7)
            .frame(height: 28)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 9))
        .help(l10n.s.obBack)
        .accessibilityLabel(l10n.s.obBack)
        .accessibilityValue(title)
    }
}

/// What a menu in the island's top row reads: its current choice, cut to the
/// room its side leaves, with the chevron that says a list opens from it.
struct NotchBandMenuLabel: View {
    let title: String
    var symbol: String? = nil
    var truncation: Text.TruncationMode = .tail

    var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol).foregroundStyle(.white.opacity(0.55))
            }
            Text(title).lineLimit(1).truncationMode(truncation)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white.opacity(0.85))
        .padding(.horizontal, 7)
        .frame(height: 28)
        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

/// A chooser whose current choice reads in full: up to two centred lines, or
/// one line cut in the middle, with the list as a native menu below it.
struct NotchDeviceMenu: View {
    let title: String
    let current: String
    var width: CGFloat = 100
    var lines = 2
    var alignment: TextAlignment = .center
    let items: [NotchMenuItem]

    var body: some View {
        NotchMenuButton(title: title, items: items) {
            Text("\(current) \(Image(systemName: "chevron.down"))")
                .font(.system(size: 10, weight: .medium))
                .lineLimit(lines)
                .multilineTextAlignment(alignment)
                .truncationMode(lines > 1 ? .tail : .middle)
                .foregroundStyle(.secondary)
                .frame(maxWidth: width, alignment: frameAlignment)
                .padding(.horizontal, 4)
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .help(current)
        .accessibilityValue(current)
    }

    private var frameAlignment: Alignment {
        switch alignment {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }
}

/// Owns the native menu's targets while it is up and remembers the view it
/// pops up from. Menu tracking keeps the island open on its own.
final class NotchMenuAnchor: NSObject {
    fileprivate weak var view: NSView?
    private var actions: [() -> Void] = []

    func popUp(_ items: [NotchMenuItem]) {
        guard let view else { return }
        actions = items.map(\.action)
        let menu = NSMenu()
        menu.autoenablesItems = false
        // The island is dark whatever the system is, so its menus are too.
        menu.appearance = NSAppearance(named: .darkAqua)
        for (index, item) in items.enumerated() {
            guard !item.isSeparator else { menu.addItem(.separator()); continue }
            let entry = NSMenuItem(title: item.title, action: #selector(choose(_:)), keyEquivalent: "")
            entry.target = self
            entry.tag = index
            entry.state = item.checked ? .on : .off
            entry.isEnabled = item.enabled
            if let symbol = item.symbol {
                entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            }
            menu.addItem(entry)
        }
        // A menu whose top lands on the menu bar's edge opens scrolled past its
        // first entry, so a button against the bar opens it a little below.
        var location = NSPoint.zero
        if let window = view.window, let screen = window.screen {
            let bottom = window.convertPoint(toScreen: view.convert(location, to: nil)).y
            let edge = screen.visibleFrame.maxY - 3
            if bottom > edge { location.y -= bottom - edge }
        }
        menu.popUp(positioning: nil, at: location, in: view)
    }

    @objc private func choose(_ sender: NSMenuItem) {
        guard actions.indices.contains(sender.tag) else { return }
        actions[sender.tag]()
    }
}

private struct NotchMenuAnchorView: NSViewRepresentable {
    let anchor: NotchMenuAnchor

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        anchor.view = nsView
    }
}

extension NSAlert {
    /// A SwiftUI alert or confirmation dialog hangs from the island as a
    /// sheet, which moves and reskins the borderless surface. Inside the
    /// island a tool asks the same question on its own, just above it, like
    /// the Scratchpad page does, and the island gets the keyboard back after.
    static func confirmAboveIsland(_ title: String, message: String, action: String,
                                   destructive: Bool, cancel: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: action).hasDestructiveAction = destructive
        // Escape cancels in every language, like the dialog's cancel role.
        alert.addButton(withTitle: cancel).keyEquivalent = "\u{1b}"
        return alert.runAboveIsland() == .alertFirstButtonReturn
    }

    private func runAboveIsland() -> NSApplication.ModalResponse {
        let island = NotchService.shared.presentationWindow
        var observers: [NSObjectProtocol] = []
        if let island {
            // The modal session puts the alert at the modal panel level, below
            // the island, and puts it back there when it activates the app or
            // makes the alert key. Raise it once running and after each of those.
            let level = NSWindow.Level(rawValue: island.level.rawValue + 1)
            let alertWindow = window
            let raise: (Notification) -> Void = { _ in alertWindow.level = level }
            observers = [NSWindow.didBecomeKeyNotification, NSApplication.didBecomeActiveNotification].map {
                NotificationCenter.default.addObserver(forName: $0, object: nil, queue: .main, using: raise)
            }
            DispatchQueue.main.async { alertWindow.level = level }
        }
        NSApp.activate(ignoringOtherApps: true)
        let response = runModal()
        observers.forEach(NotificationCenter.default.removeObserver)
        // A closed island declines key status, so this only returns to an open one.
        if let island, island.isVisible { island.makeKey() }
        return response
    }
}

extension NSSavePanel {
    /// Runs an open or save panel from inside the island just above it, like
    /// `NSAlert.confirmAboveIsland`: an application-modal panel would open
    /// below the island, and a sheet would move and reskin its surface.
    func runAboveIsland() -> NSApplication.ModalResponse {
        let island = NotchService.shared.presentationWindow
        var observers: [NSObjectProtocol] = []
        if let island {
            // The modal session resets the level when it activates the app or
            // makes the panel key. Raise it once running and after each reset.
            let level = NSWindow.Level(rawValue: island.level.rawValue + 1)
            let raise: (Notification) -> Void = { [weak self] _ in self?.level = level }
            observers = [NSWindow.didBecomeKeyNotification, NSApplication.didBecomeActiveNotification].map {
                NotificationCenter.default.addObserver(forName: $0, object: nil, queue: .main, using: raise)
            }
            DispatchQueue.main.async { [weak self] in self?.level = level }
        }
        NSApp.activate(ignoringOtherApps: true)
        let response = runModal()
        observers.forEach(NotificationCenter.default.removeObserver)
        // A closed island declines key status, so this only returns to an open one.
        if let island, island.isVisible { island.makeKey() }
        return response
    }
}

// MARK: - The line of what a metric has measured

/// The recent shape of one measure, in the height of a thumb: the line the
/// dashboard's metric cards draw under each figure.
///
/// The line is drawn from what was measured, and from nothing else. A period
/// before the app was measuring has no line, and no shape is invented to fill
/// it; a card with nothing to draw shows a quiet rule and its card says why.
struct NotchSparkline: View {
    /// The measurements, oldest first.
    let values: [Double]
    /// The line's colour, which belongs to the metric and not to what the
    /// figure reads: a metric whose line is its own colour can still show a
    /// figure out of bounds.
    let tint: Color
    var height: CGFloat = 22
    var lineWidth: CGFloat = 1.5
    /// The room kept at the top and bottom, so a peak and a trough are both
    /// seen as the line's own thickness.
    var padding: CGFloat = 2

    var body: some View {
        GeometryReader { proxy in
            let line = NotchSparklineGeometry.linePath(
                NotchSparklineGeometry.points(values, in: proxy.size, padding: padding,
                                              scale: NotchSparklineGeometry.scale(of: [values])))
            ZStack {
                if hasLine, let scale = NotchSparklineGeometry.scale(of: [values]) {
                    NotchSparklineGeometry.areaPath(
                        NotchSparklineGeometry.points(values, in: proxy.size, padding: padding, scale: scale),
                        in: proxy.size)
                        .fill(tint.opacity(0.22))
                    line
                        .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                } else {
                    // Nothing measured: the place where the line will go.
                    Path { path in
                        let y = (proxy.size.height - padding * 2) / 2 + padding
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                    }
                    .stroke(tint.opacity(0.25),
                            style: StrokeStyle(lineWidth: 1, dash: [2, 3], dashPhase: 1))
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private var hasLine: Bool { values.count > 1 && values.allSatisfy(\.isFinite) }
}

/// The geometry a sparkline draws with, shared by a chart of one line and a
/// chart of two.
///
/// One line of code decides where every measurement of every chart sits, so a
/// card of one line and a card of two are drawn by the same rule and a chart
/// cannot drift into a shape of its own. A scale is asked for the whole chart,
/// which is what lets two lines of one card be compared by eye: the highest
/// measurement of the card is the top of the drawing and the lowest is the
/// bottom, so a line above the other is the one that is really higher, and not
/// the one whose own numbers are drawn to fill the space.
enum NotchSparklineGeometry {
    /// The scale of a chart: the lowest and highest measurement of every line it
    /// draws, ignoring the readings that are not numbers. Nil when no line in
    /// the chart has a measurement in it.
    static func scale(of series: [[Double]]) -> (low: Double, high: Double)? {
        let real = series.flatMap { $0 }.filter(\.isFinite)
        guard let low = real.min(), let high = real.max() else { return nil }
        return (low, high)
    }

    /// Each measurement's height from the top of the drawing: the highest of the
    /// chart's measurements at 0, the lowest at 1. A series that never moves, or
    /// a chart whose measurements are all one number, sits in the middle, which
    /// is the honest drawing of a flat run.
    static func heights(_ values: [Double], _ scale: (low: Double, high: Double)?) -> [CGFloat] {
        guard let scale, scale.high - scale.low > 1e-9, values.count > 1 else {
            return Array(repeating: 0.5, count: values.count)
        }
        return values.map { CGFloat((scale.high - $0) / (scale.high - scale.low)) }
    }

    /// Each measurement's place, spread across the width by the count of the
    /// line it belongs to, so a line of its own readings reaches both ends of
    /// the chart. A line of one measurement has no line to draw, and answers the
    /// two points of the quiet middle, as an empty chart does.
    static func points(_ values: [Double], in size: CGSize, padding: CGFloat,
                       scale: (low: Double, high: Double)?) -> [CGPoint] {
        let heights = heights(values, scale)
        guard heights.count > 1 else {
            let y = (size.height - padding * 2) / 2 + padding
            return [CGPoint(x: 0, y: y), CGPoint(x: size.width, y: y)]
        }
        let step = size.width / CGFloat(heights.count - 1)
        let span = size.height - padding * 2
        return heights.enumerated().map { index, height in
            CGPoint(x: CGFloat(index) * step, y: padding + height * span)
        }
    }

    /// The line, curved through the midpoints of the measurements so a series of
    /// samples reads as a shape and not as a fence.
    static func linePath(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 2 else {
            if points.count > 1 { path.addLine(to: points[points.count - 1]) }
            return path
        }
        for index in 1..<points.count {
            let previous = points[index - 1]
            let current = points[index]
            let middle = CGPoint(x: (previous.x + current.x) / 2, y: (previous.y + current.y) / 2)
            path.addQuadCurve(to: middle, control: previous)
            path.addQuadCurve(to: current, control: current)
        }
        return path
    }

    /// The soft ground under a line, its own tint and much fainter.
    static func areaPath(_ points: [CGPoint], in size: CGSize) -> Path {
        var path = linePath(points)
        guard let last = points.last, let first = points.first else { return path }
        path.addLine(to: CGPoint(x: last.x, y: size.height))
        path.addLine(to: CGPoint(x: first.x, y: size.height))
        path.closeSubpath()
        return path
    }
}

/// Two lines in one chart, on one scale.
///
/// A card that measures shows two things at once: the figure the app measures
/// over a window of readings, and the engine's own average. Two charts in a
/// card this size would be two unreadable ones, so the two lines share a chart
/// and its scale, and each keeps its own colour. There is no legend and the
/// lines are not named in words: the card names the metric above them, and the
/// two figures above the chart are the two lines, in the card's own order.
///
/// A line of its own is drawn only where it has measurements: a metric the
/// server does not answer leaves its line away, and the other line keeps
/// drawing, which is a gap and not an invented shape.
struct NotchDualSparkline: View {
    /// The measurements of each line, oldest first.
    let primary: [Double]
    let secondary: [Double]
    /// The lines' colours, which belong to the two figures and not to how the
    /// figures read: a line keeps its colour as its figure turns green or red.
    let primaryTint: Color
    let secondaryTint: Color
    var height: CGFloat = 22
    var lineWidth: CGFloat = 1.5
    var padding: CGFloat = 2
    /// The ground under each line, fainter than the line above it.
    var fillOpacity: Double = 0.16

    var body: some View {
        GeometryReader { proxy in
            let scale = NotchSparklineGeometry.scale(of: [primary, secondary])
            let leading = line(secondary, in: proxy.size, scale: scale, tint: secondaryTint)
            let trailing = line(primary, in: proxy.size, scale: scale, tint: primaryTint)
            ZStack {
                if scale == nil {
                    // Nothing measured on either line: the place where the
                    // lines will go.
                    Path { path in
                        let y = (proxy.size.height - padding * 2) / 2 + padding
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                    }
                    .stroke(primaryTint.opacity(0.25),
                            style: StrokeStyle(lineWidth: 1, dash: [2, 3], dashPhase: 1))
                } else {
                    leading
                    trailing
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    /// One line of the chart, and its ground: nothing is drawn for a line with
    /// one measurement or none, which is a gap in the chart.
    private func line(_ values: [Double], in size: CGSize,
                      scale: (low: Double, high: Double)?, tint: Color) -> some View {
        let points = NotchSparklineGeometry.points(values, in: size, padding: padding, scale: scale)
        return ZStack {
            if values.count > 1, values.allSatisfy(\.isFinite) {
                NotchSparklineGeometry.areaPath(points, in: size).fill(tint.opacity(fillOpacity))
                NotchSparklineGeometry.linePath(points)
                    .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            }
        }
    }
}
