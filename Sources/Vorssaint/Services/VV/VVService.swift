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
    /// The host's live status snapshot (addresses, port state, paired devices,
    /// stream state). `HostStatus` is an `@Observable` model, so the settings
    /// page reads its properties and redraws as they change. nil when stopped.
    @Published private(set) var hostStatus: HostStatus?

    private var coordinator: StreamCoordinator?
    private var remote: RemoteAccess?
    /// The start/stop lifecycle gate: see `VVStartGate`. It decides
    /// whether a start may begin and whether a start that has finished
    /// building its host may publish it, so a stop or a newer start
    /// during the build never leaves a duplicate host behind.
    private var startGate = VVStartGate()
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
        // Connectivity: the home door's peer-to-peer (AWDL) reach, the remote
        // door, its port, internet reach, and who the doors admit.
        c.directWireless = defaults.bool(forKey: DefaultsKey.vvDirectWireless)
        c.remoteAccess = defaults.bool(forKey: DefaultsKey.vvRemoteAccess)
        c.remotePort = defaults.integer(forKey: DefaultsKey.vvRemotePort)
        c.internetAccess = defaults.bool(forKey: DefaultsKey.vvInternetAccess)
        c.requirePairing = defaults.bool(forKey: DefaultsKey.vvRequirePairing)
        // Streaming: frame-rate ceiling, quality (Mbps -> bits per second) and
        // resolution (capture scale 1 = points, 2 = Retina), home and away.
        c.maxFPS = defaults.integer(forKey: DefaultsKey.vvMaxFPS)
        c.bitrate = defaults.integer(forKey: DefaultsKey.vvBitrateMbps) * 1_000_000
        c.captureScale = CGFloat(defaults.integer(forKey: DefaultsKey.vvCaptureScale))
        c.awayBitrate = defaults.integer(forKey: DefaultsKey.vvAwayBitrateMbps) * 1_000_000
        c.awayCaptureScale = CGFloat(defaults.integer(forKey: DefaultsKey.vvAwayCaptureScale))
        c.prioritizeSpeed = defaults.bool(forKey: DefaultsKey.vvPrioritizeSpeed)
        // Behavior beyond the switches: clipboard images, files and their
        // folder (empty string means the host's own Downloads default).
        c.sendAudio = defaults.bool(forKey: DefaultsKey.vvSendAudio)
        c.shareClipboard = defaults.bool(forKey: DefaultsKey.vvShareClipboard)
        c.shareClipboardImages = defaults.bool(forKey: DefaultsKey.vvShareClipboardImages)
        c.shareFiles = defaults.bool(forKey: DefaultsKey.vvShareFiles)
        c.filesFolder = defaults.string(forKey: DefaultsKey.vvFilesFolder).flatMap {
            $0.isEmpty ? nil : $0
        }
        // Displays: virtual display for picked windows, the headless safety
        // net, and the shared Virtual Desktop with its size and refresh rate.
        c.virtualDisplay = defaults.bool(forKey: DefaultsKey.vvVirtualDisplay)
        c.headlessDisplay = defaults.bool(forKey: DefaultsKey.vvHeadlessDisplay)
        c.virtualDesktop = defaults.bool(forKey: DefaultsKey.vvVirtualDesktop)
        c.virtualDesktopSize = defaults.string(forKey: DefaultsKey.vvVirtualDesktopSize) ?? "device"
        c.virtualDesktopHz = defaults.integer(forKey: DefaultsKey.vvVirtualDesktopHz)
        c.virtualDesktopApps = defaults.bool(forKey: DefaultsKey.vvVirtualDesktopApps)
        c.virtualDesktopWait = HostConfig.VirtualDesktopWait(rawValue: defaults.integer(forKey: DefaultsKey.vvVirtualDesktopWait)) ?? .short
        // Devices: the off-console view, the darken-screen policy, and the
        // lock-on-leave policy. Darken is stored as 0/1/2 (off/away/any); the
        // waits are stored as their seconds (5/30), which is the host's raw form.
        c.offConsoleView = defaults.bool(forKey: DefaultsKey.vvOffConsoleView)
        c.darkenScreen = Self.darken(from: defaults.integer(forKey: DefaultsKey.vvDarkenScreen))
        c.darkenKeysLock = defaults.bool(forKey: DefaultsKey.vvDarkenKeysLock)
        c.darkenVoiceOverLocks = defaults.bool(forKey: DefaultsKey.vvDarkenVoiceOverLocks)
        c.darkenSilencesSpeakers = defaults.bool(forKey: DefaultsKey.vvDarkenSilencesSpeakers)
        c.darkenHidesPointer = defaults.bool(forKey: DefaultsKey.vvDarkenHidesPointer)
        c.darkenCoversDrops = defaults.bool(forKey: DefaultsKey.vvDarkenCoversDrops)
        c.darkenWait = HostConfig.DarkenWait(rawValue: defaults.integer(forKey: DefaultsKey.vvDarkenWait)) ?? .short
        c.lockAfterSession = defaults.bool(forKey: DefaultsKey.vvLockAfterSession)
        c.lockSleepsDisplay = defaults.bool(forKey: DefaultsKey.vvLockSleepsDisplay)
        c.lockOnlyAfterAway = defaults.bool(forKey: DefaultsKey.vvLockOnlyAfterAway)
        c.lockNotAfterUnlockHere = defaults.bool(forKey: DefaultsKey.vvLockNotAfterUnlockHere)
        c.lockWait = HostConfig.LockWait(rawValue: defaults.integer(forKey: DefaultsKey.vvLockWait)) ?? .long
        return c
    }

    /// The stored `vvDarkenScreen` int (0/1/2) to the host's `Darken`. The
    /// settings page keeps a "Darken this Mac's screen" switch and a
    /// "Only while a device is away from home" switch; the pair resolves to
    /// off / away / any, and only that resolved value is persisted here.
    nonisolated static func darken(from value: Int) -> HostConfig.Darken {
        switch value {
        case 1: return .away
        case 2: return .any
        default: return .off
        }
    }

    /// The folder files a device sends are saved to: the stored path, or the
    /// host's own default (Downloads). Mirrors the host's `filesFolder` rule so
    /// the settings page's "Show in Finder" opens the same place the host uses.
    nonisolated static func filesFolderURL(
        defaults: UserDefaults = .standard) -> URL {
        if let stored = defaults.string(forKey: DefaultsKey.vvFilesFolder), !stored.isEmpty {
            return URL(fileURLWithPath: stored)
        }
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        return downloads?.appendingPathComponent("Sill")
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads/Sill")
    }

    /// The single start/stop decision the runtime and the settings page share.
    func syncWithPreferences() {
        if Self.shouldRun() {
            start()
        } else {
            stop()
        }
    }

    /// Starts the host. Idempotent: a second call while running, or while a
    /// previous start is still in flight, does nothing. The coordinator is
    /// published only after `c.start(...)` returns and the start's
    /// generation is still current, so a `stop()` during the start tears
    /// the new host down instead of leaving it running unpublished.
    func start() {
        guard coordinator == nil, Self.shouldRun(), let generation = startGate.begin() else { return }
        let config = Self.makeConfig()
        self.config = config
        Task { @MainActor [self] in
            defer { startGate.end(generation) }
            do {
                // The host's log ring and file, as Sill.app configures them:
                // without this the host's lines reach only stdout, which
                // Finder launches discard.
                HostLog.shared.configure(keepLines: 200, fileURL: Self.logFileURL())
                let remote = try makeRemoteAccess(config: config)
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
                await c.start(preselect: nil, promptForPermissions: false)
                // A stop (or a newer start) landed while the host was
                // starting: this host was never published, so tear it down
                // here rather than leaving a second host running beside
                // whatever replaced it.
                guard startGate.shouldPublish(generation) else {
                    c.shutdownForExit()
                    return
                }
                self.remote = remote
                self.coordinator = c
                self.hostStatus = c.status
                self.identityProblem = remote.identityProblem
                // Open the pairing window so the user can read the code out of
                // the settings page; it reopens itself when a device asks.
                remote.openPairing(requestedBy: nil)
                self.isRunning = true
                self.statusMessage = nil
            } catch {
                // Only the current start reports its failure: a superseded
                // start must not clear a newer host's published state.
                guard startGate.shouldPublish(generation) else { return }
                self.coordinator = nil
                self.remote = nil
                self.isRunning = false
                self.statusMessage = "\(error)"
            }
        }
    }

    /// Stops the host and tears its resources down. Safe to call when not
    /// running. A re-enable builds a fresh coordinator. A start still in
    /// flight is invalidated by the generation bump: it tears its own
    /// host down when its `c.start(...)` returns instead of publishing
    /// it, so toggling the switch during a start never strands a host.
    func stop() {
        startGate.invalidate()
        guard let c = coordinator else {
            isRunning = false
            pairingCode = nil
            pairingURL = nil
            return
        }
        coordinator = nil
        hostStatus = nil
        remote = nil
        isRunning = false
        pairingCode = nil
        pairingURL = nil
        identityProblem = nil
        // The host's full teardown: releases the doors, the injector, the
        // audio pipeline, the encoder, and any virtual display it made.
        c.shutdownForExit()
    }

    /// Applies a settings change while running. `setTarget` is the host's one
    /// live entry point: it lays quality, clipboard, images, off-console view,
    /// lock and darkening, files and the virtual display straight onto the
    /// running host, restarting the encode pipeline only where a change needs
    /// it. Its adopt path also rebinds the Direct-Wireless listener
    /// (`setPeerToPeer`) and the remote door (`RemoteAccess.apply`) in place, so
    /// no full server restart is needed for the door switches.
    func applyConfigChange() {
        guard let c = coordinator else { return }
        let next = Self.makeConfig()
        config = next
        c.setTarget(next)
    }

    /// Restarts the host so the new door configuration takes effect.
    func restart() {
        stop()
        start()
    }

    /// Opens the pairing window on demand, the menu bar's "Pair iPhone or
    /// iPad". Safe when not running (the door is closed).
    func openPairingWindow() {
        remote?.openPairing(requestedBy: nil)
    }

    /// The menu bar's "Pair iPhone or iPad": make sure a pairing code exists,
    /// starting the host if it is off. Sadoyo shows the code on the VV settings
    /// page (published through `onPairingOffer`), not as a floating window, so
    /// the caller pairs the settings page with this.
    func requestPairing() {
        if isRunning {
            remote?.openPairing(requestedBy: nil)
        } else {
            start()   // start() opens the pairing window and publishes the code
        }
    }

    /// This app's own identity directory for the Sill host: Application
    /// Support/<bundle id>/SillHost. Per-bundle, so the Developer variant and
    /// the Release bundle own separate identities (docs/app-identity.md). The
    /// identity is plain files (docs/decisions/0032-ai-and-sill-secrets-in-plain-storage.md),
    /// mode 0600 each, not Keychain items, so a rebuilt app is not asked for
    /// the login keychain password to read its own pairing identity.
    /// Where the host's lines go (HostLog): ~/Library/Logs/Sadoyo/Sill.log,
    /// as Sill.app keeps ~/Library/Logs/Sill/Sill.log. The sink creates
    /// the directory; a missing library URL falls back to the home folder.
    private static func logFileURL() -> URL {
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        return library.appendingPathComponent("Logs/Sadoyo/Sill.log")
    }

    private static func identityDirectory() -> URL {
        let support = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support")
        let owner = Bundle.main.bundleIdentifier ?? "com.sadoyo.app"
        return support.appendingPathComponent(owner, isDirectory: true)
            .appendingPathComponent("SillHost", isDirectory: true)
    }

    private func makeRemoteAccess(config: HostConfig) throws -> RemoteAccess {
        // The identity lives in plain files under Application Support
        // (docs/decisions/0032-ai-and-sill-secrets-in-plain-storage.md), so a
        // paired iOS device stays paired across launches and rebuilt builds
        // are never asked for the login keychain password. The store's flock
        // keeps a second Sadoyo host out of the same directory; a store that
        // cannot open leaves the home door closed and remote access
        // unavailable, never crashes the app. A signed build that wants
        // Keychain-grade identity has KeychainIdentityStore ready for it.
        let remote = RemoteAccess(store: try FileIdentityStore(directory: Self.identityDirectory()))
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

/// The start/stop lifecycle rule for `VVService.start()`/`stop()`.
///
/// Building a host is asynchronous (`await c.start(...)`), and the
/// coordinator used to be published only inside that Task. A second
/// `start()` in the meantime passed the `coordinator == nil` guard and
/// built a second host, and a `stop()` in the meantime returned without
/// stopping anything, leaving the first host running unpublished. Two
/// live hosts share the vendored host's singletons (`SessionLock`,
/// `Stats`, `HostLog`) and both capture and advertise, so a device
/// connecting to the wrong one sees undefined behavior.
///
/// `begin()` admits at most one start at a time and hands it a
/// generation; `invalidate()` (every `stop()`) bumps the generation and
/// frees the slot, so a start still building finds `shouldPublish`
/// false and tears its own host down instead of publishing it. Pure
/// and nonisolated so the rule is testable without a host.
nonisolated struct VVStartGate {
    private var current = 0
    private var inFlight: Int?

    /// Admits a start and returns its generation, or nil while another
    /// start is in flight.
    mutating func begin() -> Int? {
        guard inFlight == nil else { return nil }
        inFlight = current
        return current
    }

    /// Whether the start carrying `generation` may publish its host:
    /// only the start that is still current and still in flight.
    func shouldPublish(_ generation: Int) -> Bool {
        inFlight == generation && generation == current
    }

    /// The start carrying `generation` finished building (published or
    /// torn down): free the slot if it is still this start's.
    mutating func end(_ generation: Int) {
        if inFlight == generation { inFlight = nil }
    }

    /// A stop: invalidate every start in flight and free the slot, so a
    /// replacement start may begin at once and the superseded start's
    /// `shouldPublish` stays false.
    mutating func invalidate() {
        current += 1
        inFlight = nil
    }
}
