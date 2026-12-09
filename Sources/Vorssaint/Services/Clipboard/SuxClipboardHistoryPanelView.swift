// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import AppKit
import SwiftUI

/// Native SwiftUI presentation for the legacy Sux clipboard-history store.
/// The service remains the single owner of persistence and pasteboard behavior.
struct SuxClipboardHistoryPanelView: View {
    @ObservedObject var service: SuxClipboardHistoryService
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var searchFocused: Bool
    @FocusState private var focusedFilterID: String?
    @FocusState private var focusedEntryID: String?
    @State private var searchText = ""
    @State private var gridColumnCount = 3
    @State private var lastFocusedFilterID = "pinned"
    @State private var lastFocusedEntryID: String?
    @State private var panelTransitionActive = false
    @State private var previewEntry: SuxClipboardHistoryService.Entry?

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { geometry in
                let count = max(1, Int((geometry.size.width + 12) / 242))
                ScrollViewReader { proxy in
                    ScrollView {
                        Color.clear.frame(height: 1).id("clipboard-top")
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: count),
                              alignment: .leading, spacing: 12) {
                        ForEach(service.nativeDisplayedEntries) { entry in
                            entryCard(entry)
                        }
                        if service.visibleEntries.isEmpty {
                            Text("No clipboard items")
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, minHeight: 120)
                                .gridCellColumns(count)
                        }
                    }
                    .padding(12)
                    }
                    .scrollIndicators(.automatic)
                    .onAppear { gridColumnCount = count }
                    .onChange(of: count) { _, newValue in gridColumnCount = newValue }
                    .onChange(of: service.panelPresentationID) { _, _ in
                        DispatchQueue.main.async {
                            proxy.scrollTo("clipboard-top", anchor: .top)
                        }
                    }
                }
            }
            footer
        }
        .frame(minWidth: 600, minHeight: 480)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.primary.opacity(0.10), lineWidth: 1)
        }
        .opacity(panelTransitionActive ? 1 : 0)
        .scaleEffect(panelTransitionActive ? 1 : 0.965)
        .offset(y: panelTransitionActive ? 0 : 10)
        .animation(panelTransitionActive ? .easeOut(duration: 0.22) : .easeIn(duration: 0.12),
                   value: panelTransitionActive)
        .onAppear {
            panelTransitionActive = false
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 0.22)) { panelTransitionActive = true }
            }
            focusSearchForPresentation()
        }
        .onChange(of: service.panelPresentationID) { _, _ in
            panelTransitionActive = false
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 0.22)) { panelTransitionActive = true }
            }
            focusSearchForPresentation()
        }
        .onChange(of: service.panelIsPresented) { _, isPresented in
            if !isPresented {
                withAnimation(.easeIn(duration: 0.12)) { panelTransitionActive = false }
            }
        }
        .onChange(of: focusedFilterID) { _, value in
            if let value {
                lastFocusedFilterID = value
                searchFocused = false
                focusedEntryID = nil
            }
        }
        .onChange(of: focusedEntryID) { _, value in
            if let value {
                lastFocusedEntryID = value
                searchFocused = false
                focusedFilterID = nil
            }
        }
        .onExitCommand {
            if previewEntry != nil { previewEntry = nil }
            else { service.nativePerform("close") }
        }
        .sheet(item: $previewEntry) { entry in
            preview(entry)
        }
    }

    private func focusSearchForPresentation() {
        searchText = ""
        previewEntry = nil
        focusedEntryID = nil
        focusedFilterID = nil
        lastFocusedEntryID = nil
        lastFocusedFilterID = "pinned"
        DispatchQueue.main.async {
            searchFocused = true
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text("Clipboard History")
                    .font(.system(size: 14, weight: .semibold))
                    .textSelection(.disabled)
                Spacer()
                Button {
                    service.nativePerform("clearAll")
                } label: {
                    Label("Clear All", systemImage: "trash")
                }
                .tint(.red)
                .buttonStyle(.borderless)
                Button {
                    service.nativePerform("reloadSoftware")
                } label: {
                    Label("Restart", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                Button {
                    service.nativePerform("close")
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .help("Close clipboard history")
            }

            TextField("Search clipboard history here... Press Enter to search.", text: $searchText)
                .textFieldStyle(.plain)
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.055), in: RoundedRectangle(cornerRadius: 9))
                .focused($searchFocused)
                .onSubmit {
                    service.nativeSearch(searchText)
                }
                .onKeyPress(.tab, phases: [.down, .repeat]) { press in
                    guard !press.modifiers.contains(.shift) else { return .handled }
                    focusedEntryID = nil
                    focusedFilterID = "pinned"
                    searchFocused = false
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    focusedEntryID = nil
                    focusedFilterID = "pinned"
                    searchFocused = false
                    return .handled
                }
                .onKeyPress(.escape) {
                    if !searchText.isEmpty {
                        searchText = ""
                        service.nativeSearch("")
                        return .handled
                    }
                    service.nativePerform("close")
                    return .handled
                }

            ScrollView(.horizontal) {
                HStack(spacing: 7) {
                    filterButton("Pinned", id: "pinned", icon: "pin.fill",
                                 isSelected: service.nativeActiveScopeKey == "pinned") {
                        service.nativeSetScope("pinned")
                    }
                    filterButton("All", id: "all", isSelected: service.nativeActiveScopeKey.isEmpty) {
                        service.nativeSetScope("")
                    }
                    ForEach(service.nativeDateFilters) { date in
                        filterButton(date.label, id: date.key,
                                     isSelected: service.nativeActiveScopeKey == date.key) {
                            service.nativeSetScope(date.key)
                        }
                    }
                    Divider().frame(height: 20)
                    filterButton("Text", id: "text", isSelected: service.nativeActiveKind == "text") {
                        service.nativeSetKind("text")
                    }
                    filterButton("Images", id: "image", isSelected: service.nativeActiveKind == "image") {
                        service.nativeSetKind("image")
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .background(.regularMaterial)
    }

    private func filterButton(_ title: String, id: String, icon: String? = nil,
                              isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(isSelected ? Color.accentColor.opacity(0.20) : Color.primary.opacity(0.075),
                        in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(isSelected ? Color.accentColor.opacity(0.55) : Color.clear, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .focused($focusedFilterID, equals: id)
        .onKeyPress(.tab, phases: [.down, .repeat]) { press in
            moveTabFocus(fromFilterID: id, backwards: press.modifiers.contains(.shift))
            return .handled
        }
        .onKeyPress(.leftArrow) { moveFilterArrow(from: id, delta: -1); return .handled }
        .onKeyPress(.rightArrow) { moveFilterArrow(from: id, delta: 1); return .handled }
        .onKeyPress(.upArrow) {
            focusedFilterID = nil
            focusedEntryID = nil
            searchFocused = true
            return .handled
        }
        .onKeyPress(.downArrow) {
            focusedFilterID = nil
            searchFocused = false
            focusedEntryID = service.nativeDisplayedEntries.first.map { $0.sourceID ?? $0.id }
            return .handled
        }
        .accessibilityIdentifier("clipboard-filter-\(id)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func entryCard(_ entry: SuxClipboardHistoryService.Entry) -> some View {
        let uid = entry.sourceID ?? entry.id
        let isSelected = service.selectedIDs.contains(uid)
        return VStack(alignment: .leading, spacing: 9) {
            entryCardHeader(entry, uid: uid, isSelected: isSelected)
            entryCardBody(entry)
        }
        .padding(10)
        .background(isSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.045),
                    in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(isSelected ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.07), lineWidth: 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .focusable()
        .focused($focusedEntryID, equals: uid)
        .onMoveCommand { direction in moveFocus(from: uid, direction: direction) }
        .onKeyPress(.tab, phases: [.down, .repeat]) { press in
            moveTabFocus(fromEntryID: uid, backwards: press.modifiers.contains(.shift))
            return .handled
        }
        .onKeyPress(.return) {
            service.nativePerform("paste", entry: entry)
            return .handled
        }
        .onKeyPress(.space) {
            service.nativePerform("paste", entry: entry)
            return .handled
        }
        .contextMenu {
            entryContextMenu(entry)
        }
        .accessibilityElement(children: .contain)
    }

    /// The card is split into separate view builders: a single expression for the
    /// whole card exceeds the type checker's budget in release mode.
    @ViewBuilder
    private func entryCardHeader(_ entry: SuxClipboardHistoryService.Entry, uid: String,
                                 isSelected: Bool) -> some View {
        let selectionIndex = service.selectedIDs.firstIndex(of: uid).map { $0 + 1 }
        HStack(spacing: 6) {
            Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                .font(.system(size: 15))
                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            if let selectionIndex {
                Text(verbatim: String(selectionIndex))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, alignment: .leading)
            }
            Spacer(minLength: 0)
            Text(entry.displayStamp)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if service.nativeIsPinned(entry) {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
            }
            if service.nativeIsTopMarked(entry) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { service.nativeToggleSelection(entry) }
        .help("Select or deselect item")
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isSelected ? "Deselect clipboard item" : "Select clipboard item")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private func entryCardBody(_ entry: SuxClipboardHistoryService.Entry) -> some View {
        Group {
            if entry.type == "image" {
                imageThumbnail(entry)
            } else {
                let preview = entry.content.map { String($0.prefix(350)) } ?? "[Image]"
                Text(verbatim: preview)
                    .font(.system(size: 13))
                    .lineSpacing(3)
                    .lineLimit(6)
                    .frame(maxWidth: .infinity, minHeight: 70, alignment: .topLeading)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 90, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture { service.nativePerform("paste", entry: entry) }
    }

    @ViewBuilder
    private func entryContextMenu(_ entry: SuxClipboardHistoryService.Entry) -> some View {
        Button("Preview", systemImage: "eye") { previewEntry = entry }
        Button("Copy", systemImage: "doc.on.doc") { service.nativePerform("copy", entry: entry) }
        Button(service.nativeIsPinned(entry) ? "Unpin" : "Pin",
               systemImage: service.nativeIsPinned(entry) ? "pin.slash" : "pin") {
            service.nativePerform("pin", entry: entry)
        }
        if service.nativeIsPinned(entry) {
            Button("Top", systemImage: "arrow.up") { service.nativePerform("top", entry: entry) }
            if service.nativeIsTopMarked(entry) {
                Button("Remove from Top", systemImage: "arrow.down") {
                    service.nativePerform("removeTop", entry: entry)
                }
            }
        }
        Divider()
        Button("Paste from Current to First", systemImage: "text.insert") {
            service.nativePerform("pasteAllFrom", entry: entry)
        }
        if !service.selectedIDs.isEmpty {
            Divider()
            Button("Paste Selected", systemImage: "clipboard") {
                service.nativePerform("pasteSelected")
            }
            Button("Paste Selected in Selection Order", systemImage: "list.number") {
                service.nativePerform("pasteSelectedOrder")
            }
            Button("Paste Selected Paths", systemImage: "photo") {
                service.nativePerform("pasteSelectedPaths")
            }
            Button("Paste Selected Paths in Selection Order", systemImage: "list.number") {
                service.nativePerform("pasteSelectedOrderPaths")
            }
        }
        if entry.type == "image" {
            Button("Copy Path", systemImage: "doc.on.clipboard") {
                service.nativePerform("copyPath", entry: entry)
            }
            Button("Paste Path", systemImage: "folder") {
                service.nativePerform("pastePath", entry: entry)
            }
            Button("Paste Paths from Current to First", systemImage: "photo.stack") {
                service.nativePerform("pasteAllFromPaths", entry: entry)
            }
        }
    }

    private var filterIDs: [String] {
        ["pinned", "all"] + service.nativeDateFilters.map(\.key) + ["text", "image"]
    }

    private func moveFilterArrow(from id: String, delta: Int) {
        let ids = filterIDs
        guard let index = ids.firstIndex(of: id), !ids.isEmpty else { return }
        let next = max(0, min(ids.count - 1, index + delta))
        searchFocused = false
        focusedEntryID = nil
        focusedFilterID = ids[next]
    }

    private func moveTabFocus(fromFilterID id: String, backwards: Bool) {
        let ids = filterIDs
        guard let index = ids.firstIndex(of: id) else { return }
        let next = index + (backwards ? -1 : 1)
        if next < 0 {
            focusedFilterID = nil
            focusedEntryID = nil
            searchFocused = true
        } else if next < ids.count {
            searchFocused = false
            focusedEntryID = nil
            focusedFilterID = ids[next]
        } else if let preferred = service.nativeDisplayedEntries.first(where: {
            ($0.sourceID ?? $0.id) == lastFocusedEntryID
        }) ?? service.nativeDisplayedEntries.first {
            searchFocused = false
            focusedFilterID = nil
            focusedEntryID = preferred.sourceID ?? preferred.id
        } else {
            focusedFilterID = nil
            focusedEntryID = nil
            searchFocused = true
        }
    }

    private func moveTabFocus(fromEntryID id: String, backwards: Bool) {
        let entries = service.nativeDisplayedEntries
        guard let index = entries.firstIndex(where: { ($0.sourceID ?? $0.id) == id }) else { return }
        let next = index + (backwards ? -1 : 1)
        if entries.indices.contains(next) {
            searchFocused = false
            focusedFilterID = nil
            focusedEntryID = entries[next].sourceID ?? entries[next].id
        } else if backwards {
            focusedEntryID = nil
            searchFocused = false
            focusedFilterID = filterIDs.last
        } else {
            focusedEntryID = nil
            focusedFilterID = nil
            searchFocused = true
        }
    }

    private func moveFocus(from id: String, direction: MoveCommandDirection) {
        let entries = service.nativeDisplayedEntries
        guard let index = entries.firstIndex(where: { ($0.sourceID ?? $0.id) == id }) else { return }
        let delta: Int
        switch direction {
        case .left: delta = -1
        case .right: delta = 1
        case .up:
            if index < gridColumnCount {
                focusedEntryID = nil
                searchFocused = false
                focusedFilterID = lastFocusedFilterID
                return
            }
            delta = -gridColumnCount
        case .down: delta = gridColumnCount
        @unknown default: delta = 0
        }
        let next = index + delta
        guard entries.indices.contains(next) else { return }
        searchFocused = false
        focusedFilterID = nil
        focusedEntryID = entries[next].sourceID ?? entries[next].id
    }

    @ViewBuilder
    private func imageThumbnail(_ entry: SuxClipboardHistoryService.Entry) -> some View {
        if let path = entry.thumbnailPath,
           let image = NSImage(contentsOfFile: path) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: .infinity)
                .frame(height: 160)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
                .clipShape(RoundedRectangle(cornerRadius: 7))
        } else {
            Label("Image unavailable", systemImage: "photo")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 90)
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text("Tab: navigate · Arrow keys: move · Click: paste · Esc: close")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if !service.selectedIDs.isEmpty {
                Menu {
                    Button("Paste Selected") { service.nativePerform("pasteSelected") }
                    Button("Paste Selected in Selection Order") { service.nativePerform("pasteSelectedOrder") }
                    Divider()
                    Button("Paste Selected Paths") { service.nativePerform("pasteSelectedPaths") }
                    Button("Paste Selected Paths in Selection Order") {
                        service.nativePerform("pasteSelectedOrderPaths")
                    }
                } label: {
                    Label("Paste \(service.selectedIDs.count)", systemImage: "clipboard")
                        .font(.system(size: 11, weight: .medium))
                }
                .menuStyle(.borderlessButton)
            }
            Text("\(service.visibleEntries.count) matching items")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .monospacedDigit()
            if service.nativeDisplayedEntries.count < service.visibleEntries.count {
                Button("Load More") { service.nativeLoadMore() }
                    .font(.system(size: 11, weight: .medium))
                    .buttonStyle(.borderless)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(.regularMaterial)
    }

    @ViewBuilder
    private func preview(_ entry: SuxClipboardHistoryService.Entry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(entry.type == "image" ? "Clipboard Image" : "Clipboard Text")
                    .font(.headline)
                Spacer()
                Button("Close") { previewEntry = nil }
            }
            if entry.type == "image", let path = entry.imagePath, let image = NSImage(contentsOfFile: path) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    Text(entry.content ?? "")
                        .font(.system(size: 14))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(16)
        .frame(minWidth: 560, minHeight: 420)
    }
}
