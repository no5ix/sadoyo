// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Adapted from "System Data Unpacked" v0.3.7 (MIT License,
// Copyright (c) 2026 Yigit Can Polat); see ThirdPartyNotices.

import AppKit
import SwiftUI

struct SysdataClearItemRow: View {
    let item: SysdataClearStorageItem
    let isBusy: Bool
    let isSelected: Bool
    let onToggle: () -> Void
    let onDelete: () -> Void
    let onHide: () -> Void

    @State private var showsInstructions = false
    @State private var isExpanded = false
    @State private var breakdown: [(url: URL, bytes: Int64)]?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                Toggle(isOn: Binding(get: { isSelected }, set: { _ in onToggle() })) {
                    EmptyView()
                }
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(item.action.isManual || isBusy)
                .opacity(item.action.isManual ? 0 : 1)
                .accessibilityLabel(SysdataClearL("Select %@", item.name))
                .padding(.top, 2)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(item.name)
                            .lineLimit(1)
                        safetyBadge
                    }
                    Text(item.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .contentShape(Rectangle())
                .onTapGesture { toggleExpanded() }

                Spacer(minLength: 8)
                Text(item.sizeBytes?.sysdataClearByteString ?? "—")
                    .monospacedDigit()
                    .foregroundStyle(item.sizeBytes == nil ? .secondary : .primary)
                    .frame(minWidth: 68, alignment: .trailing)
                actions
            }
            if isExpanded {
                breakdownView
                    .padding(.leading, 28)
            }
        }
        .padding(.vertical, 2)
        .opacity(isBusy ? 0.5 : 1)
    }

    private var canExpand: Bool {
        item.revealURL?.sysdataClearIsDirectory ?? false
    }

    private func toggleExpanded() {
        guard canExpand else { return }
        isExpanded.toggle()
    }

    // MARK: Breakdown

    @ViewBuilder
    private var breakdownView: some View {
        if let breakdown {
            if breakdown.isEmpty {
                Text(SysdataClearL("Empty folder"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(breakdown, id: \.url) { child in
                        HStack {
                            Image(systemName: child.url.sysdataClearIsDirectory ? "folder" : "doc")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                            Text(child.url.lastPathComponent)
                                .font(.caption)
                                .lineLimit(1)
                            Spacer()
                            Text(child.bytes.sysdataClearByteString)
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        } else {
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.mini)
                Text(SysdataClearL("Measuring the largest entries…"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .task(id: item.id) {
                guard let url = item.revealURL else { return }
                breakdown = await SysdataClearDiskSize.largestChildren(of: url)
            }
        }
    }

    // MARK: Badge

    private var safetyBadge: some View {
        Text(item.safety.label)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(badgeColor.opacity(0.18), in: Capsule())
            .foregroundStyle(badgeColor)
            .accessibilityLabel(SysdataClearL("Safety: %@", item.safety.label))
    }

    private var badgeColor: Color {
        switch item.safety {
        case .safe: .green
        case .review: .orange
        case .manual: .secondary
        }
    }

    // MARK: Actions

    @ViewBuilder
    private var actions: some View {
        HStack(spacing: 4) {
            if canExpand {
                Button(action: toggleExpanded) {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                }
                .accessibilityLabel(isExpanded ? SysdataClearL("Hide breakdown") : SysdataClearL("Show largest entries"))
            }

            if let url = item.revealURL {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                } label: {
                    Image(systemName: "folder")
                }
                .accessibilityLabel(SysdataClearL("Reveal %@ in Finder", item.name))
            }

            Button(action: onHide) {
                Image(systemName: "eye.slash")
            }
            .accessibilityLabel(SysdataClearL("Hide %@ from future scans", item.name))
            .help(SysdataClearL("Don't show this item again"))

            if let instructions = item.action.manualInstructions {
                Button {
                    showsInstructions.toggle()
                } label: {
                    Image(systemName: "info.circle")
                }
                .accessibilityLabel(SysdataClearL("How to remove %@", item.name))
                .popover(isPresented: $showsInstructions, arrowEdge: .trailing) {
                    instructionsPopover(instructions)
                }
            } else if isBusy {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 20)
            } else {
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .accessibilityLabel(SysdataClearL("Delete %@", item.name))
            }
        }
        .buttonStyle(.borderless)
    }

    private func instructionsPopover(_ instructions: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.name)
                .font(.headline)
            Text(item.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(instructions)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
            Button(SysdataClearL("Copy")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(instructions, forType: .string)
            }
            .controlSize(.small)
        }
        .padding(12)
        .frame(width: 340)
    }
}
