// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import SillHostCore
import StreamProtocol

/// Regression tests for the VV remote-control feature: its place in the feature
/// catalog, the one start/stop rule the runtime and settings share, the mapping
/// from Sadoyo's stored preferences onto the host's configuration, the
/// file-backed identity store the app injects, and the completeness of its
/// localized words in every language.
///
/// These do not start the host, open a socket, ask for a permission, or touch a
/// device. They assert the decisions that route a feature switch to a running
/// server, which is the part that can be checked without a Mac that is
/// streaming and an iPhone on the same network.
enum VVFeatureTests {
    static func run(_ suite: TestSuite) {
        catalogChecks(suite)
        startStopRuleChecks(suite)
        lifecycleChecks(suite)
        configMappingChecks(suite)
        identityStoreChecks(suite)
        localizationChecks(suite)
    }

    /// The identity the host presents is plain files the app owns
    /// (docs/decisions/0032-ai-and-sill-secrets-in-plain-storage.md): the
    /// key, the recognition key, the trust list and the require-pairing
    /// record all survive a store instance, files stay 0600, and the flock
    /// leaves one host per directory. The store runs in a temporary
    /// directory; no host, socket, permission, or device is involved.
    private static func identityStoreChecks(_ suite: TestSuite) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("vv-identity-tests-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        do {
            let store = try FileIdentityStore(directory: dir)
            let first = RemoteKey.publicPoint(try store.loadOrCreateKey())
            let second = RemoteKey.publicPoint(try store.loadOrCreateKey())
            suite.expect(first != nil && first == second,
                   "the host key is made once and read back as the same identity")

            let recognitionOne = try store.loadOrCreateRecognitionKey()
            let recognitionTwo = try store.loadOrCreateRecognitionKey()
            suite.expect(recognitionOne.count == 32 && recognitionOne == recognitionTwo,
                   "the recognition key is 32 bytes, made once and stable")

            suite.expect((try store.loadPaired()).isEmpty,
                   "no device is paired before one is saved")
            let device = PairedDevice(fingerprint: "AA:BB:CC:DD:EE:FF", name: "Test iPhone",
                                      model: "iPhone", pairedAt: 1_000, method: "code")
            try store.savePaired([device])
            suite.expect((try store.loadPaired()) == [device],
                   "the trust list survives a store instance: files, not memory")

            suite.expect(try store.loadRequirePairing() == nil,
                   "a missing require-pairing record reads as nil, which means on")
            try store.saveRequirePairing(Data([0x31]))
            suite.expect(try store.loadRequirePairing() == Data([0x31]),
                   "the require-pairing record round-trips")

            let mode = try FileManager.default
                .attributesOfItem(atPath: dir.appendingPathComponent("host-key").path)[.posixPermissions] as? Int
            suite.expect(mode == 0o600, "the private key file is created mode 0600")

            var siblingRefused = false
            do { _ = try FileIdentityStore(directory: dir) } catch { siblingRefused = true }
            suite.expect(siblingRefused,
                   "the flock leaves one Sill host per identity directory")
        } catch {
            suite.expect(false, "the file identity store threw: \(error)")
        }
        do {
            let fresh = dir.appendingPathComponent("fresh", isDirectory: true)
            let store = try FileIdentityStore(directory: fresh)
            suite.expect(RemoteKey.publicPoint(try store.loadOrCreateKey()) != nil,
                   "a fresh directory yields a fresh identity")
        } catch {
            suite.expect(false, "the fresh identity store threw: \(error)")
        }
        try? FileManager.default.removeItem(at: dir)
    }

    private static func catalogChecks(_ suite: TestSuite) {
        suite.expect(AppFeature.vv.group == .tools, "VV lives in the tools group")
        suite.expect(!AppFeature.vv.installedByDefault,
               "VV is opt-in: an update never installs a remote-control server by itself")
        suite.expect(AppFeature.vv.enabledKeys == [DefaultsKey.vvEnabled],
               "VV has one master switch that starts the server")
        suite.expect(AppFeature.vv.permissions.contains(.screenRecording)
                && AppFeature.vv.permissions.contains(.accessibility)
                && AppFeature.vv.permissions.contains(.microphone),
               "VV declares the three permissions the host uses")
        suite.expect(AppFeature.vv.settingsDestination.page == .vv,
               "the hub tile opens VV's own settings page")
        suite.expect(AppFeature.vv.availabilityKey == DefaultsKey.featureAvailable("vv"),
               "VV's availability key is derived from its stable raw value")
        suite.expect(AppFeature.allCases.contains(.vv)
                && AppFeature.features(in: .tools).contains(.vv),
               "VV is installed by the tools group's feature list")
        // An enable key that is not registered would never start on a fresh
        // launch, so its default belongs in the registered set.
        suite.expect(Defaults.registeredDefaults[DefaultsKey.vvEnabled] as? Bool == false,
               "the VV switch defaults off, so the server never runs before it is chosen")
    }

    private static func startStopRuleChecks(_ suite: TestSuite) {
        // The rule is the feature gate AND the switch: a feature that is not
        // installed never runs, and an installed feature with its switch off
        // never runs. Only both-on starts the server, which is what
        // syncAtLaunch relies on for the auto-start requirement.
        suite.expect(!VVService.shouldRun(featureInstalled: false, enabled: false),
               "uninstalled and off: no server")
        suite.expect(!VVService.shouldRun(featureInstalled: false, enabled: true),
               "uninstalled (a saved switch) must not start the host after a hub uninstall")
        suite.expect(!VVService.shouldRun(featureInstalled: true, enabled: false),
               "installed and off: no server")
        suite.expect(VVService.shouldRun(featureInstalled: true, enabled: true),
               "installed and on: the server runs, at launch included")
    }

    // MARK: - Lifecycle runner

    /// Deterministic lifecycle tests for `VVHostRunner` against fake
    /// hosts: no sockets, no permissions, no sleeps inside the host,
    /// only semaphores gating the fakes' start() and shutdown(), so
    /// the ordering the runner promises is observable as an event
    /// order. The safety conditions: at most one host is ever live
    /// (started and not yet fully shut down), no new start begins
    /// while a shutdown is in flight, and a host superseded during
    /// its own startup is torn down without ever being published
    /// (publishing is the runner's openPairing on the new bundle).
    private static func lifecycleChecks(_ suite: TestSuite) {
        func settled(_ r: VVHostRunner, _ label: String) {
            let done = DispatchSemaphore(value: 0)
            Task { await r.waitIdle(); done.signal() }
            suite.expect(done.wait(timeout: .now() + 10) == .success,
                         "the lifecycle settles (\(label))")
        }
        func request(_ label: String, _ op: @escaping () async -> Void) {
            let done = DispatchSemaphore(value: 0)
            Task { await op(); done.signal() }
            suite.expect(done.wait(timeout: .now() + 10) == .success,
                         "request returns (\(label))")
        }
        func phase(_ r: VVHostRunner) -> VVHostRunner.Phase {
            let done = DispatchSemaphore(value: 0)
            var out = VVHostRunner.Phase.stopped
            Task { out = await r.snapshot().phase; done.signal() }
            _ = done.wait(timeout: .now() + 10)
            return out
        }
        func activeID(_ r: VVHostRunner) -> Int? {
            let done = DispatchSemaphore(value: 0)
            var out: Int?
            Task {
                out = (await r.snapshot().active?.coordinator as? VVLifecycleFakeHost)?.id
                done.signal()
            }
            _ = done.wait(timeout: .now() + 10)
            return out
        }
        func lastError(_ r: VVHostRunner) -> String? {
            let done = DispatchSemaphore(value: 0)
            var out: String?
            Task { out = await r.snapshot().lastError; done.signal() }
            _ = done.wait(timeout: .now() + 10)
            return out
        }
        func makeRunner(_ journal: VVLifecycleJournal,
                        factoryThrows: Bool = false,
                        plan: @escaping @Sendable (VVLifecycleFakeHost) -> Void = { _ in }) -> VVHostRunner {
            let counter = VVLifecycleCounter()
            return VVHostRunner(factory: { _ in
                if factoryThrows {
                    throw NSError(domain: "vv-lifecycle-test", code: 1,
                                  userInfo: [NSLocalizedDescriptionKey: "the host cannot be built"])
                }
                let host = VVLifecycleFakeHost(id: counter.next(), journal: journal)
                let remote = VVLifecycleFakeRemote(id: host.id, journal: journal)
                plan(host)
                return VVHostBundle(coordinator: host, remote: remote, identityProblem: nil)
            }, initialConfig: .app)
        }
        @Sendable
        func gates(_ host: VVLifecycleFakeHost, start: Bool = false, shutdown: Bool = false) {
            if start { host.startGate = DispatchSemaphore(value: 0) }
            if shutdown { host.shutdownGate = DispatchSemaphore(value: 0) }
        }
        func startHost(_ r: VVHostRunner, _ label: String) {
            request(label) { await r.requestStart(config: .app) }
            settled(r, label)
        }
        func host(_ box: VVLifecycleHostBox, _ id: Int) -> VVLifecycleFakeHost? {
            let deadline = Date().addingTimeInterval(5)
            while box.get(id) == nil && Date() < deadline { usleep(2_000) }
            return box.get(id)
        }

        // A. A second start while one is in flight, and a start while
        // running, never build a second host.
        do {
            let journal = VVLifecycleJournal()
            let r = makeRunner(journal)
            startHost(r, "A initial")
            request("A second start") { await r.requestStart(config: .app) }
            settled(r, "A second start")
            suite.expect(journal.starts == 1, "A: start while running builds no second host")
            suite.expect(phase(r) == .running && activeID(r) == 1, "A: the first host runs")
            suite.expect(journal.maxConcurrentLive <= 1 && !journal.startedDuringShutdown,
                         "A: at most one host is live")
        }

        // B. Stop during startup, immediately followed by a start: the
        // in-flight host is torn down (never published) and the
        // replacement starts only after the teardown completes.
        do {
            let journal = VVLifecycleJournal()
            let box = VVLifecycleHostBox()
            let r = makeRunner(journal) { host in
                box.add(host)
                if host.id == 1 { gates(host, start: true) }
            }
            request("B start") { await r.requestStart(config: .app) }
            let first = host(box, 1)
            suite.expect(first?.startEntered.wait(timeout: .now() + 5) == .success,
                         "B: the first start is in flight")
            request("B stop") { await r.requestStop() }
            request("B restart") { await r.requestStart(config: .app) }
            first?.startGate?.signal()
            settled(r, "B replacement")
            suite.expect(journal.starts == 2, "B: the replacement start runs")
            suite.expect(journal.index("enter-shutdown:1") >= 0,
                         "B: the superseded host is torn down")
            suite.expect(journal.index("pairing:1") < 0,
                         "B: the superseded host is never published")
            suite.expect(journal.index("start-ok:2") > journal.index("shutdown-exit:1"),
                         "B: the replacement starts after the teardown completes")
            suite.expect(phase(r) == .running && activeID(r) == 2, "B: the replacement runs")
            suite.expect(journal.maxConcurrentLive <= 1 && !journal.startedDuringShutdown,
                         "B: at most one host is live")
        }

        // C. Stop immediately followed by start: the replacement waits
        // for the running host to shut down fully before it starts.
        do {
            let journal = VVLifecycleJournal()
            let box = VVLifecycleHostBox()
            let r = makeRunner(journal) { host in
                box.add(host)
                if host.id == 1 { gates(host, shutdown: true) }
            }
            startHost(r, "C running")
            request("C stop") { await r.requestStop() }
            request("C start") { await r.requestStart(config: .app) }
            let first = host(box, 1)
            suite.expect(first?.shutdownEntered.wait(timeout: .now() + 5) == .success,
                         "C: the running host is shutting down")
            suite.expect(journal.starts == 1 && journal.index("enter-start:2") < 0,
                         "C: no replacement start begins during the teardown")
            first?.shutdownGate?.signal()
            settled(r, "C replacement")
            suite.expect(journal.index("start-ok:2") > journal.index("shutdown-exit:1"),
                         "C: the replacement starts after the teardown completes")
            suite.expect(phase(r) == .running && activeID(r) == 2, "C: the replacement runs")
            suite.expect(journal.maxConcurrentLive <= 1 && !journal.startedDuringShutdown,
                         "C: at most one host is live")
        }

        // D. Restart during startup: the in-flight host completes, is
        // retired, and the replacement starts after its teardown.
        do {
            let journal = VVLifecycleJournal()
            let box = VVLifecycleHostBox()
            let r = makeRunner(journal) { host in
                box.add(host)
                if host.id == 1 { gates(host, start: true) }
            }
            request("D start") { await r.requestStart(config: .app) }
            let first = host(box, 1)
            suite.expect(first?.startEntered.wait(timeout: .now() + 5) == .success,
                         "D: the first start is in flight")
            request("D restart") { await r.requestRestart(config: .app) }
            first?.startGate?.signal()
            settled(r, "D replacement")
            suite.expect(journal.index("enter-shutdown:1") >= 0,
                         "D: the first host is retired for the restart")
            suite.expect(journal.index("start-ok:2") > journal.index("shutdown-exit:1"),
                         "D: the replacement starts after the teardown completes")
            suite.expect(phase(r) == .running && activeID(r) == 2, "D: the replacement runs")
            suite.expect(journal.maxConcurrentLive <= 1 && !journal.startedDuringShutdown,
                         "D: at most one host is live")
        }

        // E. Repeated restart: every host is torn down exactly once,
        // the last one runs, and the live count never exceeds one.
        do {
            let journal = VVLifecycleJournal()
            let r = makeRunner(journal)
            startHost(r, "E running")
            for i in 0..<4 {
                request("E restart \(i)") { await r.requestRestart(config: .app) }
            }
            settled(r, "E restarts")
            suite.expect(journal.starts >= 2, "E: restarts produced replacements")
            suite.expect(journal.shutdowns == journal.starts - 1,
                         "E: every retired host shut down exactly once")
            suite.expect(phase(r) == .running && activeID(r) == journal.starts,
                         "E: the last host is the running one")
            suite.expect(journal.maxConcurrentLive <= 1 && !journal.startedDuringShutdown,
                         "E: at most one host is live")
        }
        // F. A startup that fails: the runner records the error,
        // tears the half-built host down, and settles stopped; an
        // explicit start recovers. A factory that throws never spins.
        do {
            let journal = VVLifecycleJournal()
            let r = makeRunner(journal) { host in
                if host.id == 1 {
                    host.startError = NSError(domain: "vv-lifecycle-test", code: 2,
                                              userInfo: [NSLocalizedDescriptionKey: "the door is taken"])
                }
            }
            request("F failing start") { await r.requestStart(config: .app) }
            settled(r, "F failure")
            suite.expect(phase(r) == .stopped && activeID(r) == nil,
                         "F: a failed start leaves the runner stopped")
            suite.expect(lastError(r) != nil, "F: the failure is recorded")
            suite.expect(journal.starts == 1 && journal.shutdowns == 1,
                         "F: the half-built host is shut down once")
            request("F retry") { await r.requestStart(config: .app) }
            settled(r, "F retry")
            suite.expect(phase(r) == .running && activeID(r) == 2,
                         "F: an explicit start recovers after the failure")
        }
        do {
            let journal = VVLifecycleJournal()
            let r = makeRunner(journal, factoryThrows: true)
            request("F2 factory start") { await r.requestStart(config: .app) }
            settled(r, "F2 factory failure")
            suite.expect(phase(r) == .stopped && activeID(r) == nil,
                         "F2: a failing factory leaves the runner stopped")
            suite.expect(lastError(r) != nil, "F2: the factory failure is recorded")
            suite.expect(journal.starts == 0, "F2: no host was ever built")
        }

        // G. Termination during startup: the in-flight host is torn
        // down, nothing is published, and no later start begins.
        do {
            let journal = VVLifecycleJournal()
            let box = VVLifecycleHostBox()
            let r = makeRunner(journal) { host in
                box.add(host)
                if host.id == 1 { gates(host, start: true) }
            }
            request("G start") { await r.requestStart(config: .app) }
            let first = host(box, 1)
            suite.expect(first?.startEntered.wait(timeout: .now() + 5) == .success,
                         "G: the start is in flight")
            request("G terminate") { await r.beginTermination() }
            first?.startGate?.signal()
            settled(r, "G termination")
            suite.expect(journal.index("enter-shutdown:1") >= 0,
                         "G: the in-flight host is torn down")
            suite.expect(journal.index("pairing:1") < 0,
                         "G: a host superseded by termination is never published")
            suite.expect(phase(r) == .stopped && activeID(r) == nil,
                         "G: termination leaves the runner stopped")
            request("G start after quit") { await r.requestStart(config: .app) }
            settled(r, "G after quit")
            suite.expect(journal.starts == 1 && phase(r) == .stopped,
                         "G: no host starts after termination has begun")
        }
    }

    private static func configMappingChecks(_ suite: TestSuite) {
        let suiteName = "vorss.tests.vvconfig"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            suite.expect(false, "the VV config test suite can be created")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.removePersistentDomain(forName: suiteName)

        // A fresh install: seed the suite with exactly the registered defaults
        // and require that the mapping reproduces the host's own app config.
        // That is the promise the feature ships on: untouched, Sadoyo's VV
        // behaves like Sill's host, and Direct Wireless starts off (the user
        // chooses to open the nearby peer-to-peer door).
        for (key, value) in Defaults.registeredDefaults where key.hasPrefix("vv") {
            defaults.set(value, forKey: key)
        }
        let fresh = VVService.makeConfig(defaults: defaults)
        suite.expect(fresh.validated() == HostConfig.app,
               "a fresh install's stored defaults map to Sill's own host config")
        suite.expect(!fresh.directWireless,
               "Direct Wireless starts off, so a fresh install never opens the peer-to-peer door")
        suite.expect(fresh.remotePort == HostConfig.defaultRemotePort,
               "the fresh remote port is Sill's default 7455")

        // Drive the boolean switches both ways explicitly, so the assertion is
        // about the key-by-key mapping and not about what an empty domain
        // happens to report (cfprefsd can serve a cached value).
        let switches = [DefaultsKey.vvRemoteAccess, DefaultsKey.vvRequirePairing,
                        DefaultsKey.vvInternetAccess, DefaultsKey.vvSendAudio,
                        DefaultsKey.vvShareClipboard, DefaultsKey.vvShareFiles,
                        DefaultsKey.vvVirtualDisplay, DefaultsKey.vvDirectWireless,
                        DefaultsKey.vvShareClipboardImages, DefaultsKey.vvHeadlessDisplay,
                        DefaultsKey.vvVirtualDesktop, DefaultsKey.vvPrioritizeSpeed,
                        DefaultsKey.vvOffConsoleView, DefaultsKey.vvDarkenKeysLock,
                        DefaultsKey.vvLockAfterSession]
        defaults.removePersistentDomain(forName: suiteName)
        for key in switches { defaults.set(true, forKey: key) }
        let on = VVService.makeConfig(defaults: defaults)
        suite.expect(on.directWireless && on.remoteAccess && on.requirePairing
                && on.internetAccess && on.sendAudio && on.shareClipboard
                && on.shareClipboardImages && on.shareFiles && on.virtualDisplay
                && on.headlessDisplay && on.virtualDesktop && on.prioritizeSpeed
                && on.offConsoleView && on.darkenKeysLock && on.lockAfterSession,
               "each stored switch reaches its HostConfig field")
        for key in switches { defaults.set(false, forKey: key) }
        let off = VVService.makeConfig(defaults: defaults)
        suite.expect(!off.directWireless && !off.remoteAccess && !off.requirePairing
                && !off.internetAccess && !off.sendAudio && !off.shareClipboard
                && !off.shareClipboardImages && !off.shareFiles && !off.virtualDisplay
                && !off.headlessDisplay && !off.virtualDesktop && !off.prioritizeSpeed
                && !off.offConsoleView && !off.darkenKeysLock && !off.lockAfterSession,
               "every driven switch set off maps to off")

        // Quality is stored in Mbps and in a capture scale; the mapping must
        // turn them into the host's bits-per-second and scale.
        defaults.removePersistentDomain(forName: suiteName)
        defaults.set(60, forKey: DefaultsKey.vvMaxFPS)
        defaults.set(25, forKey: DefaultsKey.vvBitrateMbps)
        defaults.set(1, forKey: DefaultsKey.vvCaptureScale)
        defaults.set(8, forKey: DefaultsKey.vvAwayBitrateMbps)
        defaults.set(1, forKey: DefaultsKey.vvAwayCaptureScale)
        defaults.set(2, forKey: DefaultsKey.vvDarkenScreen)
        defaults.set(30, forKey: DefaultsKey.vvDarkenWait)
        defaults.set(5, forKey: DefaultsKey.vvLockWait)
        defaults.set(30, forKey: DefaultsKey.vvVirtualDesktopHz)
        defaults.set("1920x1080@2", forKey: DefaultsKey.vvVirtualDesktopSize)
        let quality = VVService.makeConfig(defaults: defaults)
        suite.expect(quality.maxFPS == 60 && quality.bitrate == 25_000_000
                && quality.captureScale == 1 && quality.awayBitrate == 8_000_000
                && quality.awayCaptureScale == 1,
               "Mbps and capture scale map to the host's bits-per-second and scale")
        suite.expect(quality.darkenScreen == .any
                && quality.darkenWait == .long && quality.lockWait == .short
                && quality.virtualDesktopHz == 30 && quality.virtualDesktopSize == "1920x1080@2",
               "the enum and picker knobs map from their stored form")
    }

    private static func localizationChecks(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            let text = FeatureStrings.vv(language)
            let fields = [text.title, text.hubDescription, text.toggleName, text.caption,
                          text.runningNow, text.needsPermissions, text.pairingHeading,
                          text.pairingCaption, text.startToPair, text.codeLabel, text.linkLabel,
                          text.behaviorHeading, text.exposureHeading, text.requirePairingLabel]
            suite.expect(fields.allSatisfy { !$0.isEmpty },
                   "VV's settings words are complete (\(language.rawValue))")
            suite.expect(!text.title.contains("\u{2014}") && !text.hubDescription.contains("\u{2014}"),
                   "no em-dash in VV's visible strings (\(language.rawValue))")
        }
    }
}
/// The event journal for the lifecycle fakes: it records the order of
/// the fakes' start and shutdown steps and computes the two safety
/// conditions the runner must never break (at most one live host, and
/// no start entering while a shutdown is in flight).
private final class VVLifecycleJournal: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [String] = []
    private var live = 0
    private var maxLive = 0
    private var shutdownOpen = false
    private var startedDuringShutdownFlag = false

    func note(_ event: String) {
        lock.lock()
        events.append(event)
        if event.hasPrefix("start-ok") {
            live += 1
            maxLive = max(maxLive, live)
        } else if event.hasPrefix("shutdown-exit") {
            live -= 1
            shutdownOpen = false
        } else if event.hasPrefix("enter-shutdown") {
            shutdownOpen = true
        } else if event.hasPrefix("enter-start") {
            if shutdownOpen { startedDuringShutdownFlag = true }
        }
        lock.unlock()
    }

    var maxConcurrentLive: Int {
        lock.lock(); defer { lock.unlock() }; return maxLive
    }
    var startedDuringShutdown: Bool {
        lock.lock(); defer { lock.unlock() }; return startedDuringShutdownFlag
    }
    var starts: Int {
        lock.lock(); defer { lock.unlock() }
        return events.filter { $0.hasPrefix("enter-start") }.count
    }
    var shutdowns: Int {
        lock.lock(); defer { lock.unlock() }
        return events.filter { $0.hasPrefix("shutdown-exit") }.count
    }
    func index(_ event: String) -> Int {
        lock.lock(); defer { lock.unlock() }
        return events.firstIndex(of: event) ?? -1
    }
}

