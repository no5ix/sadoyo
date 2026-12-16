// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Adapted from "System Data Unpacked" v0.3.7 (MIT License,
// Copyright (c) 2026 Yigit Can Polat); see ThirdPartyNotices.

import Foundation
import Observation

@MainActor
@Observable
final class SysdataClearScanModel {
    /// The page's model. The Settings page, the radial menu route and the
    /// power-off guard all share one measurement.
    static let shared = SysdataClearScanModel()

    private(set) var items: [SysdataClearStorageItem] = []
    private(set) var isScanning = false
    private(set) var hasScanned = false
    private(set) var freeBytes: Int64 = SysdataClearDiskSize.freeSpace()
    private(set) var reclaimedBytes: Int64 = 0
    private(set) var busyItemIDs: Set<String> = []
    /// Short description of what the scan is doing right now.
    private(set) var phase = ""
    private(set) var hasFullDiskAccess = SysdataClearScanModel.checkFullDiskAccess()
    // Sadoyo owns the login item; this feature never touches it.
    var shutsDownSimulatorsAtPowerOff = SysdataClearPowerOffGuard.isEnabled {
        didSet { SysdataClearPowerOffGuard.isEnabled = shutsDownSimulatorsAtPowerOff }
    }
    private(set) var purgeableBytes: Int64 = SysdataClearDiskSize.purgeableSpace()
    private(set) var lastScan: Date?
    /// Items the user chose not to see again. Persisted; ids are path-based.
    private(set) var hiddenIDs: Set<String>
    var selectedIDs: Set<String> = []
    var errorMessage: String?
    /// Non-error feedback, such as "moved to the Trash".
    var notice: String?

    private static let hiddenKey = "sysdataClearHiddenItemIDs"
    private static let sortKey = "sysdataClearSortOrder"
    private static let trashKey = "sysdataClearMovesToTrash"
    private static let rescanInterval: Duration = .seconds(24 * 60 * 60)

    /// Row order inside each category; persisted, like the upstream panel.
    /// Stored, not computed: the panel observes it, so flipping the sort
    /// button redraws the list and the icon in the same tick.
    var sortOrder: SysdataClearSortOrder {
        didSet { UserDefaults.standard.set(sortOrder.rawValue, forKey: Self.sortKey) }
    }

    /// True moves every deleted path to the Trash, where a wrong click can
    /// be undone; false keeps the upstream rule that only Review items go.
    /// Stored for the same observation reason as `sortOrder`.
    var movesToTrash: Bool {
        didSet { UserDefaults.standard.set(movesToTrash, forKey: Self.trashKey) }
    }

    /// Content modification dates measured by the last scan, keyed by item
    /// id. The age order reads them: older content has sat untouched longer.
    private(set) var lastTouched: [String: Date] = [:]

    /// The categories the panel shows open. Deliberately not persisted and
    /// emptied by the window controller on every show: the panel opens
    /// collapsed, category by category, and the header's button opens them.
    var expandedCategories: Set<SysdataClearStorageCategory> = []

    /// `scansAutomatically` is off for the headless modes, which drive the
    /// scan themselves.
    init(scansAutomatically: Bool = true) {
        hiddenIDs = Set(UserDefaults.standard.stringArray(forKey: Self.hiddenKey) ?? [])
        sortOrder = SysdataClearSortOrder(rawValue: UserDefaults.standard.string(forKey: Self.sortKey) ?? "") ?? .size
        movesToTrash = UserDefaults.standard.bool(forKey: Self.trashKey)
        if scansAutomatically {
            Task { await runBackgroundScans() }
        }
    }

    /// Scans on launch and once a day after that, so the menu bar total is
    /// meaningful without opening the window.
    private func runBackgroundScans() async {
        while !Task.isCancelled {
            await scan()
            try? await Task.sleep(for: Self.rescanInterval)
        }
    }

    var visibleItems: [SysdataClearStorageItem] {
        items.filter { !hiddenIDs.contains($0.id) }
    }

    var hiddenCount: Int {
        items.count - visibleItems.count
    }

    func hide(_ item: SysdataClearStorageItem) {
        hiddenIDs.insert(item.id)
        selectedIDs.remove(item.id)
        UserDefaults.standard.set(Array(hiddenIDs).sorted(), forKey: Self.hiddenKey)
    }

    func unhideAll() {
        hiddenIDs = []
        UserDefaults.standard.removeObject(forKey: Self.hiddenKey)
    }

