// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Regression tests for the Sysdata Clear feature: the imported System Data
/// Unpacked v0.3.7 primitives (shell quoting, cancellation detection, disk
/// sizing, item well-formedness) and the sadoyo wiring that puts the tool on
/// the radial menu and the Features hub.
enum SysdataClearTests {
    static func run(_ suite: TestSuite) {
        // MARK: Shell (ported from upstream ProbeTests)

        suite.expect(SysdataClearShell.shellQuote("/tmp/it's here") == "'/tmp/it'\\''s here'",
                     "shell quoting survives single quotes")
        suite.expect(SysdataClearShell.which("tmutil") == "/usr/bin/tmutil",
                     "which finds system tools")
        suite.expect(SysdataClearShell.which("definitely-not-a-tool") == nil,
                     "which returns nil for a missing tool")

        // MARK: Privileged-delete cancellation (ported from upstream CancellationTests)

        func cancellationError(_ output: String, status: Int32 = 1) -> SysdataClearCommandError {
            SysdataClearCommandError(command: "rm -rf /tmp/nothing",
                                     result: SysdataClearCommandResult(status: status, output: output))
        }
        suite.expect(cancellationError("0:34: execution error: User canceled. (-128)").wasCancelled,
                     "cancellation is recognised in English")
        suite.expect(cancellationError("0:34: execution error: Kullanıcı vazgeçti. (-128)").wasCancelled,
                     "cancellation is recognised in Turkish")
        suite.expect(cancellationError("0:34: execution error: Der Benutzer hat abgebrochen. (-128)").wasCancelled,
                     "cancellation is recognised in German")
        suite.expect(!cancellationError("rm: /System/x: Operation not permitted").wasCancelled,
                     "a real failure is not a cancellation")
        suite.expect(!cancellationError("0:34: execution error: Something went wrong. (-1728)").wasCancelled,
                     "another osascript failure is not a cancellation")

        // MARK: Disk sizing (ported from upstream directorySizeMatchesWrittenBytes)

        let root = FileManager.default.temporaryDirectory
            .appending(path: "sysdata-size-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: root.appending(path: "nested"),
                                                 withIntermediateDirectories: true)
        try? Data(count: 10_000).write(to: root.appending(path: "a.bin"))
        try? Data(count: 20_000).write(to: root.appending(path: "nested/b.bin"))
        let measured = SysdataClearDiskSize.allocatedSync(at: root)
        // Allocated size rounds up to filesystem blocks, so allow one block per file.
        suite.expect(measured >= 30_000 && measured <= 30_000 + 2 * 4096,
                     "allocated size matches written bytes within one block per file: \(measured)")
        try? FileManager.default.removeItem(at: root)

        // MARK: Item rules

        suite.expect(SysdataClearSafety.safe.label == "Safe"
                     && SysdataClearSafety.review.label == "Review"
                     && SysdataClearSafety.manual.label == "Manual",
                     "safety keeps upstream's three tiers and labels")
        suite.expect(SysdataClearReclaimAction.manual("do it yourself").isManual
                     && !SysdataClearReclaimAction.removePaths([]).isManual,
                     "manual actions pair with manual safety, others do not")
        suite.expect(Set(SysdataClearProbeRegistry.all.map { String(describing: type(of: $0)) }).count
                       == SysdataClearProbeRegistry.all.count,
                     "probe registry has no duplicate probe types")
        suite.expect(SysdataClearProbeRegistry.all.count == 18,
                     "the probe registry keeps upstream's 18 probes")
        suite.expect(SysdataClearStorageCategory.allCases.contains(.trash),
                     "the Trash category is part of the breakdown")

        // MARK: Localization adapter

        suite.expect(SysdataClearLocalization.string(for: "Rescan") == "Rescan",
                     "an unknown-language lookup falls back to the English key")
        let formatted = String(format: SysdataClearLocalization.string(for: "%lld hidden"),
                               locale: .current, arguments: [3])
        suite.expect(formatted.contains("3"), "format placeholders survive the lookup")

        // MARK: Feature-hub wiring

        suite.expect(AppFeature.sysdataClear.availabilityKey == "featureAvailable.sysdataClear",
                     "the availability key follows the feature id")
        suite.expect(AppFeature.sysdataClear.enabledKeys.isEmpty,
                     "the window has no master switch; hub availability gates it")
        suite.expect(AppFeature.sysdataClear.group == .tools,
                     "Sysdata Clear lives in the Tools group")
        suite.expect(AppFeature.sysdataClear.symbolName == "internaldrive",
                     "the hub row shows the drive symbol")
        suite.expect(AppFeature.sysdataClear.installedByDefault == false,
                     "a new feature ships on the opt-in side")
        suite.expect(AppFeature.sysdataClear.permissions.contains(.fullDiskAccess),
                     "the scan declares Full Disk Access, like the Cleaner")
        suite.expect(AppFeature.sysdataClear.energyProfile == .idle,
                     "nothing runs until a wheel opens the window")

        // MARK: Radial menu wiring

        suite.expect(RadialMenuTool.sysdataClear.rawValue == "sysdataClear",
                     "the tool payload is stable")
        suite.expect(RadialMenuTool.sysdataClear.feature == .sysdataClear,
                     "the tool maps to its hub feature")
        suite.expect(RadialMenuTool.sysdataClear.isRunnable(isFeatureAvailable: { _ in true }),
                     "an installed Sysdata Clear is runnable from the wheel")
        suite.expect(!RadialMenuTool.sysdataClear.isRunnable(isFeatureAvailable: { _ in false }),
                     "an uninstalled Sysdata Clear is not runnable")
        let item = RadialMenuItem(kind: .tool, payload: RadialMenuTool.sysdataClear.rawValue)
        if let data = try? JSONEncoder().encode(item),
           let decoded = try? JSONDecoder().decode(RadialMenuItem.self, from: data) {
            suite.expect(decoded == item, "the wheel item survives a save round-trip")
        } else {
            suite.expect(false, "the wheel item encodes")
        }

        // MARK: Panel controls (sort order, Trash preference, scan state)

        MainActor.assumeIsolated { panelControls(suite) }
    }

