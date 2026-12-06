// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The AI surface: a provider, then a prompt, then the answer.
///
/// Three steps in one window, driven by `SelectionToolbarAIModel`, which the
/// service owns. The view chooses nothing: it lists what the service decided
/// to list, and reports a tap. Which providers are enabled, which prompts
/// exist, what the request was and what came back are all the service's and
/// the pure layer's, so a test can pin them without a window.
struct SelectionToolbarAIView: View {
    let model: SelectionToolbarAIModel
    let text: SelectionToolbarStrings
    let onProvider: (UUID) -> Void
    let onPrompt: (String) -> Void
    let onCopy: () -> Void
    let onReplace: () -> Void
    let onRetry: () -> Void
    let onClose: () -> Void

    private static let width: CGFloat = 420
    private static let maxHeight: CGFloat = 300

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Divider()
            content
            footer
        }
        .padding(14)
        .frame(width: Self.width)
        .frame(maxHeight: Self.maxHeight, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(text.title)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
            Text(text.aiMenu).font(.system(size: 12, weight: .semibold))
            Spacer(minLength: 8)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help(text.cancelAction)
            .accessibilityLabel(text.cancelAction)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model {
        case .providers(let providers):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(providers) { provider in
                    Button(action: { onProvider(provider.id) }) {
                        HStack(spacing: 8) {
                            Image(systemName: "server.rack")
                            Text(provider.name)
                            Spacer(minLength: 8)
                            Text(provider.model)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.bordered)
                }
            }
        case .prompts(let provider, let prompts):
            VStack(alignment: .leading, spacing: 6) {
                Text("\(text.modelTitle): \(provider.model)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                ForEach(prompts, id: \.id) { prompt in
                    Button(action: { onPrompt(prompt.id) }) {
                        HStack(spacing: 8) {
                            Image(systemName: prompt.symbol)
                            Text(prompt.label)
                            Spacer(minLength: 8)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.bordered)
                }
            }
        case .working(let providerName):
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(text.loadingText)
                    .font(.system(size: 12))
                Spacer(minLength: 8)
                Text(providerName)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        case .result(let answer, let providerName, let modelName, let restored):
            VStack(alignment: .leading, spacing: 6) {
                ScrollView {
                    Text(answer.isEmpty ? text.emptyResultText : answer)
                        .font(.system(size: 12))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 180, alignment: .top)
                Text(restored
                     ? "\(providerName) · \(modelName) · \(text.clipboardRestoreFooter)"
                     : "\(providerName) · \(modelName)")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .failed(let reason):
            VStack(alignment: .leading, spacing: 6) {
                Text(reason)
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Text(text.webFallbackFooter)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .handedOff(let destination, let reason, let pasted):
            // The rule answered: the provider did not, and the page did. The
            // panel names the provider's failure, the page it opened, and what
            // is left for the user, because a browser that opens slower than
            // the paste leaves the prompt sitting on the clipboard.
            VStack(alignment: .leading, spacing: 6) {
                Text(reason)
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Image(systemName: "safari")
                    Text("\(text.webFallbackOpened) \(destination)")
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Text(pasted ? text.webFallbackSent : text.webFallbackPasteHint)
                    .font(.system(size: 12))
                    .fixedSize(horizontal: false, vertical: true)
                Text(text.webFallbackFooter)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var footer: some View {
        HStack(spacing: 8) {
            switch model {
            case .result(let answer, _, _, _) where !answer.isEmpty:
                Button(text.copy, action: onCopy)
                Button(text.replaceModeTitle, action: onReplace)
                Spacer(minLength: 8)
                Button(text.cancelAction, action: onClose)
                    .buttonStyle(.borderless)
            case .failed:
                Button(text.retryAction, action: onRetry)
                Spacer(minLength: 8)
                Button(text.cancelAction, action: onClose)
                    .buttonStyle(.borderless)
            case .handedOff:
                // "Try again" asks the same question of the selection, the
                // provider, and the page: a page that was still opening is the
                // common reason for a second run.
                Button(text.retryAction, action: onRetry)
                Spacer(minLength: 8)
                Button(text.cancelAction, action: onClose)
                    .buttonStyle(.borderless)
            case .working:
                Spacer(minLength: 8)
                Button(text.cancelAction, action: onClose)
                    .buttonStyle(.borderless)
            default:
                Spacer(minLength: 8)
                Button(text.cancelAction, action: onClose)
                    .buttonStyle(.borderless)
            }
        }
        .font(.system(size: 12))
    }
}

/// The replacement chooser: every prompt's answer to the field's own text,
/// side by side, and one of them pasted back over the field.
///
/// The grid is four columns wide, as the spoon's panel was. Cards are chosen
/// by click: the spoon drove this panel with its own Tab and arrow-key hotkeys,
/// and those need the keyboard, which this app never takes from the text the
/// user is writing.
struct SelectionToolbarReplacementView: View {
    let model: SelectionToolbarReplacement.Model
    let text: SelectionToolbarStrings
    let onSelect: (Int) -> Void
    let onApply: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.2.squarepath")
                Text(text.replaceModeTitle).font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 8)
                Text(text.providerName + ": " + model.providerName)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Text(model.sourcePreview)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(Array(model.cards.enumerated()), id: \.element.id) { index, card in
                    cardView(card, index: index)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)

            if !model.message.isEmpty {
                Text(model.message)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Button(text.replaceModeTitle, action: onApply)
                    .disabled(!isReady)
                Spacer(minLength: 8)
                Button(text.cancelAction, action: onClose)
                    .buttonStyle(.borderless)
            }
            .font(.system(size: 12))
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.regularMaterial)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(text.replaceModeTitle)
    }

    private var isReady: Bool {
        guard let card = model.selectedCard else { return false }
        if case .ready = card.status { return true }
        return false
    }

    private var columns: [GridItem] {
        let grid = SelectionToolbarSupport.replacementGrid(count: model.cards.count)
        return Array(repeating: GridItem(.flexible(), spacing: 10), count: grid.columns)
    }

    private func cardView(_ card: SelectionToolbarReplacement.Card, index: Int) -> some View {
        Button(action: { onSelect(index) }) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(card.label)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    statusMark(card.status)
                }
                Text(preview(card.status))
                    .font(.system(size: 11))
                    .foregroundStyle(.primary.opacity(0.8))
                    .lineLimit(6)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(model.selectedIndex == index ? 0.14 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(model.selectedIndex == index ? 0.3 : 0.1),
                                  lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(card.label)
    }

    @ViewBuilder
    private func statusMark(_ status: SelectionToolbarReplacement.Card.Status) -> some View {
        switch status {
        case .working:
            ProgressView().controlSize(.mini)
        case .ready:
            Image(systemName: "checkmark").font(.system(size: 11))
        case .failed:
            Image(systemName: "exclamationmark.triangle").font(.system(size: 11))
                .foregroundStyle(.orange)
        }
    }

    private func preview(_ status: SelectionToolbarReplacement.Card.Status) -> String {
        switch status {
        case .working:
            return text.loadingText
        case .ready(let answer):
            return answer.isEmpty ? text.emptyResultText : answer
        case .failed(let reason):
            return reason
        }
    }
}
