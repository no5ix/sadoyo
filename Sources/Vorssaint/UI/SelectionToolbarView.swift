// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The floating bar itself: a compact trigger that opens into the full action
/// row after a short hover, or the AI action's answer while the user reads it.
///
/// It lives in a non-activating panel, so pressing a button never pulls focus
/// out of the application the selection belongs to. The bar tells the service
/// when the pointer is over it, which is what pauses the auto-hide, and when it
/// expands, which is what makes the panel grow to fit.
struct SelectionToolbarView: View {
    @ObservedObject var service: SelectionToolbarService
    @State private var hoverWork: DispatchWorkItem?

    private var text: SelectionToolbarStrings { FeatureStrings.selectionToolbar(L10n.shared.language) }

    var body: some View {
        Group {
            if let result = service.presentedResult {
                resultView(result)
            } else if service.isBarExpanded {
                expandedBar
            } else {
                compactTrigger
            }
        }
        .padding(SelectionToolbarSupport.barPadding)
        .background(barBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onHover { hovering in
            service.setHovering(hovering)
        }
    }

    // MARK: - Compact trigger

    private var compactTrigger: some View {
        Button {
            expand()
        } label: {
            Image(systemName: "puzzlepiece.extension.fill")
                .font(.system(size: 17))
                .frame(width: SelectionToolbarSupport.buttonSize,
                       height: SelectionToolbarSupport.buttonSize)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                startExpandTimer()
            } else {
                cancelExpandTimer()
            }
        }
        .accessibilityLabel(text.showActions)
    }

    private func startExpandTimer() {
        cancelExpandTimer()
        let work = DispatchWorkItem { expand() }
        hoverWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + SelectionToolbarSupport.expandHoverDelay,
                                      execute: work)
    }

    private func cancelExpandTimer() {
        hoverWork?.cancel()
        hoverWork = nil
    }

    private func expand() {
        cancelExpandTimer()
        withAnimation(.easeOut(duration: 0.18)) {
            service.isBarExpanded = true
        }
        // The panel grows once SwiftUI has laid the wider row out.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            service.resizeToFit()
        }
    }

    // MARK: - Expanded row

    private var expandedBar: some View {
        HStack(spacing: SelectionToolbarSupport.buttonGap) {
            actionGroup {
                toolbarButton(text.copy, symbol: "doc.on.doc") {
                    service.perform(.copy)
                }
                toolbarButton(text.cut, symbol: "scissors") {
                    service.perform(.cut)
                }
                toolbarButton(text.openLink, symbol: "arrow.up.right.square") {
                    service.perform(.openLink)
                }
            }
            separator
            actionGroup {
                ForEach(SelectionToolbarSupport.aiPresets) { preset in
                    toolbarButton(preset.label, symbol: preset.symbol) {
                        service.perform(.ai(preset))
                    }
                }
            }
            separator
            actionGroup {
                ForEach(SelectionToolbarSupport.webProviders) { provider in
                    toolbarButton(provider.label, symbol: provider.symbol) {
                        service.perform(.web(provider))
                    }
                }
            }
        }
        .fixedSize()
    }

    private func actionGroup<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: SelectionToolbarSupport.buttonGap) { content() }
    }

    private var separator: some View {
        Rectangle()
            .fill(Color.secondary.opacity(0.35))
            .frame(width: SelectionToolbarSupport.separatorWidth,
                   height: 19.2)
            .padding(.horizontal, SelectionToolbarSupport.separatorMargin)
    }

    private func toolbarButton(_ label: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15))
                .frame(width: SelectionToolbarSupport.buttonSize,
                       height: SelectionToolbarSupport.buttonSize)
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private var barBackground: some View {
        // The bar reads as a solid pill in both appearances, matching the
        // original's rounded, shadowed strip.
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(.regularMaterial)
    }

    // MARK: - AI result

    private func resultView(_ result: SelectionToolbarService.PresentedAIResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(result.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    service.dismissResult()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(text.closeResult)
            }
            if let error = result.error {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .lineLimit(4)
            } else if let resultText = result.text {
                ScrollView {
                    Text(resultText)
                        .font(.callout)
                        .textSelection(.enabled)
                        .frame(maxWidth: 360, alignment: .leading)
                }
                .frame(maxHeight: 160)
                Button {
                    service.copyResult(resultText)
                    service.dismissResult()
                } label: {
                    Label(text.copyResult, systemImage: "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .frame(minWidth: 240)
    }
}