    var measuredBytes: Int64 {
        visibleItems.reduce(0) { $0 + ($1.sizeBytes ?? 0) }
    }

    /// What can be freed right now without losing anything.
    var safeBytes: Int64 {
        visibleItems.filter { $0.safety == .safe }.reduce(0) { $0 + ($1.sizeBytes ?? 0) }
    }

    var selectedItems: [SysdataClearStorageItem] {
        visibleItems.filter { selectedIDs.contains($0.id) }
    }

    var selectedBytes: Int64 {
        selectedItems.reduce(0) { $0 + ($1.sizeBytes ?? 0) }
    }

    /// Full Disk Access is the one grant that covers every folder the scan
    /// touches. ~/Library/Safari is TCC-protected, so listing it only works
    /// once the grant sysdataClearExists.
    static func checkFullDiskAccess() -> Bool {
        (try? FileManager.default.contentsOfDirectory(atPath: URL.sysdataClearHome("Library/Safari").path)) != nil
    }

    func refreshAccess() {
        hasFullDiskAccess = Self.checkFullDiskAccess()
    }

    func toggleSelection(_ item: SysdataClearStorageItem) {
        guard !item.action.isManual else { return }
        if selectedIDs.contains(item.id) {
            selectedIDs.remove(item.id)
        } else {
            selectedIDs.insert(item.id)
        }
    }

    func selectAllSafe() {
        selectedIDs = Set(visibleItems.filter { $0.safety == .safe && !$0.action.isManual }.map(\.id))
    }

    /// Opens the categories the current selection lives in, so selecting
    /// every safe item reveals what was just chosen.
    func expandCategoriesContainingSelection() {
        for item in visibleItems where selectedIDs.contains(item.id) {
            expandedCategories.insert(item.category)
        }
    }

    func clearSelection() {
        selectedIDs = []
    }

    var categories: [(category: SysdataClearStorageCategory, items: [SysdataClearStorageItem], total: Int64)] {
        let visible = visibleItems
        var groups = SysdataClearStorageCategory.allCases.compactMap { category -> (category: SysdataClearStorageCategory, items: [SysdataClearStorageItem], total: Int64)? in
            let members = sortedMembers(of: category, in: visible)
            guard !members.isEmpty else { return nil }
            return (category, members, members.reduce(0) { $0 + ($1.sizeBytes ?? 0) })
        }
        // The size order sorts the categories themselves too: the biggest
        // ground (Developer tool data at 178 GB, say) leads the list.
        if sortOrder == .size {
            groups.sort { $0.total > $1.total }
        }
        return groups
    }

    /// One category's rows, in the order the panel shows them.
    private func sortedMembers(of category: SysdataClearStorageCategory,
                               in visible: [SysdataClearStorageItem]) -> [SysdataClearStorageItem] {
        let members = visible.filter { $0.category == category }
        switch sortOrder {
        case .size:
            return members.sorted { ($0.sizeBytes ?? -1) > ($1.sizeBytes ?? -1) }
        case .age:
            // Oldest content first: the rows that have sat untouched the
            // longest are the ones a reclaim should look at first.
            return members.sorted { a, b in
                switch (lastTouched[a.id], lastTouched[b.id]) {
                case let (earlier?, later?): return earlier < later
                case (.some, .none): return true
                case (.none, .some): return false
                case (.none, .none): return (a.sizeBytes ?? -1) > (b.sizeBytes ?? -1)
                }
            }
        }
    }

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        errorMessage = nil
        selectedIDs = []
        refreshAccess()
        phase = SysdataClearL("Measuring known locations…")
        defer {
            isScanning = false
            hasScanned = true
            phase = ""
        }

        let probes = SysdataClearProbeRegistry.all
        let results = await withTaskGroup(of: [SysdataClearStorageItem].self) { group in
            for probe in probes {
                group.addTask { await probe.probe() }
            }
            var collected: [SysdataClearStorageItem] = []
            for await batch in group { collected += batch }
            return collected
        }

        items = results
        freeBytes = SysdataClearDiskSize.freeSpace()
        purgeableBytes = SysdataClearDiskSize.purgeableSpace()

