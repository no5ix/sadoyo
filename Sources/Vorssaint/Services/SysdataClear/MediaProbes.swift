// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Adapted from "System Data Unpacked" v0.3.7 (MIT License,
// Copyright (c) 2026 Yigit Can Polat); see ThirdPartyNotices.

import Foundation

// MARK: - Virtual machines

/// VM disks are the single largest files most people own and Finder files
/// every one of them under System Data.
struct SysdataClearVirtualMachineProbe: SysdataClearStorageProbe {
    private struct Source {
        let directory: URL
        let suffix: String?
        let product: String
    }

    private static let sources: [Source] = [
        Source(directory: .sysdataClearHome("Parallels"), suffix: "pvm", product: "Parallels"),
        Source(directory: .sysdataClearHome("Documents/Parallels"), suffix: "pvm", product: "Parallels"),
        Source(directory: .sysdataClearHome("Library/Containers/com.utmapp.UTM/Data/Documents"), suffix: "utm", product: "UTM"),
        Source(directory: .sysdataClearHome("Virtual Machines.localized"), suffix: "vmwarevm", product: "VMware Fusion"),
        Source(directory: .sysdataClearHome("Documents/Virtual Machines.localized"), suffix: "vmwarevm", product: "VMware Fusion"),
        Source(directory: .sysdataClearHome("VirtualBox VMs"), suffix: nil, product: "VirtualBox"),
        Source(directory: .sysdataClearHome(".tart/vms"), suffix: nil, product: "Tart"),
    ]

    func probe() async -> [SysdataClearStorageItem] {
        var items: [SysdataClearStorageItem] = []
        for source in Self.sources {
            for machine in source.directory.sysdataClearChildren()
            where machine.sysdataClearIsDirectory && (source.suffix == nil || machine.pathExtension == source.suffix) {
                if let item = await SysdataClearProbeSupport.directoryItem(
                    id: "vm-\(machine.path)", category: .vms,
                    name: "\(source.product): \(machine.deletingPathExtension().lastPathComponent)",
                    detail: "A whole virtual machine, including everything installed inside it.",
                    url: machine, safety: .review, action: .removePaths([machine]),
                    minimumBytes: 50 * SysdataClearProbeSupport.megabyte
                ) {
                    items.append(item)
                }
            }
        }
        return items.sorted { ($0.sizeBytes ?? 0) > ($1.sizeBytes ?? 0) }
    }
}

// MARK: - Media, chat and creative app caches

/// Apps that keep multi-gigabyte caches outside ~/Library/Caches, where the
/// generic scan would only see the parent folder.
struct SysdataClearAppCacheProbe: SysdataClearStorageProbe {
    private struct Entry {
        let id: String
        let name: String
        let path: String
        let detail: String
        let safety: SysdataClearSafety
    }

