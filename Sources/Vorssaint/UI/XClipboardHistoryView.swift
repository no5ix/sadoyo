// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI
import AppKit

/// The X Clipboard History window: search, the kind and day scopes, the entry
/// list with its pin and promotion marks, the multi-selection, and the batch
/// paste. It is a native rendering of the spoon's card panel — the same
/// controls, in AppKit's own idiom.
struct XClipboardHistoryView: View {
    @ObservedObject var service: XClipboardHistoryService
    @ObservedObject private var l10n = L10n.shared

    private var text: XClipboardHistoryStrings { FeatureStrings.xClipboardHistory(l10n.language) }

    @State private var previewEntry: XClipboardHistorySupport.Entry?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            list
            Divider()
            footer
        }
        .frame(minWidth: 480, minHeight: 360)
        .sheet(item: $previewEntry) { entry in
            previewSheet(entry)
        }
    }

    // MARK: - Search and scopes

    private var header: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(text.searchPlaceholder, text: $service.searchQuery)
                    .textFieldStyle(.plain)
                if !service.searchQuery.isEmpty {
                    Button {
                        service.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(NSColor.controlBackgroundColor)))

            HStack(spacing: 8) {
                Picker("", selection: bindingForTypeFilter) {
                    Text(text.filterAll).tag(XClipboardHistoryService.TypeFilter.all)
                    Text(text.filterText).tag(XClipboardHistoryService.TypeFilter.text)
                    Text(text.filterImage).tag(XClipboardHistoryService.TypeFilter.image)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 200)

                Toggle(text.pinnedOnly, isOn: $service.pinnedOnly)
                    .toggleStyle(.button)

                Spacer()
            }

            dateChips
        }
        .padding(10)
    }

    private var bindingForTypeFilter: Binding<XClipboardHistoryService.TypeFilter> {
        Binding(get: { service.typeFilter }, set: { service.typeFilter = $0 })
    }

    /// The day chips: "all", then the recent days that actually hold entries,
    /// as the spoon's chips did.
    private var dateChips: some View {
        let keys = XClipboardHistorySupport.recentDayKeys()
        let daysWithEntries = Set(service.entries.map { XClipboardHistorySupport.dayKey($0.copiedAt) })
        let visibleDays = keys.filter { daysWithEntries.contains($0) }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip(text.allDays, selected: service.dateFilter == nil) {
                    service.dateFilter = nil
                }
                ForEach(visibleDays, id: \.self) { day in
                    chip(dayLabel(day), selected: service.dateFilter == day) {
                        service.dateFilter = (service.dateFilter == day) ? nil : day
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func chip(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(selected ? Color.accentColor.opacity(0.25) : Color(NSColor.controlBackgroundColor))
                )
                .overlay(Capsule().stroke(selected ? Color.accentColor : Color.clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func dayLabel(_ dayKey: String) -> String {
        let today = XClipboardHistorySupport.dayKey(Date())
        if dayKey == today { return text.today }
        return dayKey
    }

    // MARK: - The list

    private var list: some View {
        let entries = service.visibleEntries
        return Group {
            if entries.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "clipboard")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text(text.empty)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(entries) { entry in
                            row(entry)
                        }
                    }
                    .padding(10)
                }
            }
        }
    }

    private func row(_ entry: XClipboardHistorySupport.Entry) -> some View {
        let isSelected = service.selection.contains(entry.id)
        return HStack(spacing: 10) {
            // The selection checkbox, with the pick-order badge the spoon showed.
            Button {
                service.toggleSelection(entry.id)
            } label: {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(text.select)

            if entry.isImage, let thumbnail = service.thumbnail(for: entry) {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 64, maxHeight: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            } else {
                Text(entry.previewText)
                    .font(.body)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(alignment: .trailing, spacing: 2) {
                Text(timestamp(entry.copiedAt))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    if entry.isTop {
                        Image(systemName: "arrow.up.circle.fill")
                            .foregroundStyle(Color.accentColor)
                            .accessibilityLabel(text.top)
                    }
                    if entry.isPinned {
                        Image(systemName: "pin.fill")
                            .foregroundStyle(Color.orange)
                            .accessibilityLabel(text.pinned)
                    }
                }
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? Color.accentColor.opacity(0.12) : Color(NSColor.controlBackgroundColor))
        )
        .contentShape(Rectangle())
        .onTapGesture {
            previewEntry = entry
        }
        .contextMenu {
            Button(text.copy) { service.copyEntry(entry.id) }
            Button(text.paste) { service.pasteEntry(entry.id) }
            Divider()
            Button(entry.isPinned ? text.unpin : text.pin) { service.togglePin(entry.id) }
            if entry.isPinned {
                Button(entry.isTop ? text.removeTop : text.markTop) { service.toggleTop(entry.id) }
            }
            if entry.isImage {
                Divider()
                Button(text.copyPath) { service.copyImagePath(entry.id) }
            }
            Divider()
            Button(text.preview) { previewEntry = entry }
            Button(role: .destructive) { service.deleteEntry(entry.id) } label: {
                Text(text.delete)
            }
        }
    }

    private func timestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 10) {
            Text("\(service.visibleEntries.count) \(text.itemsLabel)")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !service.selectionOrder.isEmpty {
                Text("\(service.selectionOrder.count) \(text.selectedLabel)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !service.selectionOrder.isEmpty {
                Button {
                    service.pasteSelected()
                } label: {
                    Label(text.pasteSelected, systemImage: "doc.on.clipboard")
                }
                Button(text.clearSelection) { service.clearSelection() }
            }
            Button(role: .destructive) {
                service.clearHistory()
            } label: {
                Text(text.clearAll)
            }
        }
        .padding(10)
    }

    // MARK: - Preview

    private func previewSheet(_ entry: XClipboardHistorySupport.Entry) -> some View {
        VStack(spacing: 12) {
            HStack {
                Text(entry.isImage ? text.imagePreview : text.textPreview)
                    .font(.headline)
                Spacer()
                Button {
                    previewEntry = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            if entry.isImage, let image = service.fullImage(for: entry) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 560, maxHeight: 420)
            } else if let text = entry.text {
                ScrollView {
                    Text(text)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: 560, maxHeight: 420)
            }
            Divider()
            HStack {
                Button(text.copy) { service.copyEntry(entry.id); previewEntry = nil }
                Button(text.paste) { service.pasteEntry(entry.id) }
                Spacer()
                Button(text.close) { previewEntry = nil }
            }
        }
        .padding(16)
        .frame(minWidth: 420, minHeight: 320)
    }
}
