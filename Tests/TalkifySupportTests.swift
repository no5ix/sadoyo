// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The platform policy every Talkify activation path asks before it starts
/// anything.
///
/// The feature dictates through Apple's speech analyzer, shapes prompts through
/// FoundationModels and translates with the Translation framework: all macOS 26
/// declarations, all Apple Silicon only. Sadoyo itself is deployed on macOS 14,
/// so the whole feature hangs off this one type, and the two rules a regression
/// can break are the gate itself (a version and a hardware answer have to be
/// decided together, not one after the other) and the order the reasons are
/// reported in — the settings page shows the first reason it is told, so a
/// reason that is not the one that stops the feature first tells the person to
/// flip a switch that would not help.
///
/// What this cannot prove from the test image is recorded at each check: the
/// settings page's rendering, the microphone actually opening, and the runtime
/// actually starting are macOS-app behaviour, not a rule in this type.
enum TalkifySupportTests {
    private static func source(_ path: String) -> String {
        (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
    }

    static func run(_ suite: TestSuite) {
        platformGate(suite)
        isEnabledNeedsIslandAndSwitch(suite)
        blockerOrder(suite)
        activationPathsAskThePolicy(suite)
    }

    // MARK: - The gate

    private static func platformGate(_ suite: TestSuite) {
        suite.expect(TalkifySupport.requiredMajorVersion == 26,
                     "the feature names macOS 26 as its floor, got \(TalkifySupport.requiredMajorVersion)")

        // Both halves have to hold: the version alone and the hardware alone
        // each say "supported" for one of these, so a gate that lost the
        // hardware clause would start the feature on an Intel Mac, and one
        // that lost the version clause would start it on macOS 14.
        suite.expect(!TalkifySupport.isSupported(majorVersion: 14, isAppleSilicon: true)
                         && !TalkifySupport.isSupported(majorVersion: 15, isAppleSilicon: true)
                         && !TalkifySupport.isSupported(majorVersion: 25, isAppleSilicon: true)
                         && !TalkifySupport.isSupported(majorVersion: 25, isAppleSilicon: false),
                     "an older system is never supported, on any hardware")
        suite.expect(!TalkifySupport.isSupported(majorVersion: 26, isAppleSilicon: false)
                         && !TalkifySupport.isSupported(majorVersion: 27, isAppleSilicon: false)
                         && !TalkifySupport.isSupported(majorVersion: 99, isAppleSilicon: false),
                     "an Intel Mac is never supported, on any system release")
        suite.expect(TalkifySupport.isSupported(majorVersion: 26, isAppleSilicon: true)
                         && TalkifySupport.isSupported(majorVersion: 27, isAppleSilicon: true)
                         && TalkifySupport.isSupported(majorVersion: 99, isAppleSilicon: true),
                     "macOS 26 and later on Apple Silicon is supported")
        // The floor is exact: 25 on Apple Silicon is the case a version bump of
        // the constant alone would silently start supporting.
        suite.expect(!TalkifySupport.isSupported(majorVersion: TalkifySupport.requiredMajorVersion - 1,
                                                 isAppleSilicon: true)
                         && TalkifySupport.isSupported(majorVersion: TalkifySupport.requiredMajorVersion,
                                                       isAppleSilicon: true),
                     "the gate opens exactly at the stated floor")
        for major in 12...30 {
            suite.expect(TalkifySupport.isSupported(majorVersion: major, isAppleSilicon: false) == false,
                         "no release at all runs the feature on Intel, found \(major) supported")
            suite.expect(TalkifySupport.isSupported(majorVersion: major, isAppleSilicon: true)
                             == (major >= TalkifySupport.requiredMajorVersion),
                         "on Apple Silicon the only question is the release, at \(major)")
        }

        // The live answer is the same rule applied to the running machine, so a
        // gate built from a second copy of the version check cannot drift.
        let running = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        suite.expect(TalkifySupport.isSupported(on: .processInfo, isAppleSilicon: true)
                         == (running >= TalkifySupport.requiredMajorVersion),
                     "the process gate reads its version from the process, running \(running)")
        suite.expect(!TalkifySupport.isSupported(on: .processInfo, isAppleSilicon: false),
                     "the process gate still refuses Intel hardware")
        suite.expect(TalkifySupport.isSupported
                         == TalkifySupport.isSupported(majorVersion: running,
                                                       isAppleSilicon: TalkifySupport.isAppleSilicon),
                     "the machine's own answer is the policy applied to the machine")
        // Sadoyo is built arm64 and this suite runs on the shipped architecture,
        // so the hardware read is true here. A Rosetta-translated process is the
        // case the read exists for, and only a real Intel install can test it.
        suite.expect(TalkifySupport.isAppleSilicon
                         == (TalkifySupport.isSupported(on: .processInfo, isAppleSilicon: true)
                             && TalkifySupport.isSupported),
                     "the running machine reports the hardware the gate reads")
    }

    // MARK: - The switch and the island

    private static func isEnabledNeedsIslandAndSwitch(_ suite: TestSuite) {
        let domain = "com.vorssaint.tests.talkify-support"
        let defaults = UserDefaults(suiteName: domain)!
        defaults.removePersistentDomain(forName: domain)
        defer { defaults.removePersistentDomain(forName: domain) }

        // Nothing written at all: an island that is not installed leaves the
        // feature with nowhere to draw, so the switch is off with it.
        defaults.set(true, forKey: DefaultsKey.talkifyEnabled)
        suite.expect(!TalkifySupport.isEnabled(in: defaults),
                     "the feature is off while the island is not available")

        defaults.set(true, forKey: AppFeature.notch.availabilityKey)
        defaults.set(false, forKey: DefaultsKey.notchEnabled)
        suite.expect(!TalkifySupport.isEnabled(in: defaults),
                     "the feature is off while the island's own switch is off")

        defaults.set(true, forKey: DefaultsKey.notchEnabled)
        suite.expect(TalkifySupport.isEnabled(in: defaults),
                     "an available island and the feature's own switch on is enabled")

        defaults.set(false, forKey: DefaultsKey.talkifyEnabled)
        suite.expect(!TalkifySupport.isEnabled(in: defaults),
                     "turning the feature's own switch off is enough to disable it")
        // Enabled is exactly the island's own state and the feature's switch,
        // and neither alone is enough: every combination is stated.
        for island in [true, false] {
            for feature in [true, false] {
                defaults.set(island, forKey: AppFeature.notch.availabilityKey)
                defaults.set(island, forKey: DefaultsKey.notchEnabled)
                defaults.set(feature, forKey: DefaultsKey.talkifyEnabled)
                suite.expect(TalkifySupport.isEnabled(in: defaults)
                                 == (NotchSupport.isEnabled(in: defaults) && feature
                                     && feature == defaults.bool(forKey: DefaultsKey.talkifyEnabled)),
                             "enabled means the island is on and the switch is on: island \(island) switch \(feature)")
                suite.expect(TalkifySupport.isEnabled(in: defaults) == (island && feature),
                             "the two switches decide together: island \(island) switch \(feature)")
            }
        }

        // `isReady` is the state in which a service may start: it is the
        // machine's support and the switches together, so it can never be true
        // while `isEnabled` is false.
        defaults.set(true, forKey: AppFeature.notch.availabilityKey)
        defaults.set(true, forKey: DefaultsKey.notchEnabled)
        defaults.set(true, forKey: DefaultsKey.talkifyEnabled)
        suite.expect(NotchSupport.isEnabled(in: defaults) && TalkifySupport.isEnabled(in: defaults),
                     "the switches are both on for the readiness check")
        suite.expect(TalkifySupport.isReady(in: defaults) == TalkifySupport.isSupported,
                     "ready is enabled-and-runnable on this machine")
        defaults.set(false, forKey: DefaultsKey.notchEnabled)
        suite.expect(!TalkifySupport.isReady(in: defaults),
                     "a running system with the island off is never ready")
        defaults.set(false, forKey: DefaultsKey.talkifyEnabled)
        suite.expect(!TalkifySupport.isReady(in: defaults),
                     "a running system with the switch off is never ready")
    }

    // MARK: - Why the switch is off, in order

    private static func blockerOrder(_ suite: TestSuite) {
        let domain = "com.vorssaint.tests.talkify-support-blocker"
        let defaults = UserDefaults(suiteName: domain)!
        defaults.removePersistentDomain(forName: domain)
        defer { defaults.removePersistentDomain(forName: domain) }

        // The platform branch is decided by the running machine, which this
        // suite cannot change, so every expectation below states both halves
        // of the rule: on a machine that can run the feature the platform
        // blocker never appears, and on one that cannot it outranks everything
        // the preferences can say.
        let supported = TalkifySupport.isSupported
        func expected(_ blocker: TalkifySupport.Blocker) -> TalkifySupport.Blocker {
            supported ? blocker : .platform
        }

        // Nothing written: no island at all.
        suite.expect(TalkifySupport.blocker(in: defaults) == expected(.islandOff),
                     "an uninstalled island is the reason, got \(describe(TalkifySupport.blocker(in: defaults)))")

        // The feature's switch on, the island off: the island is reported, not
        // "you have not turned it on". This is the ordering the settings page
        // depends on — the switch is on here, so `.off` would be a lie.
        defaults.set(true, forKey: DefaultsKey.talkifyEnabled)
        defaults.set(true, forKey: AppFeature.notch.availabilityKey)
        defaults.set(false, forKey: DefaultsKey.notchEnabled)
        suite.expect(TalkifySupport.blocker(in: defaults) == expected(.islandOff),
                     "the island's own switch off outranks a switch that is already on, got \(describe(TalkifySupport.blocker(in: defaults)))")

        // The island is installed but not enabled: still the island's doing.
        defaults.set(true, forKey: DefaultsKey.notchEnabled)
        defaults.set(false, forKey: DefaultsKey.talkifyEnabled)
        suite.expect(TalkifySupport.blocker(in: defaults) == expected(.off),
                     "with the island on, the feature's own switch off is the reason, got \(describe(TalkifySupport.blocker(in: defaults)))")

        // Both on: no reason at all.
        defaults.set(true, forKey: DefaultsKey.talkifyEnabled)
        suite.expect(TalkifySupport.blocker(in: defaults) == nil,
                     "an enabled island and an enabled feature leave no blocker, got \(describe(TalkifySupport.blocker(in: defaults)))")

        defaults.set(false, forKey: AppFeature.notch.availabilityKey)
        suite.expect(TalkifySupport.blocker(in: defaults) == expected(.islandOff),
                     "uninstalling the island takes the reason back off the feature's switch")

        // The three blockers are distinguishable, and the settings page has one
        // message per case: collapsing two of them into one string would tell
        // the person to flip a switch that is not the problem.
        suite.expect(TalkifySupport.Blocker.platform != TalkifySupport.Blocker.islandOff
                         && TalkifySupport.Blocker.islandOff != TalkifySupport.Blocker.off
                         && TalkifySupport.Blocker.platform != TalkifySupport.Blocker.off,
                     "the three blockers are three distinct reasons")

        // Every blocker the defaults can produce keeps `isReady` false, so the
        // page never says "off" over a service that is running.
        for island in [true, false] {
            for feature in [true, false] {
                defaults.set(island, forKey: AppFeature.notch.availabilityKey)
                defaults.set(island, forKey: DefaultsKey.notchEnabled)
                defaults.set(feature, forKey: DefaultsKey.talkifyEnabled)
                let ready = TalkifySupport.isReady(in: defaults)
                suite.expect((TalkifySupport.blocker(in: defaults) == nil) == ready,
                             "a blocker means not ready and no blocker means ready: island \(island) switch \(feature)")
            }
        }
    }

    private static func describe(_ blocker: TalkifySupport.Blocker?) -> String {
        switch blocker {
        case .none: return "nil"
        case .platform: return "platform"
        case .islandOff: return "islandOff"
        case .off: return "off"
        }
    }

    // MARK: - The paths that ask

    /// `TalkifySupport` states the rule; the runtime only exists because the
    /// coordinator applies it. The settings page's warning and the app
    /// delegate's start are read as source, matching the source-assertion
    /// pattern the identity contract uses, because a running app's switch,
    /// island and macOS release are not something the test image can set.
    private static func activationPathsAskThePolicy(_ suite: TestSuite) {
        let coordinator = source("Sources/Vorssaint/Services/Talkify/TalkifyCoordinator.swift")
        suite.expect(!coordinator.isEmpty, "the coordinator reads for the policy contract")
        let apply = coordinator.components(separatedBy: "func applyEnabledState()").dropFirst().first?
            .components(separatedBy: "\n    }").first ?? ""
        suite.expect(apply.contains("TalkifySupport.isReady(")
                         && apply.contains("startRuntime()") && apply.contains("stopRuntime()"),
                     "the runtime exists exactly while the policy says ready")
        let start = coordinator.components(separatedBy: "private func startRuntime()").dropFirst().first?
            .components(separatedBy: "\n    }").first ?? ""
        suite.expect(start.contains("#available(macOS 26.0, *)"),
                     "the runtime is built only on a system release that can run it")
        suite.expect(coordinator.contains("var blocker: TalkifySupport.Blocker? { TalkifySupport.blocker() }"),
                     "the settings page's reasons are the policy's own, not a second copy")
        suite.expect(coordinator.contains("guard #available(macOS 26.0, *) else { return }"),
                     "a menu action on an older system is a no-op, not a half-built service")

        let support = source("Sources/Vorssaint/Services/Talkify/TalkifySupport.swift")
        let blockerBody = support.components(separatedBy: "static func blocker(").dropFirst().first?
            .components(separatedBy: "\n    }").first ?? ""
        let platform = blockerBody.range(of: ".platform")?.lowerBound
        let island = blockerBody.range(of: ".islandOff")?.lowerBound
        let off = blockerBody.range(of: ".off")?.lowerBound
        suite.expect([platform, island, off].allSatisfy { $0 != nil }
                         && platform! < island! && island! < off!,
                     "blocker(in:) tests the platform first, then the island, then the switch")
        suite.expect(blockerBody.contains("!isSupported") && blockerBody.contains("NotchSupport.isEnabled(in:")
                         && blockerBody.contains("DefaultsKey.talkifyEnabled"),
                     "the three reasons are read from the three sources of truth, not from cached state")
    }
}