    private static let entries: [Entry] = [
        Entry(id: "slack", name: "Slack cache", path: "Library/Application Support/Slack/Cache",
              detail: "Message and file previews. Rebuilt as you use Slack.", safety: .safe),
        Entry(id: "slack-sw", name: "Slack service worker cache", path: "Library/Application Support/Slack/Service Worker/CacheStorage",
              detail: "Web app assets. Re-downloaded on next launch.", safety: .safe),
        Entry(id: "discord", name: "Discord cache", path: "Library/Application Support/discord/Cache",
              detail: "Media previews. Rebuilt as you use Discord.", safety: .safe),
        Entry(id: "teams", name: "Microsoft Teams cache", path: "Library/Containers/com.microsoft.teams2/Data/Library/Caches",
              detail: "Rebuilt as you use Teams.", safety: .safe),
        Entry(id: "zoom", name: "Zoom data", path: "Library/Application Support/zoom.us",
              detail: "Update packages and logs. Zoom re-downloads what it needs.", safety: .review),
        Entry(id: "spotify", name: "Spotify cache", path: "Library/Application Support/Spotify/PersistentCache",
              detail: "Streamed audio cache. Downloaded playlists are kept elsewhere.", safety: .safe),
        Entry(id: "safari", name: "Safari cache", path: "Library/Containers/com.apple.Safari/Data/Library/Caches",
              detail: "Page cache. History and logins stay.", safety: .safe),
        Entry(id: "adobe-media", name: "Adobe media cache", path: "Library/Application Support/Adobe/Common/Media Cache Files",
              detail: "Premiere and After Effects render caches. Rebuilt when a project opens.", safety: .safe),
        Entry(id: "adobe-caches", name: "Adobe caches", path: "Library/Caches/Adobe",
              detail: "Creative Cloud app caches.", safety: .safe),
        Entry(id: "adobe-cc", name: "Creative Cloud installers", path: "Library/Application Support/Adobe/Adobe Desktop Common",
              detail: "Downloaded installers and update payloads.", safety: .review),
        Entry(id: "steam", name: "Steam games", path: "Library/Application Support/Steam/steamapps",
              detail: "Installed games. Uninstall from Steam to keep your saves in sync.", safety: .review),
        Entry(id: "epic", name: "Epic Games launcher data", path: "Library/Application Support/Epic",
              detail: "Launcher caches and downloads.", safety: .review),
        Entry(id: "xcode-device-logs", name: "iOS device logs", path: "Library/Developer/Xcode/iOS Device Logs",
              detail: "Crash logs copied from connected devices.", safety: .safe),
        Entry(id: "coresim-logs", name: "CoreSimulator logs", path: "Library/Logs/CoreSimulator",
              detail: "Per-simulator system logs.", safety: .safe),
        Entry(id: "photos-cache", name: "Photos caches", path: "Library/Containers/com.apple.photolibraryd/Data/Library/Caches",
              detail: "Thumbnails and derivatives. Your library is untouched.", safety: .safe),
        Entry(id: "quicklook", name: "Quick Look thumbnails", path: "Library/Caches/com.apple.QuickLook.thumbnailcache",
              detail: "Preview thumbnails. Rebuilt on demand.", safety: .safe),
    ]

    func probe() async -> [SysdataClearStorageItem] {
        var items: [SysdataClearStorageItem] = []
        for entry in Self.entries {
            let url = URL.sysdataClearHome(entry.path)
            if let item = await SysdataClearProbeSupport.directoryItem(
                id: "cache-\(entry.id)", category: .apps, name: entry.name, detail: entry.detail,
                url: url, safety: entry.safety, action: .emptyDirectories([url]),
                minimumBytes: 20 * SysdataClearProbeSupport.megabyte
            ) {
                items.append(item)
            }
        }

        // Final Cut Pro render files live inside each library bundle.
        for root in [URL.sysdataClearHome("Movies"), URL.sysdataClearHome("Documents")] {
            for library in root.sysdataClearChildren() where library.pathExtension == "fcpbundle" {
                let renders = library.sysdataClearChildren().filter(\.sysdataClearIsDirectory)
                    .map { $0.appending(path: "Render Files") }
                    .filter(\.sysdataClearExists)
                guard !renders.isEmpty else { continue }
                var total: Int64 = 0
                for folder in renders { total += await SysdataClearDiskSize.allocated(at: folder) }
                guard total >= 20 * SysdataClearProbeSupport.megabyte else { continue }
                items.append(SysdataClearStorageItem(
                    id: "fcp-renders-\(library.path)", category: .apps,
                    name: "Final Cut render files: \(library.deletingPathExtension().lastPathComponent)",
                    detail: "Regenerated when the project is opened. Prefer File > Delete Generated Library Files in Final Cut.",
                    sizeBytes: total, safety: .safe, action: .emptyDirectories(renders), revealURL: library
                ))
            }
        }

        return items.sorted { ($0.sizeBytes ?? 0) > ($1.sizeBytes ?? 0) }
    }
}
