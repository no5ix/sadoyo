// Adapted from Talkify by Tornike Gomareli.
// Copyright (c) 2026 Tornike Gomareli. Licensed under the MIT License.
// See ThirdPartyNotices/Talkify-MIT-LICENSE.

import AppKit
import SwiftUI

/// Places words at their ideal widths. Overflow clips the oldest words as one
/// line, rather than compressing each token into its own ellipsis.
private struct TalkifyRecentDraftLineLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let content = contentSize(subviews)
        return CGSize(width: proposal.width ?? content.width, height: proposal.height ?? content.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let contentWidth = sizes.reduce(CGFloat.zero) { $0 + $1.width }
        var x = bounds.width > 0 && contentWidth > bounds.width
            ? bounds.maxX - contentWidth
            : bounds.midX - contentWidth / 2
        for (subview, size) in zip(subviews, sizes) {
            subview.place(
                at: CGPoint(x: x, y: bounds.midY - size.height / 2),
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
            x += size.width
        }
    }

    private func contentSize(_ subviews: Subviews) -> CGSize {
        subviews.reduce(into: CGSize.zero) { result, subview in
            let size = subview.sizeThatFits(.unspecified)
            result.width += size.width
            result.height = max(result.height, size.height)
        }
    }
}

/// Talkify's 24-point live draft: eight words in its original fixed surface,
/// and as many of the newest words as fit once the island reports a wider row.
/// New words enter from the trailing edge; words pushed out of the window leave
/// through the leading edge. Volatile corrections update in place without
/// restarting the motion.
struct TalkifyRecentDraftText: View {
    private static let pointSize: CGFloat = 24

    let committed: String
    let volatile: String
    var scale: CGFloat = 1
    /// The live-draft text follows the same colors as the selected Glow palette.
    var palette: TalkifyHUDPalette = .intelligence
    /// The width the island gives this row. Zero keeps Talkify's fixed, eight
    /// word window; a wider HUD draws more of the draft, not wider words.
    var availableWidth: CGFloat = 0

    private var textColors: [Color] {
        palette.glowColors
    }

    /// The font the tokens are drawn in, measured for the width budget.
    private var draftFont: NSFont {
        NSFont.systemFont(ofSize: Self.pointSize * scale, weight: .medium)
    }

    @State private var lastWindow: TalkifyRecentDraftWindow?

    private var window: TalkifyRecentDraftWindow {
        TalkifyRecentDraftWindow(
            committed: committed,
            volatile: volatile,
            maxTokens: TalkifyLiveDraftFitting.tokenLimit(
                committed: committed,
                volatile: volatile,
                font: draftFont,
                availableWidth: availableWidth
            )
        )
    }

    var body: some View {
        let window = self.window
        let advances = lastWindow.map(window.advances(from:)) ?? false
        tinted(line(window))
            .animation(advances ? .easeOut(duration: 0.14) : nil, value: window.visibleTokens.map(\.id))
            .onChange(of: window) { _, newValue in
                lastWindow = newValue
            }
    }

    @ViewBuilder
    private func tinted(_ line: some View) -> some View {
        // The gradient must take the row's proposed width before the mask is
        // applied. Otherwise SwiftUI sizes the gradient to the mask's intrinsic
        // text width, so a wider HUD still clips the draft at its old width.
        GeometryReader { geometry in
            LinearGradient(colors: textColors, startPoint: .leading, endPoint: .trailing)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .mask {
                    line
                        .frame(width: geometry.size.width, height: geometry.size.height)
                }
        }
    }

    private func line(_ window: TalkifyRecentDraftWindow) -> some View {
        TalkifyRecentDraftLineLayout {
            ForEach(window.visibleTokens) { token in
                Text(token.text)
                    .font(.system(size: Self.pointSize * scale, weight: .medium))
                    .foregroundStyle(.white)
                    .shadow(color: palette.accentColor.opacity(0.28), radius: 5, y: 0)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }
}
