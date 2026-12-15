// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Adapted from "System Data Unpacked" v0.3.7 (MIT License,
// Copyright (c) 2026 Yigit Can Polat); see ThirdPartyNotices.

import Foundation

/// Download caches of every package manager found on the machine. Each one is
/// refilled on demand, and the tool's own prune command is used when it has one
/// so its bookkeeping stays consistent.
struct SysdataClearPackageProbe: SysdataClearStorageProbe {
    private struct Cache {
        let id: String
        let name: String
        let url: URL
        let tool: String?
        let arguments: [String]
        let detail: String
    }

    func probe() async -> [SysdataClearStorageItem] {
        var caches: [Cache] = [
            Cache(id: "brew", name: "Homebrew downloads", url: .sysdataClearHome("Library/Caches/Homebrew"),
                  tool: "brew", arguments: ["cleanup", "--prune=all", "-s"], detail: "Bottles and source tarballs."),
            Cache(id: "npm", name: "npm cache", url: .sysdataClearHome(".npm/_cacache"),
                  tool: "npm", arguments: ["cache", "clean", "--force"], detail: "Package tarballs and metadata."),
            Cache(id: "yarn", name: "Yarn cache", url: .sysdataClearHome("Library/Caches/Yarn"),
                  tool: "yarn", arguments: ["cache", "clean"], detail: "Package tarballs."),
            Cache(id: "pip", name: "pip cache", url: .sysdataClearHome("Library/Caches/pip"),
                  tool: "pip3", arguments: ["cache", "purge"], detail: "Wheels and HTTP cache."),
            Cache(id: "uv", name: "uv cache", url: .sysdataClearHome(".cache/uv"),
                  tool: "uv", arguments: ["cache", "clean"], detail: "Python wheels and interpreters."),
            Cache(id: "pods", name: "CocoaPods cache", url: .sysdataClearHome("Library/Caches/CocoaPods"),
                  tool: "pod", arguments: ["cache", "clean", "--all"], detail: "Pod specs and sources."),
            Cache(id: "gradle", name: "Gradle caches", url: .sysdataClearHome(".gradle/caches"),
                  tool: nil, arguments: [], detail: "Dependency jars and build cache. Re-downloaded on the next build."),
            Cache(id: "cargo", name: "Cargo registry", url: .sysdataClearHome(".cargo/registry"),
                  tool: nil, arguments: [], detail: "Crate sources and downloads."),
            Cache(id: "swiftpm", name: "SwiftPM cache", url: .sysdataClearHome("Library/Caches/org.swift.swiftpm"),
                  tool: nil, arguments: [], detail: "Package repository clones."),
            Cache(id: "go", name: "Go build cache", url: .sysdataClearHome("Library/Caches/go-build"),
                  tool: nil, arguments: [], detail: "Compiled Go packages."),
            Cache(id: "cypress", name: "Cypress binaries", url: .sysdataClearHome("Library/Caches/Cypress"),
                  tool: nil, arguments: [], detail: "Downloaded Cypress versions."),
            Cache(id: "playwright", name: "Playwright browsers", url: .sysdataClearHome("Library/Caches/ms-playwright"),
                  tool: nil, arguments: [], detail: "Downloaded browser builds. Reinstalled by `npx playwright install`."),
        ]

        if let pnpm = SysdataClearShell.which("pnpm"),
           let result = try? await SysdataClearShell.run(pnpm, ["store", "path"], mergeStderr: false),
           result.succeeded {
            let path = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            caches.append(Cache(id: "pnpm", name: "pnpm store", url: URL(fileURLWithPath: path),
                                tool: "pnpm", arguments: ["store", "prune"], detail: "Unreferenced packages in the content-addressable store."))
        }

        var items: [SysdataClearStorageItem] = []
        for cache in caches {
            let action: SysdataClearReclaimAction
            if let tool = cache.tool, let executable = SysdataClearShell.which(tool) {
                action = .command(executable: executable, arguments: cache.arguments)
            } else {
                action = .emptyDirectories([cache.url])
            }
            if let item = await SysdataClearProbeSupport.directoryItem(
                id: "pkg-\(cache.id)", category: .packages, name: cache.name, detail: cache.detail,
                url: cache.url, safety: .safe, action: action, minimumBytes: SysdataClearProbeSupport.megabyte
            ) {
                items.append(item)
            }
        }

        // The whole prefix, not just Cellar: formulae also install real files
        // into share/ and lib/, and casks live in Caskroom.
        for prefix in ["/opt/homebrew", "/usr/local"] {
            let url = URL(fileURLWithPath: prefix)
            guard url.appending(path: "bin/brew").sysdataClearExists else { continue }
            if let item = await SysdataClearProbeSupport.directoryItem(
                id: "pkg-homebrew-\(prefix)", category: .packages, name: "Homebrew installation",
                detail: "\(prefix): every formula and cask installed with brew. Remove what you no longer use.",
                url: url, safety: .manual,
                action: .manual("brew leaves            # formulae you asked for\nbrew list --cask\nbrew uninstall <formula>\nbrew uninstall --cask <name>\nbrew autoremove"),
                minimumBytes: 100 * SysdataClearProbeSupport.megabyte
            ) {
                items.append(item)
            }
        }

        return items.sorted { ($0.sizeBytes ?? 0) > ($1.sizeBytes ?? 0) }
    }
}
