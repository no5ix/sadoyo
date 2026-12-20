// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Sadoyo-authored composition root for the vendored TailRemote Mac client.
//
// Upstream ships an @main entry (App.swift) that owns NSApplication, the
// status bar item, the login item, and the CLI. Sadoyo owns the process,
// so this file recreates only the host runtime that App.swift built:
// HostController + HostHTTPServer + Tailscale sync + virtual-display
// restore + the hub window (MainWindowController) and hub view
// (HubViewController) that carry TailRemote's own configuration UI.
// TailRemote's updater, CLI, login-item registration, and UI-test harness
// stay switched off: the host app owns updates, launch, and the menu bar.

import AppKit
import Network

/// Boots and stops the vendored TailRemote host inside Sadoyo. The single
/// owner is Sadoyo's TailRemoteService (Sources/Vorssaint/Services/TailRemote),
/// driven by FeatureRuntime whenever the feature's switch moves.
@MainActor
public final class TailRemoteEmbeddedEngine {
    public static let shared = TailRemoteEmbeddedEngine()

    public private(set) var isRunning = false

    /// Set when the local HTTP server failed to start (port in use, bad
    /// web root). Surfaced in the Sadoyo settings pane and the menu.
    public private(set) var startupError: String?

    private var host: HostController?
    private var server: HostHTTPServer?
    private var hubController: MainWindowController?
    private var hubModel: HubViewModel?
    private var hubCloseObserver: NSObjectProtocol?
    private var embeddedHubVC: HubViewController?
    private var embeddedPollTimer: Timer?
    private var embeddedPeerTimer: Timer?

    private var tailnetRecovery: TailnetRecoveryController?
    private var wakeObserver: NSObjectProtocol?
    private var pathMonitor: NWPathMonitor?
    private let pathMonitorQueue = DispatchQueue(label: "com.sadoyo.tailremote.path-monitor", qos: .utility)
    private var lastNetworkPathStatus: NWPath.Status?
    private var logTailnetErrors = false
    private var openingPeerIDs: [String] = [] {
        didSet { hubModel?.connectingPeerIDs = openingPeerIDs }
    }
    /// TailRemote's peer list (internal type; the Sadoyo surface uses plain
    /// strings and counts).
    private(set) var peers: [DesktopPeer] = []

