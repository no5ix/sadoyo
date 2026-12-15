// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
import AppKit
import Combine
/// The list of apps the Uninstaller offers beside its file pane: every
/// installed app it would accept, with the size and icon the rows show.
/// Reading a few hundred bundles one by one is what made app lists crawl,
/// so the list is built off the main thread, with the app identifier and
/// the app size answered by the Spotlight index and the accepted check,
/// size walk and icon of every app running side by side.
final class UninstallerAppList: ObservableObject {
    static let shared = UninstallerAppList()
    struct Entry: Identifiable {
        let id: String
        let name: String
        let bundleID: String?
        let url: URL
        let size: Int64
        let icon: NSImage
        static func == (lhs: Entry, rhs: Entry) -> Bool {
            lhs.id == rhs.id && lhs.size == rhs.size
        }
    }
    @Published private(set) var entries: [Entry] = []
    @Published private(set) var isLoading = false
    private var lastLoadedAt: Date?
    /// How long a list may sit before the next opening rebuilds it. Installed
    /// apps change rarely, and a forced refresh is always available.
    private let freshInterval: TimeInterval = 5 * 60
    private init() {}
    /// Builds the list when it is missing, stale, or asked for. The running
    /// scan of the Uninstaller is untouched; this only reads.
    func refresh(force: Bool = false) {
        guard !isLoading else { return }
        let age = lastLoadedAt.map { Date().timeIntervalSince($0) } ?? .greatestFiniteMagnitude
        guard force || entries.isEmpty || age > freshInterval else { return }
        isLoading = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let apps = InstalledApps.installedApplications(includeSystemApplications: false)
            let built = UninstallerSupport.parallelMap(apps) { app -> Entry? in
                // Only apps the uninstaller would take appear; the same
                // check a drop goes through decides, so the list never
                // offers what it would refuse.
                guard UninstallerSupport.selection(for: app.url) != nil else { return nil }
                let size = UninstallerSupport.itemSize(of: app.url, fm: .default)
                let icon = NSWorkspace.shared.icon(forFile: app.url.path)
                return Entry(id: app.id,
                             name: app.name,
                             bundleID: app.bundleID,
                             url: app.url,
                             size: size,
                             icon: icon)
            }
            let sorted = built.compactMap { $0 }
                .sorted {
                    let byName = $0.name.localizedCaseInsensitiveCompare($1.name)
                    return byName == .orderedSame
                        ? $0.id < $1.id
                        : byName == .orderedAscending
                }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.entries = sorted
                self.lastLoadedAt = Date()
                self.isLoading = false
            }
        }
    }
    /// The rows matching a search, in the list's own order.
    func matching(_ query: String) -> [Entry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return entries }
        return entries.filter { entry in
            entry.name.localizedCaseInsensitiveContains(trimmed)
                || (entry.bundleID?.localizedCaseInsensitiveContains(trimmed) ?? false)
        }
    }
}
