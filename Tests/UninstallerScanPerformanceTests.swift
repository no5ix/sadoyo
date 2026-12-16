// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
import AppKit
/// The scan machinery that moved off the serial path: the parallel map that
/// merges folder scans, the listing tree that feeds matching, the sizes that
/// answer without a stat storm, and the candidate dedupe that prunes nesting.
/// Fixtures are disposable folders in the temporary directory.
enum UninstallerScanPerformanceTests {
    private struct Candidate: Equatable {
        let path: String
        let confidence: UninstallerSupport.LeftoverMatch
        var include: Bool
    }
    private static func dedupe(_ candidates: [Candidate]) -> [Candidate] {
        UninstallerSupport.dedupeCandidates(
            candidates,
            path: { $0.path },
            confidence: { $0.confidence },
            merged: { kept, newcomer in
                var winner = kept
                winner.include = kept.include || newcomer.include
                if kept.confidence != .exact, newcomer.confidence == .exact {
                    winner = newcomer
                    winner.include = kept.include || newcomer.include
                }
                return winner
            }
        )
    }
    static func run(_ suite: TestSuite) {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("uninstaller-scan-(UUID())", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        parallelMap(suite)
        dedupeRules(suite)
        listingTree(suite, fm: fm, root: root.appendingPathComponent("listing", isDirectory: true))
        sizes(suite, fm: fm, root: root.appendingPathComponent("sizes", isDirectory: true))
    }
    private static func parallelMap(_ suite: TestSuite) {
        // Order and completeness: every item lands in its own slot, in input
        // order, no matter which worker thread computed it.
        let inputs = Array(0..<400)
        let results = UninstallerSupport.parallelMap(inputs) { $0 * $0 }
        suite.expect(results.count == inputs.count
                     && results.enumerated().allSatisfy { $0.offset * $0.offset == $0.element },
                     "parallel map keeps every result in input order")
        let none: [Int] = UninstallerSupport.parallelMap([Int]()) { (value: Int) -> Int in value }
        suite.expect(none.isEmpty,
                     "parallel map of nothing is empty")
        // Results of independent work stay independent: a worker that writes
        // a per-index record never overwrites its neighbour.
        let pairs = UninstallerSupport.parallelMap(Array(0..<200)) { "row-\($0)" }
        suite.expect(Set(pairs).count == 200, "parallel map keeps every worker's own result")
        // Stress: repeated concurrent merges of heap objects and nil slots —
        // the exact shape that raced on the shared copy-on-write buffer and
        // crashed in _makeMutableAndUnique during element release. Every run
        // must come back complete, in order, with the nil slots kept in place.
        final class Box {
            let value: Int
            init(_ value: Int) { self.value = value }
        }
        var stressPassed = true
        for round in 0..<50 {
            let boxes: [Box?] = UninstallerSupport.parallelMap(Array(0..<300)) { index in
                index % 7 == 0 ? nil : Box(index * 1000 + round)
            }
            guard boxes.count == 300 else { stressPassed = false; break }
            for (index, box) in boxes.enumerated() {
                if index % 7 == 0 {
                    if box != nil { stressPassed = false; break }
                } else if box?.value != index * 1000 + round {
                    stressPassed = false; break
                }
            }
            if !stressPassed { break }
        }
        suite.expect(stressPassed,
                     "parallel map survives repeated concurrent merges without losing slots")
    }
    private static func dedupeRules(_ suite: TestSuite) {
        func paths(_ list: [Candidate]) -> [String] { list.map(\.path) }
        // A related candidate covered by an exact descendant is dropped.
        let covered = dedupe([
            Candidate(path: "/Library/Z/app.app", confidence: .exact, include: true),
            Candidate(path: "/Library/Z", confidence: .related, include: false),
        ])
        suite.expect(paths(covered) == ["/Library/Z/app.app"],
                     "a related candidate under an exact one is pruned")
        // A related candidate whose folder is already accepted is pruned, and
        // the exact entry at the same path wins the include merge.
        let nested = dedupe([
            Candidate(path: "/Library/X", confidence: .exact, include: true),
            Candidate(path: "/Library/X/child", confidence: .related, include: true),
            Candidate(path: "/Library/X", confidence: .related, include: false),
        ])
        suite.expect(nested.count == 1
                     && nested[0].path == "/Library/X" && nested[0].include
                     && nested[0].confidence == .exact,
                     "the exact candidate wins its path and keeps the merged include")
        // Include upgrades merge in both directions.
        let mergedInclude = dedupe([
            Candidate(path: "/Library/A", confidence: .related, include: false),
            Candidate(path: "/Library/A", confidence: .related, include: true),
        ])
        suite.expect(mergedInclude.count == 1 && mergedInclude[0].include,
                     "a checked duplicate unchecks nothing and unites the include flags")
        let exactUpgrade = dedupe([
            Candidate(path: "/Library/B", confidence: .related, include: false),
            Candidate(path: "/Library/B", confidence: .exact, include: false),
        ])
        suite.expect(exactUpgrade.count == 1 && exactUpgrade[0].confidence == .exact,
                     "an exact record upgrades the related record at its path")
        // Neighbours survive: pruning is by ancestry, not by prefix string.
        let neighbours = dedupe([
            Candidate(path: "/Library/App", confidence: .exact, include: true),
            Candidate(path: "/Library/Application Support", confidence: .related, include: false),
        ])
        suite.expect(neighbours.count == 2,
                     "an unrelated sibling folder keeps its place beside a match")
        suite.expect(UninstallerSupport.hasAncestorPath("/Library/A/B/C", of: ["/Library/A"].reduce(into: Set<String>()) { $0.insert($1) }),
                     "ancestor check sees a grandparent folder in the accepted set")
        suite.expect(!UninstallerSupport.hasAncestorPath("/Library/A", of: ["/Library/A/B"].reduce(into: Set<String>()) { $0.insert($1) }),
                     "ancestor check ignores a descendant in the accepted set")
        suite.expect(!UninstallerSupport.hasAncestorPath("/Library", of: ["/Library/A"].reduce(into: Set<String>()) { $0.insert($1) }),
                     "ancestor check stops at the root")
    }
    private static func listingTree(_ suite: TestSuite, fm: FileManager, root: URL) {
        func write(_ url: URL, _ body: String = "x") {
            try? fm.createDirectory(at: url.deletingLastPathComponent(),
                                    withIntermediateDirectories: true)
            try? body.data(using: .utf8)?.write(to: url)
        }
        write(root.appendingPathComponent("Alpha.plist"))
        write(root.appendingPathComponent(".hidden.plist"))
        let tool = root.appendingPathComponent("com.example.tool.app", isDirectory: true)
        write(tool.appendingPathComponent("Contents/Info.plist"),
              """
              <?xml version="1.0" encoding="UTF-8"?>
              <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
              <plist version="1.0"><dict>
              <key>CFBundleIdentifier</key><string>com.example.tool</string>
              <key>CFBundlePackageType</key><string>APPL</string>
              </dict></plist>
              """)
        let plain = root.appendingPathComponent("Plain.app", isDirectory: true)
        write(plain.appendingPathComponent("Contents/Info.plist"),
              """
              <?xml version="1.0" encoding="UTF-8"?>
              <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
              <plist version="1.0"><dict>
              <key>CFBundleIdentifier</key><string>com.example.plain</string>
              </dict></plist>
              """)
        let vendor = root.appendingPathComponent("Vendor", isDirectory: true)
        write(vendor.appendingPathComponent("Inner.plist"))
        try? fm.createDirectory(at: root.appendingPathComponent("Target", isDirectory: true),
                                withIntermediateDirectories: true)
        try? fm.createSymbolicLink(at: root.appendingPathComponent("Link.app"),
                                   withDestinationURL: root.appendingPathComponent("Target", isDirectory: true))
        let packageExtensions: Set<String> = ["app"]
        let listings = UninstallerSupport.directoryListings(at: root, remainingDepth: 1,
                                                            readsBundleIDs: true,
                                                            packageExtensions: packageExtensions)
        let names = Set(listings.map(\.name))
        suite.expect(names.contains("Alpha.plist") && names.contains("Vendor")
                     && names.contains("com.example.tool.app") && names.contains("Plain.app"),
                     "the listing tree sees the visible entries a scan can match")
        suite.expect(!names.contains(".hidden.plist") && !names.contains("Link.app"),
                     "hidden entries and symlinks never enter the listing tree")
        let toolListing = listings.first { $0.name == "com.example.tool.app" }
        let plainListing = listings.first { $0.name == "Plain.app" }
        suite.expect(toolListing?.bundleIdentifier == "com.example.tool"
                     && plainListing?.bundleIdentifier == "com.example.plain",
                     "package entries carry the identifier their Info.plist declares")
        let vendorListing = listings.first { $0.name == "Vendor" }
        suite.expect(vendorListing?.children.map(\.name) == ["Inner.plist"],
                     "the tree descends exactly the requested depth")
        let lazy = UninstallerSupport.directoryListings(at: root, remainingDepth: 0,
                                                        readsBundleIDs: false,
                                                        packageExtensions: packageExtensions)
        suite.expect(lazy.first { $0.name == "Plain.app" }?.bundleIdentifier == nil,
                     "a scan that never reads identifiers pays no Info.plist read")
    }
    private static func sizes(_ suite: TestSuite, fm: FileManager, root: URL) {
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        let body = String(repeating: "x", count: 64 * 1024)
        let file = root.appendingPathComponent("sixtyfour.bin")
        try? body.data(using: .utf8)?.write(to: file)
        let sibling = root.appendingPathComponent("eight.bin")
        try? String(repeating: "y", count: 8 * 1024).data(using: .utf8)?.write(to: sibling)
        let fileSize = UninstallerSupport.itemSize(of: file, fm: fm)
        suite.expect(fileSize >= 64 * 1024,
                     "a plain file is sized by its allocated size without any walk")
        let folderSize = UninstallerSupport.itemSize(of: root, fm: fm)
        suite.expect(folderSize >= fileSize
                     + UninstallerSupport.fileAllocatedSize(of: sibling),
                     "a folder is the sum of what it holds, allocated")
        suite.expect(UninstallerSupport.directoryTreeSize(of: root, fm: fm) == folderSize,
                     "the folder walk and the item size agree for plain folders")
        let missing = root.appendingPathComponent("gone")
        suite.expect(UninstallerSupport.itemSize(of: missing, fm: fm) == 0,
                     "a missing path sizes at zero, never at a guess")
    }
}
