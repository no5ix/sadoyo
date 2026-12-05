// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The pill itself: a 41.6 point trigger that grows into the bar of actions
/// under the pointer.
///
/// The sizes are the spoon's, in points: a 41.6 bar, 30.4 buttons, a 3.2 gap,
/// 4.8 of padding, a 9.6 corner. They stay literal because the window frame
/// the service computed with them has to match what is drawn inside it, and a
/// rounded number here would leave the bar clipped by its own window.
///
/// Hover is reported to the service, which owns the 0.6 second expansion and
/// the three second countdown: the pill's window frame has to grow with the
/// bar, and that is a decision about a window, not about a view.
struct SelectionToolbarPillView: View {
    let content: SelectionToolbarSupport.Content
    let text: SelectionToolbarStrings
    let onHover: (Bool) -> Void
    let onAction: (String) -> Void
    let onCompactTap: () -> Void

    private static let cornerRadius: CGFloat = 9.6
    private static let buttonSpacing: CGFloat = 3.2
    private static let padding: CGFloat = 4.8
    private static let barSide: CGFloat = 41.6
    private static let buttonSide: CGFloat = 30.4
    private static let iconSize: CGFloat = 17.6

    var body: some View {
        Group {
            if content.expanded {
                expandedBar
            } else {
                compactTrigger
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onHover { hovering in
            onHover(hovering)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(text.compactTitle)
    }

    private var compactTrigger: some View {
        Button(action: onCompactTap) {
            Image(systemName: "cursorarrow.click.2")
                .font(.system(size: Self.iconSize))
                .frame(width: Self.barSide, height: Self.barSide)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(text.compactTitle)
        .accessibilityLabel(text.compactTitle)
        .background(barBackground)
    }

    private var expandedBar: some View {
        HStack(spacing: Self.buttonSpacing) {
            ForEach(Array(visibleGroups.enumerated()), id: \.offset) { index, group in
                if index > 0 {
                    Rectangle()
                        .fill(Color.primary.opacity(0.18))
                        .frame(width: 1, height: 19.2)
                }
                ForEach(group) { action in
                    Button(action: { onAction(action.id) }) {
                        Image(systemName: action.symbol)
                            .font(.system(size: Self.iconSize))
                            .frame(width: Self.buttonSide, height: Self.buttonSide)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(text.label(forAction: action.id))
                    .accessibilityLabel(text.label(forAction: action.id))
                }
            }
        }
        .padding(Self.padding)
        .frame(height: Self.barSide)
        .background(barBackground)
    }

    /// The groups that have buttons. Separators are drawn between these, so a
    /// section the user switched off leaves no gap behind.
    private var visibleGroups: [[SelectionToolbarSupport.Action]] {
        content.groups.filter { !$0.isEmpty }
    }

    private var barBackground: some View {
        RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
            .fill(.regularMaterial)
            .overlay(
                RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
            )
    }
}

extension SelectionToolbarStrings {
    /// The label of one bar button, for its help tag and its accessibility
    /// label.
    ///
    /// The app's own actions use the page's words. A prompt carries the label
    /// the spoon gave it, and a web search carries the name of the site it
    /// opens: both are notation, like a keycap, and a translated button whose
    /// destination you can no longer read is a worse button.
    func label(forAction id: String) -> String {
        switch id {
        case SelectionToolbarSupport.copyActionID: return copy
        case SelectionToolbarSupport.cutActionID: return cut
        case SelectionToolbarSupport.openLinkActionID: return openLink
        case SelectionToolbarSupport.aiMenuActionID: return aiMenu
        default:
            if let prompt = SelectionToolbarSupport.prompt(forAction: id) { return prompt.label }
            if SelectionToolbarSupport.isWebAction(id) { return String(id.dropFirst("web.".count)) }
            return compactTitle
        }
    }
}
