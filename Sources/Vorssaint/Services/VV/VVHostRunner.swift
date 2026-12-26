// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import SillHostCore
import StreamProtocol

/// The host side of one VV run, as the lifecycle runner drives it. The
/// real implementation is `StreamCoordinator`; tests substitute fakes.
protocol VVHostControlling: AnyObject {
    /// The live status, read where the UI reads it: the main actor. Spelled
    /// as a main-actor requirement so `StreamCoordinator`'s main-actor
    /// `status` satisfies it in its own isolation domain instead of crossing
    /// a nonisolated protocol boundary (the Swift 6 `ConformanceIsolation`
    /// warning). The runner's drain loop never reads it; `VVService`
    /// (`@MainActor`) is the only reader.
    @MainActor var status: HostStatus { get }
    func start() async throws
    func shutdown() async
    func setTarget(_ config: HostConfig) async -> Bool
}

/// The pairing and remote-access side of one VV run. The real
/// implementation is `RemoteAccess`; tests substitute fakes.
protocol VVRemoteAccess: AnyObject {
    func openPairing(requestedBy: String?) async
}

/// One host run: a coordinator and its remote access, built together so
/// the identity the coordinator advertises matches the one the door
/// verifies.
struct VVHostBundle {
    let coordinator: any VVHostControlling
    let remote: any VVRemoteAccess
    /// Captured at construction: a constant of the store the door was
    /// built with.
    let identityProblem: String?
}

extension StreamCoordinator: VVHostControlling {
    // The async members hop to the main actor properly. `status` needs no
    // witness here: the protocol requirement is @MainActor, so the class's
    // own main-actor property satisfies it without an isolation crossing.
    nonisolated func start() async throws {
        await start(preselect: nil, promptForPermissions: false)
    }
    nonisolated func shutdown() async {
        // The coordinator's reusable shutdown, renamed so this witness
        // cannot call itself.
        await shutdownForReuse()
    }
    nonisolated func setTarget(_ config: HostConfig) async -> Bool {
        // MainActor.run picks the coordinator's synchronous main-actor
        // setTarget: an async member is not viable in the run body, so
        // this cannot recurse into the witness.
        await MainActor.run { self.setTarget(config) }
    }
}

extension RemoteAccess: VVRemoteAccess {
    nonisolated func openPairing(requestedBy: String?) async {
        // RemoteAccess is not main-actor isolated, but its pairing window
        // is AppKit; the coordinator's main-actor start is what opens it
        // today, so keep the call on the main actor. The synchronous run
        // body can only resolve the class's synchronous method, so this
        // cannot recurse into the witness.
        await MainActor.run { self.openPairing(requestedBy: requestedBy) }
    }
}