    @MainActor private static func panelControls(_ suite: TestSuite) {
        UserDefaults.standard.removeObject(forKey: "sysdataClearSortOrder")
        UserDefaults.standard.removeObject(forKey: "sysdataClearMovesToTrash")
        let panel = SysdataClearScanModel(scansAutomatically: false)
        suite.expect(panel.sortOrder == .size,
                     "the panel starts ordered by size")
        suite.expect(panel.categories.isEmpty,
                     "an unscanned panel has no categories to expand")
        suite.expect(FeatureVisibilitySupport.features(for: .sysdataClear) == [.sysdataClear],
                     "the Sysdata Clear Settings page lives and dies with the feature")
        suite.expect(FeatureVisibilitySupport.isPageVisible(.sysdataClear,
                                                            isAvailable: { $0 == .sysdataClear }),
                     "the page shows in the sidebar while the feature is installed")
        suite.expect(!FeatureVisibilitySupport.isPageVisible(.sysdataClear,
                                                             isAvailable: { _ in false }),
                     "the page hides when the feature is uninstalled")
        suite.expect(AppFeature.sysdataClear.settingsDestination.page
                == SettingsPage.sysdataClear
                && AppFeature.sysdataClear.hasNavigableSettingsDestination,
                     "the radial menu route lands on the Sysdata Clear page")
        panel.sortOrder = .age
        suite.expect(UserDefaults.standard.string(forKey: "sysdataClearSortOrder") == "age",
                     "the sort order persists under the namespaced key")
        suite.expect(SysdataClearScanModel(scansAutomatically: false).sortOrder == .age,
                     "a fresh panel reads back the saved order")
        suite.expect(SysdataClearSortOrder.allCases.map(\.rawValue) == ["size", "age"],
                     "the sort orders keep their persisted raw values")
        suite.expect(!panel.movesToTrash,
                     "deletions go to the Trash only when the Settings switch is on")
        panel.movesToTrash = true
        suite.expect(UserDefaults.standard.bool(forKey: "sysdataClearMovesToTrash"),
                     "the Trash preference persists")
        UserDefaults.standard.removeObject(forKey: "sysdataClearSortOrder")
        UserDefaults.standard.removeObject(forKey: "sysdataClearMovesToTrash")
    }
}
