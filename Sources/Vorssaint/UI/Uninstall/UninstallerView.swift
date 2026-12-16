// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
import SwiftUI
/// The uninstaller, embedded as a Settings page. The apps live in a list on
/// the left with their sizes; picking one scans it and its leftover files -
/// caches, preferences, logs, support folders, containers - appear on the
/// right with checkboxes, folders shown by path and their sizes. Drop an app
/// anywhere in the page to scan that instead of a listed one, move the
/// selected files to the Trash, and see the space recovered.
struct UninstallerView: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var uninstaller = AppUninstaller.shared
    @ObservedObject private var homebrew = HomebrewManager.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var appList = UninstallerAppList.shared
    @ObservedObject private var scanProgress = AppUninstaller.shared.scanProgress
    @AppStorage(DefaultsKey.uninstallerCommandBarEnabled) private var commandBarEnabled = false
    @State private var dropTargeted = false
    @State private var showingAppPicker = false
    @State private var pendingHomebrewRemoval: AppUninstaller.HomebrewRemovalConfirmation?
    @State private var showHomebrewDetails = false
    @State private var query = ""
    @State private var fileSort: FileSort = .name
    enum FileSort: Int, CaseIterable, Hashable {
        case name, size, category
    }
    var body: some View {
        HStack(spacing: 0) {
            appSidebar
            Divider()
            detail
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            uninstaller.clearRefusal()
            appList.refresh()
        }
        .onDisappear { uninstaller.clearRefusal() }
        .sheet(isPresented: $showingAppPicker) {
            AppPickerView(emptyNote: l10n.s.uninstallerPickerHiddenNote) {
                showingAppPicker = false
            } onSelect: { url in
                showingAppPicker = false
                uninstaller.select(appURL: url)
            } loadApps: { UninstallerSupport.offeredApplications() }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let app = urls.first(where: { $0.pathExtension == "app" }) ?? urls.first else { return false }
            return uninstaller.select(appURL: app)
        } isTargeted: { dropTargeted = $0 }
        .alert(l10n.s.homebrewConfirmUninstallTitle,
               isPresented: Binding(get: { pendingHomebrewRemoval != nil },
                                    set: { if !$0 { pendingHomebrewRemoval = nil } }),
               presenting: pendingHomebrewRemoval) { confirmation in
            Button(l10n.s.uninstallerCancel, role: .cancel) {}
            Button(l10n.s.homebrewUninstall, role: .destructive) {
                pendingHomebrewRemoval = nil
                uninstaller.removeSelectedWithHomebrew(confirmation: confirmation)
            }
        } message: { confirmation in
            Text(String(format: l10n.s.homebrewConfirmUninstallBodyFormat, confirmation.package.displayName))
        }
    }
    // MARK: App list
    private var appSidebar: some View {
        VStack(spacing: 0) {
            TextField(l10n.s.uninstallerPickerSearch, text: $query)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))
                .padding(.horizontal, 10)
                .padding(.top, 10)
            if appList.isLoading && appList.entries.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    ProgressView().controlSize(.small)
                    Text(l10n.s.uninstallerAppsLoading)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(appList.matching(query)) { entry in
                        appRow(entry)
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
            }
            Divider()
            HStack {
                Button(l10n.s.uninstallerChoose) { choose() }
                    .controlSize(.small)
                Spacer()
                Text(l10n.s.uninstallerEmptyNote)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
            }
            .padding(10)
        }
        .frame(width: 280)
    }
    private func appRow(_ entry: UninstallerAppList.Entry) -> some View {
        let selected = uninstaller.target?.url.standardizedFileURL == entry.url.standardizedFileURL
        return Button {
            uninstaller.select(appURL: entry.url)
        } label: {
            HStack(spacing: 8) {
                Image(nsImage: entry.icon)
                    .resizable()
                    .frame(width: 20, height: 20)
                Text(entry.name)
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                Text(Self.byteString(entry.size))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.16) : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(entry.name)
        .accessibilityValue(Self.byteString(entry.size))
    }
    // MARK: Detail pane
    @ViewBuilder
    private var detail: some View {
        Group {
            switch uninstaller.phase {
            case .empty: emptyState
            case .scanning: busyState(l10n.s.uninstallerScanning)
            case .results: resultsState
            case .removing: busyState(l10n.s.uninstallerRemoving)
            case let .done(freed, failed): doneState(freed: freed, failed: failed)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    // MARK: Empty / drop
    private var commandBarToggle: some View {
        Form {
            Section {
                Toggle(l10n.s.uninstallerCommandBarToggle, isOn: $commandBarEnabled)
                Text(l10n.s.uninstallerCommandBarCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 360)
    }
    private var emptyState: some View {
        VStack(spacing: 20) {
            Spacer()
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [9, 7]))
                .foregroundStyle(dropTargeted ? Color.accentColor : Color.secondary.opacity(0.35))
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(dropTargeted ? Color.accentColor.opacity(0.06) : Color.clear)
                )
                .frame(width: 360, height: 200)
                .overlay(
                    VStack(spacing: 12) {
                        Image(systemName: "trash.square")
                            .font(.system(size: 44, weight: .light))
                            .foregroundStyle(dropTargeted ? Color.accentColor : .secondary)
                        Text(l10n.s.uninstallerDropTitle)
                            .font(.system(size: 16, weight: .semibold))
                        Text(l10n.s.uninstallerDropSubtitle)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                )
                .animation(.easeOut(duration: 0.15), value: dropTargeted)
            if let refusal = uninstaller.refusal {
                UninstallRefusalNote(refusal: refusal).frame(width: 360)
            }
            if !permissions.fullDiskAccess {
                FullDiskAccessNote().frame(width: 360)
            }
            commandBarToggle
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    // MARK: Busy
    private func busyState(_ message: String) -> some View {
        VStack(spacing: 14) {
            Spacer()
            ProgressView().controlSize(.large)
            if uninstaller.phase == .scanning && scanProgress.total > 0 {
                Text(String(format: l10n.s.uninstallerScanningProgressFormat,
                            scanProgress.completed, scanProgress.total))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            } else {
                Text(message).foregroundStyle(.secondary)
            }
            if let target = uninstaller.target {
                HStack(spacing: 8) {
                    Image(nsImage: target.icon).resizable().frame(width: 18, height: 18)
                    Text(target.name).font(.callout)
                }
            }
            if uninstaller.phase == .scanning {
                Button(l10n.s.uninstallerCancel) { uninstaller.reset() }
                    .controlSize(.large)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    // MARK: Results
    private var resultsState: some View {
        VStack(spacing: 0) {
            filesHeader
            List {
                ForEach(sortedItems) { item in
                    row(item)
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            Divider()
            homebrewStatus
            footer
        }
    }
    private var sortedItems: [AppUninstaller.Leftover] {
        switch fileSort {
        case .name:
            return uninstaller.items.sorted {
                let byName = $0.name.localizedCaseInsensitiveCompare($1.name)
                return byName == .orderedSame
                    ? $0.url.path < $1.url.path
                    : byName == .orderedAscending
            }
        case .size:
            return uninstaller.items.sorted { $0.size > $1.size }
        case .category:
            return uninstaller.items.sorted {
                ($0.category.sortRank, -$0.size) < ($1.category.sortRank, -$1.size)
            }
        }
    }
    private var filesHeader: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(l10n.s.uninstallerFilesTitle)
                    .font(.system(size: 22, weight: .bold))
                Text(String(format: l10n.s.uninstallerFilesSubtitleFormat,
                            uninstaller.target?.name ?? ""))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                Picker(l10n.s.uninstallerSortTitle, selection: $fileSort) {
                    Text(l10n.s.uninstallerSortName).tag(FileSort.name)
                    Text(l10n.s.uninstallerSortSize).tag(FileSort.size)
                    Text(l10n.s.uninstallerSortCategory).tag(FileSort.category)
                }
            } label: {
                Label(sortTitle, systemImage: "list.bullet")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(l10n.s.uninstallerSortTitle)
            Button {
                uninstaller.reset()
            } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 16)).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .disabled(uninstaller.isRemovingWithHomebrew)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 8)
    }
    private var sortTitle: String {
        switch fileSort {
        case .name: return l10n.s.uninstallerSortName
        case .size: return l10n.s.uninstallerSortSize
        case .category: return l10n.s.uninstallerSortCategory
        }
    }
    private func row(_ item: AppUninstaller.Leftover) -> some View {
        HStack(spacing: 10) {
            Toggle("", isOn: includeBinding(item)).labelsHidden().toggleStyle(.checkbox)
            Image(nsImage: item.icon)
                .resizable().frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.system(size: 12.5)).lineLimit(1).truncationMode(.middle)
                HStack(spacing: 5) {
                    if item.confidence == .related {
                        Label(l10n.s.cleanerOptionalSection, systemImage: "questionmark.circle")
                            .foregroundStyle(.orange)
                    }
                    breadcrumbs(item.url)
                }
            }
            Spacer(minLength: 8)
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Image(systemName: "folder")
            }
            .buttonStyle(.plain)
            .help(l10n.s.cleanerRevealInFinder)
            .accessibilityLabel(l10n.s.cleanerRevealInFinder)
            Text(Self.byteString(item.size))
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 2)
    }
    /// The folder that holds the file, spelled out component by component
    /// with the home folder abbreviated, the way a file manager shows a path.
    private func breadcrumbs(_ url: URL) -> some View {
        let parent = url.deletingLastPathComponent()
        let full = parent.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        let components = full.split(separator: "/").map(String.init)
        let visible = components.count > 5 ? Array(components.suffix(4)) : components
        return HStack(spacing: 3) {
            if components.count > 5 {
                Text("…")
                Image(systemName: "chevron.right")
                    .font(.system(size: 7, weight: .semibold))
            }
            ForEach(0..<max(visible.count, 1), id: \.self) { index in
                if index > 0 {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 7, weight: .semibold))
                }
                if index < visible.count {
                    Text(visible[index])
                }
            }
        }
        .font(.system(size: 10.5))
        .foregroundStyle(.tertiary)
        .lineLimit(1)
    }
    private var footer: some View {
        HStack {
            Toggle(isOn: selectAllBinding) {
                Text(l10n.s.uninstallerSelectAll)
            }
            .toggleStyle(.checkbox)
            .font(.system(size: 12))
            .disabled(uninstaller.items.isEmpty)
            VStack(alignment: .leading, spacing: 1) {
                Text(String(format: l10n.s.uninstallerSelectedFormat,
                            uninstaller.items.filter(\.include).count, uninstaller.items.count))
                    .font(.system(size: 12, weight: .medium))
                Text(Self.byteString(uninstaller.selectedSize))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(l10n.s.uninstallerCancel) { uninstaller.reset() }
                .disabled(uninstaller.isRemovingWithHomebrew)
            Button(removeButtonTitle) {
                if let confirmation = uninstaller.homebrewRemovalConfirmation {
                    pendingHomebrewRemoval = confirmation
                } else {
                    uninstaller.removeSelected()
                }
            }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(!uninstaller.canRemoveSelected
                          || (uninstaller.selectedHomebrewPackage != nil && homebrew.isBusy))
        }
        .padding(16)
    }
    private var removeButtonTitle: String {
        uninstaller.selectedHomebrewPackage == nil ? l10n.s.uninstallerRemove : l10n.s.homebrewUninstall
    }
    @ViewBuilder
    private var homebrewStatus: some View {
        if uninstaller.homebrewCheckFailed {
            UninstallerHomebrewFailureNote(onRetry: uninstaller.retryHomebrewCheck)
                .padding(12)
            Divider()
        } else if let package = uninstaller.selectedHomebrewPackage {
            if let status = homebrew.operationStatus,
               status.action == .uninstall,
               status.package?.id == package.id {
                HomebrewOperationStatusView(status: status,
                                            log: homebrew.log,
                                            terminalFallbackCommand: homebrew.terminalFallbackCommand,
                                            compact: false,
                                            showDetails: $showHomebrewDetails,
                                            onCancel: homebrew.cancelOperation,
                                            onClear: homebrew.clearLog,
                                            onOpenTerminal: homebrew.openTerminalFallback)
                    .padding(12)
                if let tap = homebrew.untrustedTap {
                    HomebrewTrustCard(tap: tap)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                }
                if let error = homebrew.errorMessage, !error.isEmpty {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                }
            } else {
                Label(String(format: l10n.s.uninstallerHomebrewPackageFormat, package.displayName),
                      systemImage: "shippingbox")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }
            Divider()
        }
    }
    // MARK: Done
    private func doneState(freed: Int64, failed: [AppUninstaller.Leftover]) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: UninstallerSupport.doneSymbol(hasLeftovers: !failed.isEmpty))
                .font(.system(size: 54))
                .foregroundStyle(failed.isEmpty ? .green : .orange)
            Text(l10n.s.uninstallerDoneTitle).font(.system(size: 20, weight: .bold))
            Text(String(format: l10n.s.uninstallerFreedFormat, Self.byteString(freed)))
                .font(.system(size: 13)).foregroundStyle(.secondary)
            if !failed.isEmpty {
                UninstallFailureNote(items: failed).frame(width: 360)
            }
            Text(l10n.s.uninstallerEmptyNote)
                .font(.caption)
                .foregroundStyle(.tertiary)
            Button(l10n.s.uninstallerAnother) { uninstaller.reset() }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .padding(.top, 6)
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    // MARK: Helpers
    /// The footer's box over every row: ticked when all are checked, and a
    /// click checks every file on the list or clears it.
    private var selectAllBinding: Binding<Bool> {
        Binding(
            get: { !uninstaller.items.isEmpty && uninstaller.items.allSatisfy(\.include) },
            set: { uninstaller.setIncludeAll($0) }
        )
    }
    private func includeBinding(_ item: AppUninstaller.Leftover) -> Binding<Bool> {
        Binding(
            get: { uninstaller.items.first(where: { $0.id == item.id })?.include ?? false },
            set: { uninstaller.setInclude($0, for: item.id) }
        )
    }
    private func choose() {
        showingAppPicker = true
    }
    private static func byteString(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
/// The same failed-check state in Settings, the panel and Command Bar.
struct UninstallerHomebrewFailureNote: View {
    @ObservedObject private var l10n = L10n.shared
    let onRetry: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(l10n.s.uninstallerHomebrewCheckFailed, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            Button(l10n.s.homebrewRefresh, action: onRetry)
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