        // The catch-all pass needs to know what is already explained, so it
        // runs after everything else and streams in as a second update.
        phase = SysdataClearL("Looking for anything else over 500 MB…")
        let claimed = results.flatMap(\.claimedURLs)
        items += await SysdataClearLargeFolderProbe(claimed: claimed).probe()
        lastTouched = await Self.measureDates(of: items)
        lastScan = .now
    }

    /// One metadata read per item, off the main actor, so the age order has
    /// real dates to work with. Items whose path is gone measure as untouched.
    nonisolated private static func measureDates(
        of items: [SysdataClearStorageItem]
    ) async -> [String: Date] {
        await withTaskGroup(of: (String, Date?).self) { group in
            for item in items {
                group.addTask {
                    guard let url = item.revealURL ?? item.action.paths.first else { return (item.id, nil) }
                    let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
                    return (item.id, values?.contentModificationDate)
                }
            }
            var measured: [String: Date] = [:]
            for await (id, date) in group {
                if let date { measured[id] = date }
            }
            return measured
        }
    }

    func reclaim(_ item: SysdataClearStorageItem) async {
        await reclaim([item])
    }

    /// Deletes the selection. Everything that needs root is folded into one
    /// script so the administrator password is asked for once per batch.
    func reclaimSelected() async {
        let chosen = selectedItems
        selectedIDs = []
        await reclaim(chosen)
    }

    func reclaim(_ batch: [SysdataClearStorageItem]) async {
        let runnable = batch.filter { !busyItemIDs.contains($0.id) && !$0.action.isManual }
        errorMessage = nil
        notice = nil

        var privileged: [(item: SysdataClearStorageItem, script: String)] = []
        var direct: [SysdataClearStorageItem] = []
        for item in runnable {
            if case .privilegedScript(let script) = item.action {
                privileged.append((item, script))
            } else {
                direct.append(item)
            }
        }

        if privileged.count == 1 {
            direct.insert(privileged[0].item, at: 0)
        } else if privileged.count > 1 {
            let items = privileged.map(\.item)
            let combined = privileged.map(\.script).joined(separator: " ; ")
            guard await perform(.privilegedScript(combined), for: items) else {
                // Dismissing the password dialog is the last chance anyone has
                // to stop a batch. It stops the whole batch, not just the part
                // that needed the password.
                stopped(after: 0, remaining: items + direct)
                return
            }
        }

        var deleted = 0
        for (index, item) in direct.enumerated() {
            guard await perform(item.action, for: [item]) else {
                stopped(after: deleted, remaining: Array(direct[index...]))
                return
            }
            deleted += 1
        }
    }

    /// Puts the untouched items back in the selection and says plainly how far
    /// the batch got, because "cancelled" next to a rising reclaimed total is
    /// what makes people think the app ignored them.
    private func stopped(after deleted: Int, remaining: [SysdataClearStorageItem]) {
        selectedIDs = Set(remaining.map(\.id))
        errorMessage = nil
        notice = deleted == 0
            ? SysdataClearL("Cancelled. Nothing was deleted.")
            : SysdataClearL("Cancelled. %d already deleted, the rest left alone.", deleted)
    }

    /// Returns false when the person dismissed the authorization dialog, so
    /// the caller can stop instead of carrying on down the list.
    @discardableResult
    private func perform(_ action: SysdataClearReclaimAction, for affected: [SysdataClearStorageItem]) async -> Bool {
        let ids = Set(affected.map(\.id))
        busyItemIDs.formUnion(ids)
        defer { busyItemIDs.subtract(ids) }

        // Review items go to the Trash so a wrong click can be undone; Safe
        // items regenerate anyway and are deleted outright. The Settings
        // switch widens the rule to every item.
        let toTrash = movesToTrash || affected.allSatisfy { $0.safety == .review }
        let before = SysdataClearDiskSize.freeSpace()
        do {
            try await SysdataClearReclaimer.perform(action, preferTrash: toTrash)
            items.removeAll { ids.contains($0.id) }
            let after = SysdataClearDiskSize.freeSpace()
            let expected = affected.reduce(0) { $0 + ($1.sizeBytes ?? 0) }
            reclaimedBytes += max(after - before, expected)
            freeBytes = after
            purgeableBytes = SysdataClearDiskSize.purgeableSpace()
            if toTrash, case .removePaths = action {
                notice = SysdataClearL("Moved to the Trash. Empty the Trash to free the space.")
            }
        } catch {
            if let command = error as? SysdataClearCommandError, command.wasCancelled { return false }
            let names = affected.map(\.name).joined(separator: ", ")
            errorMessage = "\(names): \(error.localizedDescription)"
        }
        return true
    }
}
