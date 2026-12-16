// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Adapted from "System Data Unpacked" v0.3.7 (MIT License,
// Copyright (c) 2026 Yigit Can Polat); see ThirdPartyNotices.

import AppKit
import SwiftUI

struct SysdataClearMenuView: View {
    @Environment(SysdataClearScanModel.self) private var model
    @State private var pendingDeletion: SysdataClearStorageItem?
    @State private var confirmsBatch = false

    private static let fullDiskAccessPane = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
    )!

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if !model.hasFullDiskAccess {
                accessBanner
                Divider()
            }
            content
            Divider()
            if pendingDeletion != nil || confirmsBatch {
                confirmationBar
                Divider()
            }
            footer
        }
        // 2× the upstream menu width as the opening size; the window is
        // resizable and the list breathes with it.
        .frame(minWidth: 460, idealWidth: 920, maxWidth: .infinity,
               minHeight: 480, idealHeight: 640, maxHeight: .infinity)
        .task {
            if !model.hasScanned, !model.isScanning { await model.scan() }
        }
    }

    // MARK: Confirmation

    /// Inline rather than a sheet: the menu bar panel is not a regular window,
    /// so sheets and confirmation dialogs never appear on it.
    private var confirmationBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let item = pendingDeletion {
                Text(SysdataClearL("Delete %@?", item.name))
                    .font(.subheadline.weight(.semibold))
                Text(confirmationMessage(for: item))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(SysdataClearL("Delete %lld items?", model.selectedItems.count))
                    .font(.subheadline.weight(.semibold))
                Text(batchMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button(SysdataClearL("Cancel")) {
                    pendingDeletion = nil
                    confirmsBatch = false
                }
                .keyboardShortcut(.cancelAction)
                Button(role: .destructive) {
                    if let item = pendingDeletion {
                        Task { await model.reclaim(item) }
                    } else {
                        Task { await model.reclaimSelected() }
                    }
                    pendingDeletion = nil
                    confirmsBatch = false
                } label: {
                    Text(pendingDeletion != nil ? SysdataClearL("Delete") : SysdataClearL("Delete %lld items", model.selectedItems.count))
                }
                .keyboardShortcut(.defaultAction)
                .tint(.red)
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.red.opacity(0.06))
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(SysdataClearL("System Data"))
                        .font(.headline)
                    if !model.visibleItems.isEmpty {
                        Text(model.measuredBytes.sysdataClearByteString)
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer()
            if model.isScanning {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel(SysdataClearL("Scanning"))
            } else {
                expandCollapseButton
                sortButton
                settingsMenu
                if !model.visibleItems.isEmpty {
                    Button(SysdataClearL("Select safe")) {
                        model.selectAllSafe()
                    }
                    .controlSize(.small)
                    .help(SysdataClearL("Select every item that is regenerated automatically"))
                }
                Button {
                    Task { await model.scan() }
                } label: {
                    Label(SysdataClearL("Rescan"), systemImage: "arrow.clockwise")
                }
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: Header controls

    private var allCategories: [SysdataClearStorageCategory] {
        model.categories.map(\.category)
    }

    private var allExpanded: Bool {
        !allCategories.isEmpty && allCategories.allSatisfy { model.expandedCategories.contains($0) }
    }

    /// The upper-right corner's expand/collapse control: one button that
    /// opens every category, then closes them all again. The state lives in
    /// the model, and the window controller folds everything back up when
    /// the panel opens.
    private var expandCollapseButton: some View {
        Button {
            if allExpanded {
                model.expandedCategories.removeAll()
            } else {
                model.expandedCategories = Set(allCategories)
            }
        } label: {
            Image(systemName: allExpanded
                ? "arrow.down.right.and.arrow.up.left"
                : "arrow.up.left.and.arrow.down.right")
        }
        .buttonStyle(.borderless)
        .help(allExpanded ? SysdataClearL("Collapse all") : SysdataClearL("Expand all"))
        .accessibilityLabel(allExpanded ? SysdataClearL("Collapse all") : SysdataClearL("Expand all"))
    }

    /// Cycles the row order: largest first, then the items that have sat
    /// untouched longest.
    private var sortButton: some View {
        Button {
            model.sortOrder = model.sortOrder == .size ? .age : .size
        } label: {
            Image(systemName: model.sortOrder == .size ? "arrow.up.arrow.down" : "clock")
        }
        .buttonStyle(.borderless)
        .help(model.sortOrder == .size
              ? SysdataClearL("Order rows by size, or by how long they have sat untouched")
              : SysdataClearL("Rows are ordered by how long they have sat untouched"))
        .accessibilityLabel(SysdataClearL("Order rows by size, or by how long they have sat untouched"))
    }

    private var settingsMenu: some View {
        Menu {
            Toggle(SysdataClearL("Move items to the Trash"), isOn: Binding(
                get: { model.movesToTrash },
                set: { model.movesToTrash = $0 }
            ))
            .help(SysdataClearL("Deleted items go to the Trash, where a wrong click can be undone."))
            Toggle(SysdataClearL("Shut down simulators at power off"), isOn: Binding(
                get: { model.shutsDownSimulatorsAtPowerOff },
                set: { model.shutsDownSimulatorsAtPowerOff = $0 }
            ))
            .help(SysdataClearL("Booted simulators ignore the quit request and hold the shutdown for 33 seconds. This shuts them down first."))
        } label: {
            Image(systemName: "gearshape")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel(SysdataClearL("Settings"))
    }

    private func expandedBinding(for category: SysdataClearStorageCategory) -> Binding<Bool> {
        Binding(
            get: { model.expandedCategories.contains(category) },
            set: { open in
                if open {
                    model.expandedCategories.insert(category)
                } else {
                    model.expandedCategories.remove(category)
                }
            }
        )
    }

    private var subtitle: String {
        if model.isScanning, !model.phase.isEmpty {
            return model.phase
        }
        if model.visibleItems.isEmpty {
            return SysdataClearL("%@ free on disk", model.freeBytes.sysdataClearByteString)
        }
        return SysdataClearL("%@ safe to free now · %@ free on disk · %@ purgeable",
                 model.safeBytes.sysdataClearByteString, model.freeBytes.sysdataClearByteString, model.purgeableBytes.sysdataClearByteString)
    }

    // MARK: Full Disk Access

    private var accessBanner: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "lock.shield")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(SysdataClearL("Grant Full Disk Access once"))
                    .font(.caption.weight(.semibold))
                Text(SysdataClearL("Without it macOS asks for every protected folder and hides Mail, Safari and Time Machine data. Add System Data in the settings pane, then reopen the app."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(SysdataClearL("Open Settings")) {
                NSWorkspace.shared.open(Self.fullDiskAccessPane)
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.orange.opacity(0.08))
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if model.visibleItems.isEmpty {
            VStack(spacing: 8) {
                Spacer()
                if model.isScanning {
                    ProgressView()
                    Text(SysdataClearL("Measuring…"))
                        .foregroundStyle(.secondary)
                } else {
                    Image(systemName: "checkmark.circle")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text(SysdataClearL("Nothing to reclaim"))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else {
            List {
                ForEach(model.categories, id: \.category) { group in
                    DisclosureGroup(isExpanded: expandedBinding(for: group.category)) {
                        ForEach(group.items) { item in
                            SysdataClearItemRow(
                                item: item,
                                isBusy: model.busyItemIDs.contains(item.id),
                                isSelected: model.selectedIDs.contains(item.id),
                                onToggle: { model.toggleSelection(item) },
                                onDelete: { pendingDeletion = item },
                                onHide: { model.hide(item) }
                            )
                        }
                    } label: {
                        HStack {
                            Text(group.category.title)
                            Spacer()
                            Text(group.total.sysdataClearByteString)
                                .monospacedDigit()
                            // Per-category fold control: the group's label
                            // is not a tap target, so this button is the
                            // one way to open and close this row alone.
                            Button {
                                if model.expandedCategories.contains(group.category) {
                                    model.expandedCategories.remove(group.category)
                                } else {
                                    model.expandedCategories.insert(group.category)
                                }
                            } label: {
                                Image(systemName: model.expandedCategories.contains(group.category)
                                      ? "chevron.down" : "chevron.right")
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            .help(model.expandedCategories.contains(group.category)
                                  ? SysdataClearL("Collapse")
                                  : SysdataClearL("Expand"))
                            .accessibilityLabel(model.expandedCategories.contains(group.category)
                                               ? SysdataClearL("Collapse")
                                               : SysdataClearL("Expand"))
                        }
                    }
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 6) {
            if let message = model.errorMessage {
                feedbackRow(message, symbol: "exclamationmark.triangle.fill", tint: .yellow) {
                    model.errorMessage = nil
                }
            } else if let message = model.notice {
                feedbackRow(message, symbol: "checkmark.circle.fill", tint: .green) {
                    model.notice = nil
                }
            }
            HStack {
                if model.selectedItems.isEmpty {
                    Text(SysdataClearL("Reclaimed this session: %@", model.reclaimedBytes.sysdataClearByteString))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                } else {
                    Button(role: .destructive) {
                        confirmsBatch = true
                    } label: {
                        Text(SysdataClearL("Delete %lld selected · %@", model.selectedItems.count, model.selectedBytes.sysdataClearByteString))
                            .monospacedDigit()
                    }
                    .controlSize(.small)
                    .disabled(!model.busyItemIDs.isEmpty)
                    Button(SysdataClearL("Clear")) {
                        model.clearSelection()
                    }
                    .controlSize(.small)
                }
                if model.hiddenCount > 0 {
                    Button(SysdataClearL("%lld hidden", model.hiddenCount)) {
                        model.unhideAll()
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                    .help(SysdataClearL("Show all"))
                }
                Spacer()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        // The list above is greedy; the footer must keep its full height so
        // a long error never overlaps the status line.
        .layoutPriority(1)
    }

    private func feedbackRow(_ message: String, symbol: String, tint: Color, dismiss: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
            ScrollView {
                Text(message)
                    .font(.caption)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 96)
            Button(action: dismiss) {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(SysdataClearL("Dismiss"))
        }
        .padding(.bottom, 4)
    }

    // MARK: Confirmation copy

    private func confirmationMessage(for item: SysdataClearStorageItem) -> String {
        let size = item.sizeBytes.map { SysdataClearL("Frees about %@. ", $0.sysdataClearByteString) } ?? ""
        switch item.safety {
        case .safe:
            return size + SysdataClearL("This is regenerated automatically when needed.")
        case .review:
            return size + item.detail + " " + SysdataClearL("It goes to the Trash first.")
        case .manual:
            return item.detail
        }
    }

    private var batchMessage: String {
        let selected = model.selectedItems
        let review = selected.filter { $0.safety == .review }
        let privileged = selected.filter { if case .privilegedScript = $0.action { true } else { false } }
        var lines = [SysdataClearL("Frees about %@. ", model.selectedBytes.sysdataClearByteString)]
        if !review.isEmpty {
            let names = review.prefix(4).map(\.name).joined(separator: ", ") + (review.count > 4 ? ", …" : "")
            lines.append(SysdataClearL("%lld marked Review go to the Trash: %@", review.count, names))
        }
        if privileged.count > 1 {
            lines.append(SysdataClearL("%lld items need root; the password is asked once.", privileged.count))
        } else if privileged.count == 1 {
            lines.append(SysdataClearL("1 item needs root; the password is asked once."))
        }
        return lines.joined(separator: "\n")
    }
}
