// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import ThawConcurrency
import ThawModuleKit
import TriggersCore

/// Sadoyo's Thaw feature: it loads the vendored Thaw window manager
/// (ThirdParty/Thaw) inside this app, behind the `.thaw` switch, with Thaw's
/// own settings page and menu bar item.
///
/// It follows the repository's one-binding-per-feature rule: `FeatureRuntime`
/// calls `syncWithPreferences()` at launch and whenever the feature's
/// availability, its switch, or a permission it needs changes. Nothing about
/// Thaw runs before the feature is installed, because the binding is the only
/// thing that instantiates this singleton.
///
/// IMPORTANT — what this build actually does. Only Thaw's dependency-light,
/// system-frameworks-only spine compiles into Sadoyo (`ThawConcurrency`,
/// `ThawModuleKit`, `TriggersCore`, built by `build.sh`'s `build_thaw_modules`).
/// The window-management engine (`PunktoEngine`) is vendored but not compiled:
/// it needs external SwiftPM packages, a `PlatformRuntimeKit` Mach-service
/// helper, an accessibility XPC provider, macOS 15 APIs and Swift regex. So
/// enabling `.thaw` links and boots Thaw's module contract — the module
/// identities, the profile-switch notification names, the `thaw://` request
/// builder and a `ThawConcurrency` task slot — and reports
/// `engineAvailable == false`. It performs NO window snapping, tiling, keyboard
/// navigation or Space switching. `docs/decisions/thaw-feature.md` records the
/// boundary; the settings page states it to the user.
@MainActor
final class ThawService: ObservableObject {
    static let shared = ThawService()

    /// True while the vendored modules are loaded and Thaw's surfaces are up.
    /// It says nothing about the engine; read `engineAvailable` for that.
    @Published private(set) var isRunning = false
    /// False in this build: the window-management engine is not compiled in.
    /// The settings page shows this and tells the user plainly.
    @Published private(set) var engineAvailable = false
    /// Why the feature last failed to boot, if it did. Cleared on a clean boot.
    @Published private(set) var statusMessage: String?

    /// The Thaw modules the vendored spine declares, read from
    /// `ThawModuleKit`. Loaded on enable, cleared on disable, so the linked
    /// archive is genuinely reached and the state is the service's to own.
    private(set) var moduleIDs: [ModuleIdentifier] = []
    /// The last profile-switch name Thaw would announce, built by
    /// `ThawModuleKit`'s own `ProfileSwitch` type.
    private(set) var profileSwitchNames: [ProfileSwitch.Phase: Notification.Name] = [:]
    /// The `thaw://` request Thaw's modules send, built by `TriggersCore`.
    private(set) var moduleRequestURL: URL?
    /// `ThawConcurrency`'s task slot: it owns at most one operation, so a
    /// disable cancels what an enable started and the two never overlap.
    private let slot = TaskSlot()

    private init() {}

    /// Whether the feature should be running: installed in the hub AND its
    /// switch is on. Injectable so the rule is testable without real
    /// UserDefaults. Pure (no main-actor state), so it is nonisolated.
    nonisolated static func shouldRun(
        featureInstalled: Bool = AppFeature.thaw.isAvailable,
        enabled: Bool = UserDefaults.standard.bool(forKey: DefaultsKey.thawEnabled)) -> Bool {
        featureInstalled && enabled
    }

    /// Whether this build compiled Thaw's window-management engine in. It did
    /// not, and no stored preference can change that: a hand-edited default
    /// must never make the UI claim snapping it cannot do.
    nonisolated static var engineIsCompiled: Bool { false }

    /// The modules the vendored spine ships, straight from `ThawModuleKit`.
    nonisolated static func moduleIdentifiers() -> [ModuleIdentifier] {
        ModuleIdentifier.allCases
    }

    /// The profile-switch notification name Thaw posts for a phase, built by
    /// `ThawModuleKit`. Names are host-scoped by bundle identifier, exactly as
    /// upstream Thaw scopes them, so a debug and a release host never hear
    /// each other's switches.
    nonisolated static func profileSwitchName(
        _ phase: ProfileSwitch.Phase,
        hostBundleIdentifier: String) -> Notification.Name {
        ProfileSwitch.notificationName(phase, hostBundleIdentifier: hostBundleIdentifier)
    }

    /// The `thaw://` request Thaw's modules use to ask for menu bar items,
    /// built by `TriggersCore`. Built, never opened: this build has no engine
    /// to answer it.
    nonisolated static func moduleRequestURL(
        callbackScheme: String = "sadoyo-thaw", requestID: String = "sadoyo") -> URL {
        ThawCommands.listItems(callbackScheme: callbackScheme, requestID: requestID)
    }

    /// The single start/stop decision the runtime and the settings page share.
    func syncWithPreferences() {
        if Self.shouldRun() {
            start()
        } else {
            stop()
        }
    }

    /// Loads the spine. Idempotent: a second call while running does nothing.
    func start() {
        guard !isRunning, Self.shouldRun() else { return }
        // The host Thaw's modules belong to: this app's bundle identifier, the
        // same value upstream reads from `ModuleLaunchEnvironment`.
        let host = Bundle.main.bundleIdentifier ?? "com.sadoyo.app"
        moduleIDs = Self.moduleIdentifiers()
        profileSwitchNames = [
            .willApply: Self.profileSwitchName(.willApply, hostBundleIdentifier: host),
            .didApply: Self.profileSwitchName(.didApply, hostBundleIdentifier: host),
        ]
        moduleRequestURL = Self.moduleRequestURL()
        engineAvailable = Self.engineIsCompiled
        // A ThawConcurrency slot for the one operation this build owns: it
        // publishes the state above and asks for nothing. The engine's work
        // would live behind the same slot, and stop() would cancel it the same
        // way.
        slot.replace { [weak self] _ in
            self?.isRunning = true
            self?.statusMessage = nil
        }
    }

    /// Tears the loaded state down. Safe to call when not running. A re-enable
    /// loads afresh.
    func stop() {
        slot.cancel()
        moduleIDs = []
        profileSwitchNames = [:]
        moduleRequestURL = nil
        isRunning = false
        engineAvailable = Self.engineIsCompiled
        statusMessage = nil
    }
}