/// Serializes VV host lifecycle operations so at most one coordinator
/// ever performs startup, operation, or teardown at a time.
///
/// Requests (`requestStart`, `requestStop`, `requestRestart`) only
/// record intent and enqueue work; a single drain loop on this actor
/// executes one host operation at a time, awaiting each host's
/// `start()` and `shutdown()` to completion before the next operation
/// begins. A `stop()` during startup therefore waits for the in-flight
/// startup to return, shuts the partially started host down, and only
/// then lets a replacement begin. A generation (`stopEpoch`) records
/// every stop, so a startup that was in flight when a stop arrived
/// never publishes itself, even if a new start follows the stop.
///
/// The actor's reentrancy does not defeat this: request methods only
/// mutate intent state and kick the drain loop, which is the sole
/// caller of host `start()`/`shutdown()`.
actor VVHostRunner {
    enum Phase: Equatable, Sendable {
        case stopped
        case starting
        case running
        case stopping
    }

    /// A point-in-time view for `VVService` to mirror into its
    /// published properties. `version` increases on every transition,
    /// so a stale snapshot can never overwrite a newer one.
    struct Snapshot {
        var phase: Phase
        var version: Int
        var active: VVHostBundle?
        var lastError: String?
    }

    /// Builds one host run. Async so the real factory can build the
    /// MainActor-isolated coordinator; fakes answer at once.
    typealias Factory = @Sendable (HostConfig) async throws -> VVHostBundle
    typealias ChangeHandler = @Sendable () -> Void

    private let factory: Factory
    private var onChange: ChangeHandler?
    private var phase: Phase = .stopped
    private var active: VVHostBundle?
    private var version = 0
    private var desiredRunning = false
    private var restartPending = false
    private var terminating = false
    private var pendingConfig: HostConfig
    private var stopEpoch = 0
    private var draining = false
    private var lastError: String?
    private var idleWaiters: [CheckedContinuation<Void, Never>] = []

    init(factory: @escaping Factory, initialConfig: HostConfig) {
        self.factory = factory
        self.pendingConfig = initialConfig
    }

    /// The snapshot mirror, installed after construction (the owner
    /// cannot capture the runner inside its own initializer). The
    /// first transition the owner may miss is stopped-to-starting,
    /// which publishes nothing the owner has not already published.
    func setOnChange(_ handler: @escaping ChangeHandler) {
        onChange = handler
    }

    /// Ask the host to run with `config`. A no-op while already running;
    /// while starting or stopping, the request is recorded and the
    /// drain loop honors it once the current operation finishes.
    func requestStart(config: HostConfig) {
        pendingConfig = config
        desiredRunning = true
        ensureDraining()
    }

    /// Ask the host to stop. A start in flight is invalidated and shut
    /// down when it returns; a running host is shut down at once.
    func requestStop() {
        stopEpoch += 1
        desiredRunning = false
        restartPending = false
        ensureDraining()
    }

    /// Ask for a fresh host with `config`. The current host (running or
    /// starting) is shut down first; the replacement starts only after
    /// its shutdown completes. Repeated restarts coalesce into one.
    func requestRestart(config: HostConfig) {
        pendingConfig = config
        desiredRunning = true
        restartPending = true
        ensureDraining()
    }

    /// Termination has begun: stop, and never start again.
    func beginTermination() {
        terminating = true
        desiredRunning = false
        restartPending = false
        ensureDraining()
    }

    func snapshot() -> Snapshot {
        Snapshot(phase: phase, version: version, active: active, lastError: lastError)
    }

    /// Returns once the drain loop has no work left: the host is
    /// running or stopped and no operation is in flight.
    func waitIdle() async {
        while draining {
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                idleWaiters.append(cont)
            }
        }
    }

    /// Live settings application on the running host, if any. The
    /// coordinator's verdict (the target was applied to a live host) is not
    /// acted on here; the change reaches the UI through the status mirror.
    func setTarget(_ config: HostConfig) async {
        _ = await active?.coordinator.setTarget(config)
    }

    /// Opens the pairing window on the running host, if any.
    func openPairing() async {
        await active?.remote.openPairing(requestedBy: nil)
    }

    private func ensureDraining() {
        guard !draining else { return }
        draining = true
        Task { await self.drain() }
    }

    private func bumpVersion() {
        version += 1
        onChange?()
    }

    private func drain() async {
        while true {
            if desiredRunning && !terminating && active == nil {
                restartPending = false
                phase = .starting
                bumpVersion()
                let epoch = stopEpoch
                let config = pendingConfig
                let bundle: VVHostBundle
                do {
                    bundle = try await factory(config)
                } catch {
                    // A host that cannot be built stays down until an
                    // explicit start (the feature binding retries on the
                    // next preference sync); the drain must not spin.
                    desiredRunning = false
                    phase = .stopped
                    lastError = "\(error)"
                    bumpVersion()
                    continue
                }
                do {
                    try await bundle.coordinator.start()
                } catch {
                    desiredRunning = false
                    phase = .stopping
                    bumpVersion()
                    await bundle.coordinator.shutdown()
                    phase = .stopped
                    lastError = "\(error)"
                    bumpVersion()
                    continue
                }
                if desiredRunning && !terminating && epoch == stopEpoch {
                    active = bundle
                    phase = .running
                    lastError = nil
                    bumpVersion()
                    await bundle.remote.openPairing(requestedBy: nil)
                } else {
                    phase = .stopping
                    bumpVersion()
                    await bundle.coordinator.shutdown()
                    phase = .stopped
                    bumpVersion()
                }
            } else if active != nil && (restartPending || !desiredRunning || terminating) {
                restartPending = false
                phase = .stopping
                bumpVersion()
                let bundle = active
                active = nil
                await bundle?.coordinator.shutdown()
                phase = .stopped
                bumpVersion()
            } else {
                break
            }
        }
        draining = false
        let waiters = idleWaiters
        idleWaiters = []
        for waiter in waiters { waiter.resume() }
    }
}