    private var recent: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "RecentDesktopNames") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "RecentDesktopNames") }
    }

    private init() {}

    // MARK: - Start / stop

    /// Boots the host: HTTP server on the TailRemote loopback port, direct
    /// network, virtual displays, tailnet observers, and the first tailnet
    /// sync. Mirrors AppDelegate.applicationDidFinishLaunching minus the
    /// status item, login item, CLI, UI-test mode, and updater checks.
    public func startup() {
        guard !isRunning else { return }
        startupError = nil
        let host = HostController()
        let webRoot = Self.webRootURL()
        let server = HostHTTPServer(
            webRoot: webRoot,
            port: TSAccess.localPort,
            handler: { [host] request in
                await host.handle(request)
            },
            createUpload: { [host] filename, destination, relativePath, transferId, isDirectory, destinationPath in
                try await MainActor.run {
                    try host.transfer.createUploadFileWithLease(
                        filename: filename,
                        destination: destination,
                        relativePath: relativePath,
                        transferId: transferId,
                        isDirectory: isDirectory,
                        destinationPath: destinationPath
                    )
                }
            },
            downloadLookup: { [host] token in
                await MainActor.run {
                    guard let entry = host.transfer.download(for: token) else { return nil }
                    return (entry.url, entry.name)
                }
            }
        )
        host.onDirectConfigChanged = { [weak server] config, done in
            guard let server else { done(nil); return }
            Task {
                do {
                    try await server.configureDirect(config)
                    await MainActor.run { done(nil) }
                } catch {
                    await MainActor.run { done(error) }
                }
            }
        }
        self.host = host
        self.server = server
        isRunning = true
        startTailnetObservers()
        Task { [weak self] in
            guard let self else { return }
            do {
                try await server.run()
            } catch {
                self.startupError = error.localizedDescription
                NSLog("Sadoyo TailRemote HTTP: %@", error.localizedDescription)
            }
        }
        Task { [weak self] in
            guard let self else { return }
            do {
                try await server.waitUntilListening()
                if host.directConfig.enabled {
                    host.updateDirect(enabled: true) { [weak self] result in
                        if case .failure(let error) = result {
                            NSLog("Sadoyo TailRemote Direct Network: %@", error.localizedDescription)
                        } else {
                            self?.hubModel?.refreshLocal()
                        }
                    }
                }
                Task { [weak self] in
                    guard let self else { return }
                    do { try await self.host?.displays.restoreVirtual() }
                    catch { self.host?.displayError = error.localizedDescription }
                    self.hubModel?.refreshLocal()
                }
                await self.connectTailnet()
            } catch {
                self.startupError = self.startupError ?? error.localizedDescription
            }
        }
    }

    /// Stops the host: closes the HTTP listener and direct routes, ends the
    /// live media sessions, and drops the tailnet observers. Safe to call
    /// when the engine is not running.
    public func shutdown() {
        guard isRunning else { return }
        isRunning = false
        tailnetRecovery?.stop()
        tailnetRecovery = nil
        pathMonitor?.cancel()
        pathMonitor = nil
        lastNetworkPathStatus = nil
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        closeHubWindow()
        stopEmbeddedHub()
        hubModel = nil
        let closing = server
        server = nil
        let closingHost = host
        host?.access = nil
        host = nil
        peers = []
        if let closingHost {
            Task { @MainActor in
                let summaries = await closingHost.media.sessionSummaries()
                for summary in summaries {
                    if let id = summary["id"] as? String {
                        closingHost.media.close(sessionID: id)
                    }
                }
            }
        }
        if let closing {
            Task { await closing.stop() }
        }
    }

    // MARK: - State for Sadoyo's settings pane and menu

    /// TailRemote's own status line, built from its localized catalog.
    public var statusTitle: String {
        if let startupError { return startupError }
        guard host?.access != nil else { return AppLanguage.t("menu.local") }
        return AppLanguage.t("menu.connected", ["count": "\(host?.media.sessionCount ?? 0)"])
    }

    public var networkError: String? { host?.networkError }
    public var displayError: String? { host?.displayError }
    public var sessionCount: Int { host?.media.sessionCount ?? 0 }
    public var tailnetConnected: Bool { host?.access != nil }

    /// TailRemote's own permission probes (screen recording, control).
    public var permissionStatus: [String: Bool] { PlatformPermissions.status() }

    public func requestPermission(_ name: String) -> Bool {
        PlatformPermissions.request(name)
    }

    public func syncTailnet() {
        Task { _ = await syncTailnetStatus() }
    }

    /// Runs a tailnet sync through the recovery controller and returns true
    /// when the tailnet is reachable.
    @discardableResult
    public func syncTailnetStatus(logErrors: Bool = false) async -> Bool {
        if logTailnetErrors { logTailnetErrors = true }
        await recoveryController().performSync()
        hubModel?.refreshLocal()
        return host?.access != nil
    }

    private func recoveryController() -> TailnetRecoveryController {
        if let tailnetRecovery { return tailnetRecovery }
        let controller = TailnetRecoveryController(sync: { [weak self] in
            guard let self else { return false }
            return await self.executeTailnetSync(logErrors: self.logTailnetErrors)
        })
        tailnetRecovery = controller
        return controller
    }

    private func executeTailnetSync(logErrors: Bool) async -> Bool {
        guard let host, let server else { return false }
        let wasConnected = host.access != nil
        do {
            let access = try await TSAccess.connectWithGrace(wasConnected: wasConnected)
            guard !Task.isCancelled else { return host.access != nil }
            await server.setRemoteURL(access.url)
            host.access = access
            host.networkError = nil
        } catch is CancellationError {
            return host.access != nil
        } catch {
            guard !Task.isCancelled else { return host.access != nil }
            await server.setRemoteURL(nil)
            host.access = nil
            host.networkError = error.localizedDescription
            if logErrors {
                NSLog("Sadoyo TailRemote Tailscale: %@", error.localizedDescription)
            }
        }
        hubModel?.refreshLocal()
        return host.access != nil
    }

    // MARK: - TailRemote's own window, embedded by Sadoyo's settings pane

    /// Opens (or focuses) TailRemote's hub window, the app's own
    /// configuration surface, built exactly the way App.swift did.
    public func openHubWindow() {
        ensureHub()
        hubController?.show(refreshPeers: true)
    }

    /// The hub view controller for embedding in Sadoyo's settings pane.
    /// Same view the standalone app shows in its window. The controller is
    /// cached so SwiftUI re-creates of the representable reuse one live hub;
    /// the 2 s / 8 s refresh cadence mirrors MainWindowController.startPolling,
    /// which only runs for the windowed hub upstream.
    public func makeHubViewController() -> NSViewController {
        ensureHub()
        if let embeddedHubVC { return embeddedHubVC }
        guard let hubModel else { return NSViewController() }
        let controller = HubViewController(model: hubModel)
        embeddedHubVC = controller
        startEmbeddedPolling()
        return controller
    }

    /// Drops the embedded hub view (settings pane disappeared).
    public func stopEmbeddedHub() {
        stopEmbeddedPolling()
        embeddedHubVC = nil
    }

    /// Closes the hub window (called when the feature's switch flips off).
    /// TailRemote's own show() promotes the process to .regular (it is a
    /// standalone app); Sadoyo is a menu bar agent, so the close path
    /// restores the accessory policy once the window is gone.
    public func closeHubWindow() {
        guard let win = hubController?.window else { hubController = nil; return }
        if let hubCloseObserver {
            NotificationCenter.default.removeObserver(hubCloseObserver)
            self.hubCloseObserver = nil
        }
        hubCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: win,
            queue: .main
        ) { _ in
            // `setActivationPolicy` returns Bool: discarding it keeps this closure
            // `() -> Void` so the non-generic `assumeIsolated` overload is selected.
            // Returning the Bool would pick the `T: Sendable` overload and leave
            // its result unused (#NoUsage).
            MainActor.assumeIsolated {
                _ = NSApp.setActivationPolicy(.accessory)
            }
        }
        win.close()
        hubController = nil
    }

    private func ensureHub() {
        guard isRunning, host != nil else { return }
        guard hubModel == nil else { return }
        let model = HubViewModel(
            host: host!,
            updater: .shared,
            onSyncTailnet: { [weak self] done in
                Task {
                    await self?.syncTailnetStatus()
                    done()
                }
            },
            onOpenPeer: { [weak self] peer in self?.openPeer(id: peer.id, fallbackTitle: peer.name) },
            onPeersUpdated: { [weak self] found in
                self?.peers = found
            },
            readRecent: { [weak self] in self?.recent ?? [:] }
        )
        model.connectingPeerIDs = openingPeerIDs
        hubModel = model
    }

    // MARK: - Peers (menu + hub)

    /// Asks TailRemote's peer discovery for the tailnet's desktops.
    func discoverPeers(_ completion: @escaping @MainActor ([DesktopPeer]) -> Void) {
        PeerDiscovery.discover(recent: recent) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .success(let found):
                    self.peers = found
                case .failure:
                    self.peers = []
                }
                completion(self.peers)
            }
        }
    }

    func openPeer(id: String, fallbackTitle: String) {
        guard !openingPeerIDs.contains(id), host != nil else { return }
        openingPeerIDs.append(id)
        let presentError: @MainActor (Error) -> Void = { [weak self] error in
            guard let self else { return }
            self.openingPeerIDs.removeAll { $0 == id }
            NonModalAlert.presentError(
                tag: "open-peer-failed",
                title: AppLanguage.t("alert.openFailed", ["name": fallbackTitle]),
                summary: AppLanguage.t("alert.checkTailscale"),
                context: "Open remote desktop (\(fallbackTitle))",
                rawError: error.localizedDescription,
                status: "peer=\(fallbackTitle), tailscaleConnected=\(self.host?.access != nil), networkError=\(self.host?.networkError ?? "none")"
            )
        }
        TSAccess.peers { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .failure(let error):
                    presentError(error)
                case .success(let nodes):
                    guard let node = nodes.first(where: { $0.ID == id && $0.Online }),
                          let url = node.url else {
                        presentError(CocoaError(.fileNoSuchFile))
                        return
                    }
                    let peerName = self.peers.first { $0.id == id }?.name ?? fallbackTitle
                    self.openViewerURL(url, peerName: peerName) { [weak self] openResult in
                        guard let self else { return }
                        guard openResult.opened else {
                            self.openingPeerIDs.removeAll { $0 == id }
                            return
                        }
                        self.recent[id] = peerName
                        self.hubModel?.setPeerViewing(id: id, viewing: true)
                        let cooldown: TimeInterval = openResult.focusedExisting ? 0.5 : 3.0
                        DispatchQueue.main.asyncAfter(deadline: .now() + cooldown) { [weak self] in
                            PeerDiscovery.probeViewing(url: url) { actual in
                                DispatchQueue.main.async {
                                    guard let self else { return }
                                    if let actual {
                                        self.hubModel?.setPeerViewing(id: id, viewing: actual)
                                    }
                                    self.openingPeerIDs.removeAll { $0 == id }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Viewer launch (reused from App.swift's openViewerURL)

    nonisolated static let chromiumAppModeBundleIDs: [String] = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.dev",
        "com.google.Chrome.canary", "com.microsoft.edgemac", "com.microsoft.edgemac.Beta",
        "com.microsoft.edgemac.Dev", "com.microsoft.edgemac.Canary", "com.brave.Browser",
        "com.brave.Browser.beta", "com.brave.Browser.nightly", "org.chromium.Chromium",
        "net.imput.helium", "com.vivaldi.Vivaldi", "com.vivaldi.Vivaldi.snapshot"
    ]

    nonisolated static func resolveViewerAppModeTarget(
        for url: URL,
        appURLForBundleID: (String) -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) },
        defaultAppURL: (URL) -> URL? = { NSWorkspace.shared.urlForApplication(toOpen: $0) },
        bundleIDForAppURL: (URL) -> String? = { Bundle(url: $0)?.bundleIdentifier }
    ) -> (appURL: URL, bundleID: String)? {
        if let appURL = defaultAppURL(url),
           let bundleID = bundleIDForAppURL(appURL),
           Self.isRecognizedChromiumAppModeBundleID(bundleID) {
            return (appURL, bundleID)
        }
        for candidateID in Self.chromiumAppModeBundleIDs {
            if let appURL = appURLForBundleID(candidateID),
               let resolvedID = bundleIDForAppURL(appURL),
               Self.isRecognizedChromiumAppModeBundleID(resolvedID) {
                return (appURL, resolvedID)
            }
        }
        return nil
    }

    nonisolated static func isRecognizedChromiumAppModeBundleID(_ bundleID: String) -> Bool {
        let lower = bundleID.lowercased()
        return chromiumAppModeBundleIDs.contains { $0.lowercased() == lower }
    }

    private func openViewerURL(
        _ url: URL,
        peerName: String,
        completion: @escaping @MainActor ((opened: Bool, focusedExisting: Bool)) -> Void
    ) {
        if let target = Self.resolveViewerAppModeTarget(for: url),
           let bundle = Bundle(url: target.appURL) {
            let isRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: target.bundleID).isEmpty
            if isRunning, let executable = bundle.executableURL {
                let proc = Process()
                proc.executableURL = executable
                proc.arguments = ["--app=\(url.absoluteString)"]
                proc.standardOutput = FileHandle.nullDevice
                proc.standardError = FileHandle.nullDevice
                if (try? proc.run()) != nil {
                    completion((true, false))
                    return
                }
            } else {
                let config = NSWorkspace.OpenConfiguration()
                config.arguments = ["--app=\(url.absoluteString)"]
                config.activates = true
                NSWorkspace.shared.openApplication(at: target.appURL, configuration: config) { app, _ in
                    DispatchQueue.main.async {
                        if app != nil {
                            completion((true, false))
                        } else {
                            completion((NSWorkspace.shared.open(url), false))
                        }
                    }
                }
                return
            }
        }
        completion((NSWorkspace.shared.open(url), false))
    }

    // MARK: - Tailnet observers (mirrors App.swift's startTailnetObservers)

    private func startTailnetObservers() {
        _ = recoveryController()
        if wakeObserver == nil {
            wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.tailnetRecovery?.handleWake()
                    self?.restartDirectListenerIfNeeded()
                }
            }
        }
        if pathMonitor == nil {
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { [weak self] path in
                let status = path.status
                DispatchQueue.main.async {
                    guard let self else { return }
                    let hadInitialSnapshot = self.lastNetworkPathStatus != nil
                    self.lastNetworkPathStatus = status
                    if hadInitialSnapshot && status == .satisfied {
                        self.tailnetRecovery?.handleNetworkSatisfied(isConnected: self.host?.access != nil)
                        self.restartDirectListenerIfNeeded()
                    }
                }
            }
            monitor.start(queue: pathMonitorQueue)
            pathMonitor = monitor
        }
    }

    /// Sadoyo: interface teardown around sleep can leave the direct
    /// (0.0.0.0) LAN listener's accept loop dead for the rest of the run
    /// while the loopback listener Tailscale Serve fronts keeps working —
    /// exactly the reported "Tailscale connects, the saved LAN link is
    /// dead" split. Ask the server to re-arm the direct listener after a
    /// wake or a satisfied network path; it is a no-op when the listener
    /// is healthy.
    private func restartDirectListenerIfNeeded() {
        guard isRunning, let server else { return }
        Task {
            do {
                try await server.ensureDirectListening()
            } catch {
                NSLog("Sadoyo TailRemote Direct Network restart: %@", error.localizedDescription)
            }
        }
    }

    private func connectTailnet() async {
        _ = await syncTailnetStatus(logErrors: true)
        hubController?.model.refreshPeers(skipSync: true)
    }

    // MARK: - Embedded hub polling (mirrors MainWindowController.startPolling)

    private func startEmbeddedPolling() {
        guard embeddedPollTimer == nil, hubModel != nil else { return }
        embeddedPollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.hubModel?.refreshLocal() }
        }
        embeddedPeerTimer = Timer.scheduledTimer(withTimeInterval: 8.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.hubModel?.refreshPeers(background: true) }
        }
        hubModel?.refreshLocal()
        hubModel?.refreshPeers()
    }

    private func stopEmbeddedPolling() {
        embeddedPollTimer?.invalidate()
        embeddedPollTimer = nil
        embeddedPeerTimer?.invalidate()
        embeddedPeerTimer = nil
    }

    // MARK: - Web assets

    /// The TailRemote web viewer shipped in Sadoyo's bundle
    /// (Contents/Resources/TailRemoteWeb, from Resources/TailRemoteWeb).
    static func webRootURL() -> URL {
        Bundle.main.resourceURL?
            .appendingPathComponent("TailRemoteWeb")
            ?? URL(fileURLWithPath: "/")
    }
}