/// The fakes, one per VV host run, for the lifecycle checks.
private final class VVLifecycleFakeHost: VVHostControlling, @unchecked Sendable {
    let id: Int
    let journal: VVLifecycleJournal
    var startGate: DispatchSemaphore?
    let startEntered = DispatchSemaphore(value: 0)
    var shutdownGate: DispatchSemaphore?
    let shutdownEntered = DispatchSemaphore(value: 0)
    var startError: Error?

    /// Awaits a plain semaphore from an async context: the block runs on a
    /// queue thread, which resumes the continuation when the gate opens.
    private static func block(on gate: DispatchSemaphore) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                gate.wait()
                continuation.resume()
            }
        }
    }

    init(id: Int, journal: VVLifecycleJournal) {
        self.id = id
        self.journal = journal
    }

    /// Built on demand: the checks read it only from the main actor,
    /// exactly as `VVService.applySnapshot` does.
    var status: HostStatus {
        MainActor.assumeIsolated { HostStatus() }
    }

    func start() async throws {
        journal.note("enter-start:\(id)")
        if let gate = startGate {
            startEntered.signal()
            // The gate is a plain semaphore, and its waits are barred from
            // async contexts: the block is handed to a queue thread, and the
            // async start awaits its resume, as the plain wait used to block.
            await Self.block(on: gate)
        }
        if let error = startError {
            journal.note("start-fail:\(id)")
            throw error
        }
        journal.note("start-ok:\(id)")
    }

    func shutdown() async {
        journal.note("enter-shutdown:\(id)")
        if let gate = shutdownGate {
            shutdownEntered.signal()
            // The gate is a plain semaphore, and its waits are barred from
            // async contexts: the block is handed to a queue thread, and the
            // async shutdown awaits its resume, as the plain wait used to block.
            await Self.block(on: gate)
        }
        journal.note("shutdown-exit:\(id)")
    }

    func setTarget(_ config: HostConfig) async -> Bool {
        journal.note("target:\(id)")
        return true
    }
}

private final class VVLifecycleFakeRemote: VVRemoteAccess, @unchecked Sendable {
    let id: Int
    let journal: VVLifecycleJournal

    init(id: Int, journal: VVLifecycleJournal) {
        self.id = id
        self.journal = journal
    }

    func openPairing(requestedBy: String?) async {
        journal.note("pairing:\(id)")
    }
}

private final class VVLifecycleHostBox: @unchecked Sendable {
    private let lock = NSLock()
    private var hosts: [VVLifecycleFakeHost] = []
    func add(_ host: VVLifecycleFakeHost) {
        lock.lock(); hosts.append(host); lock.unlock()
    }
    func get(_ id: Int) -> VVLifecycleFakeHost? {
        lock.lock(); defer { lock.unlock() }
        return hosts.first { $0.id == id }
    }
}

private final class VVLifecycleCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func next() -> Int {
        lock.lock(); value += 1; lock.unlock(); return value
    }
}