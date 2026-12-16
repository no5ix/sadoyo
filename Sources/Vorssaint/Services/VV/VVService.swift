// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import SillHostCore

/// Sadoyo's VV feature: it runs the vendored Sill macOS host (the
/// `StreamCoordinator`, `StreamProtocol` and `SillAudio` modules under
/// ThirdParty/VV) inside this app, so the original Sill iOS client pairs with
/// Sadoyo over the local network and drives this Mac remotely.
///
/// It follows the repository's one-binding-per-feature rule: `FeatureRuntime`
/// calls `syncWithPreferences()` at launch and whenever the feature's
/// availability, its switch, or a permission it needs changes. The feature
/// lives in the Features hub (`.vv`); installing it and turning its switch on
/// starts the server immediately and on every later launch. Nothing about the
/// host runs before the feature is installed, because the binding is the only
/// thing that instantiates this singleton.
///
/// The host is built the way Sill's own menu bar app builds it (`AppModel`):
/// the same coordinator under the AppKit run loop that is already this app's
/// `NSApplication`, asking for no permission at launch, with a persistent
/// identity store so a paired device stays paired across restarts.
@MainActor
final class VVService: ObservableObject {
    static let shared = VVService()

    /// True while the host is streaming and its door is open.
    @Published private(set) var isRunning = false
    /// The pairing code shown to the user, grouped for reading off, and the
    /// matching `sill://` link. Cleared when the host stops.
    @Published private(set) var pairingCode: String?
    @Published private(set) var pairingURL: String?
    /// Why the host last failed to start, if it did. Cleared on a clean start.
    @Published private(set) var statusMessage: String?
    /// A keychain/store problem that leaves remote access unavailable while
    /// the home door still works.
    @Published private(set) var identityProblem: String?

    private var coordinator: StreamCoordinator?
    private var remote: RemoteAccess?
    /// The host's live target config. Device-initiated quality changes flow
    /// back through it (mirrors Sill's `AppModel`), so a device's change and a
    /// Sadoyo settings change never undo each other.
    private var config = VVService.makeConfig()

    private init() {}

    /// Whether the host should be running: the feature is installed in the hub
    /// AND its switch is on. Injectable so the rule is testable without real
    /// UserDefaults. Pure (no main-actor state), so it is nonisolated.
    nonisolated static func shouldRun(
        featureInstalled: Bool = AppFeature.vv.isAvailable,
        enabled: Bool = UserDefaults.standard.bool(forKey: DefaultsKey.vvEnabled)) -> Bool {
        featureInstalled && enabled
    }

    /// The host's configuration: Sill.app's defaults, overridden by Sadoyo's
    /// stored knobs. Every field is validated again by the coordinator, so a
    /// hand-edited default can never put the host in an unsupported state.
    nonisolated static func makeConfig(defaults: UserDefaults = .standard) -> HostConfig {
        var c = HostConfig.app
        c.remoteAccess = defaults.bool(forKey: DefaultsKey.vvRemoteAccess)
        c.requirePairing = defaults.bool(forKey: DefaultsKey.vvRequirePairing)
        c.internetAccess = defaults.bool(forKey: DefaultsKey.vvInternetAccess)
        c.sendAudio = defaults.bool(forKey: DefaultsKey.vvSendAudio)
        c.shareClipboard = defaults.bool(forKey: DefaultsKey.vvShareClipboard)
        c.shareFiles = defaults.bool(forKey: DefaultsKey.vvShareFiles)
        c.virtualDisplay = defaults.bool(forKey: DefaultsKey.vvVirtualDisplay)
        return c
    }

    /// The single start/stop decision the runtime and the settings page share.
    func syncWithPreferences() {
        if Self.shouldRun() {
            start()
        } else {
            stop()
        }
    }

    /// Starts the host. Idempotent: a second call while running does nothing.
    func start() {
        guard coordinator == nil, Self.shouldRun() else { return }
        let config = Self.makeConfig()
        self.config = config
        let remote = makeRemoteAccess(config: config)
        Task { @MainActor in
            do {
                // The identity is made before the coordinator: its TLS tag goes
                // into the first Bonjour registration and the home door's TLS.
                let c = try StreamCoordinator(config: config, appKitLoop: true, remote: remote,
                                              homePairing: true, testHooks: false, displayGuard: true)
                c.keepRunningOnListenerFailure()
                // A device's change is laid over the stored config, never over
                // the host's live value, then handed back as the new target.
                c.onDeviceSettingsChange = { [weak self] change, away in
                    guard let self else { return config }
                    self.config = away ? self.config.applyingAway(change) : self.config.applying(change)
                    return self.config
                }
                self.remote = remote
                self.coordinator = c
                self.identityProblem = remote.identityProblem
                await c.start(preselect: nil, promptForPermissions: false)
                // Open the pairing window so the user can read the code out of
                // the settings page; it reopens itself when a device asks.
                remote.openPairing(requestedBy: nil)
                self.isRunning = true
                self.statusMessage = nil
            } catch {
                self.coordinator = nil
                self.remote = nil
                self.isRunning = false
                self.statusMessage = "\(error)"
            }
        }
    }

    /// Stops the host and tears its resources down. Safe to call when not
    /// running. A re-enable builds a fresh coordinator.
    func stop() {
        guard let c = coordinator else {
            isRunning = false
            pairingCode = nil
            pairingURL = nil
            return
        }
        coordinator = nil
        remote = nil
        isRunning = false
        pairingCode = nil
        pairingURL = nil
        identityProblem = nil
        // The host's full teardown: releases the doors, the injector, the
        // audio pipeline, the encoder, and any virtual display it made.
        c.shutdownForExit()
    }

    /// Applies a settings change while running. Quality knobs move the live
    /// target in place; the knobs that open, close, or rebuild a door need a
    /// clean restart, which is exactly what the hub's toggle and the settings
    /// page's switches trigger.
    func applyConfigChange() {
        guard coordinator != nil else { return }
        let next = Self.makeConfig()
        // The knobs that move a listener / door: restarting is the safe path,
        // mirroring the coordinator's own restart rule.
        let doorChanging = next.remoteAccess != config.remoteAccess
            || next.requirePairing != config.requirePairing
            || next.internetAccess != config.internetAccess
            || next.virtualDisplay != config.virtualDisplay
        if doorChanging {
            config = next
            restart()
            return
        }
        config = next
        coordinator?.setTarget(next)
    }

    /// Restarts the host so the new door configuration takes effect.
    func restart() {
        stop()
        start()
    }

    private func makeRemoteAccess(config: HostConfig) -> RemoteAccess {
        // The identity lives in the login keychain (the app is not signed with
        // a keychain-access-groups entitlement), so a paired iOS device stays
        // paired across launches. A keychain failure leaves the home door
        // closed and remote access unavailable, never crashes the app.
        let remote = RemoteAccess(store: KeychainIdentityStore())
        remote.userWindowsOpenRemoteDoor = config.remoteAccess
        remote.reopensPairing = true
        remote.onPairingOffer = { [weak self] offer in
            Task { @MainActor in
                self?.pairingCode = offer.groupedCode
                self?.pairingURL = offer.url
            }
        }
        return remote
    }
}
