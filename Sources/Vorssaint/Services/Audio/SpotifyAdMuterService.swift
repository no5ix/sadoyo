// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import Foundation

/// Mutes Spotify advertisements: a track whose name, artist or album carries a
/// Thai code point (the original's one language rule), or a track the user has
/// taught it, is faded to silence and faded back when the music resumes.
///
/// The metadata comes from the same Now Playing adapter the island and the
/// radial menu use, in a watch process of its own: event-driven, so an ad is
/// caught the moment it starts rather than on a poll, and reading it needs no
/// Automation consent. The mute itself is Spotify's own `sound volume`, moved
/// through `AppleScriptRunner` so the consent is attributed to this app and the
/// app is never launched just to be asked a question — every write is guarded
/// by Spotify already running.
///
/// The original saved whatever volume it read, including 0, and a zero reading
/// left the player silent for the rest of the session. This saves the last
/// volume that was actually audible, and remembers a pending restore across a
/// Spotify quit so a mute left behind is undone on the next launch.
final class SpotifyAdMuterService: ObservableObject {
    static let shared = SpotifyAdMuterService()

    @Published private(set) var isRunning = false
    @Published private(set) var knownAds: [SpotifyAdRecord] = []
    /// Set when Spotify refuses the Apple Event, so Settings can offer the
    /// grant button instead of a mute that silently does nothing.
    @Published private(set) var needsAutomationConsent = false
    @Published private(set) var learnFeedback: String?

    private let stateLock = NSLock()
    private var adActive = false
    private var lastAudibleVolume: Double?
    private var pendingRestoreVolume: Double?
    private var currentPlayback: SpotifyPlayback?
    private var fadeGeneration = 0
    private var spotifyIsRunning = false

    // The watch process.
    private var process: Process?
    private var generation = 0
    private var readerBuffer = Data()
    private let readerQueue = DispatchQueue(label: "com.vorssaint.spotify-ad-reader", qos: .utility)
    private let fadeQueue = DispatchQueue(label: "com.vorssaint.spotify-ad-fade", qos: .userInitiated)
    private let learnHotkey = QuickToolHotkey(id: 82)

    private var spotifyApps: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter {
            guard let bundleID = $0.bundleIdentifier else { return false }
            return SpotifyAdMuterSupport.spotifyBundleIDs.contains(bundleID) && !$0.isTerminated
        }
    }

    private func isSpotifyRunning() -> Bool { !spotifyApps.isEmpty }

    private init() {
        knownAds = SpotifyAdMuterSupport.decodedKnownAds(
            UserDefaults.standard.data(forKey: DefaultsKey.spotifyAdMuterKnownAds))
        pendingRestoreVolume = UserDefaults.standard.object(forKey: DefaultsKey.spotifyAdMuterPendingRestore) as? Double
        learnHotkey.onPress = { [weak self] in
            DispatchQueue.main.async { self?.teachCurrentAdvertisement() }
        }
    }

    // MARK: - Preferences

    func syncWithPreferences() {
        let enabled = AppFeature.spotifyAdMuter.isAvailable
            && UserDefaults.standard.bool(forKey: DefaultsKey.spotifyAdMuterEnabled)
        if enabled {
            start()
        } else {
            stop()
        }
    }

    /// Force-stops regardless of preference: Cleaning Mode and the permission
    /// reset must not leave a fade running against an app the user is wiping.
    func suspend() { stop() }

    private func start() {
        stateLock.withLock {
            guard !isRunning else { return }
            isRunning = true
        }
        learnHotkey.sync(enabled: true,
                         shortcut: GlobalShortcut(keyCode: Int64(kVK_ANSI_A),
                                                  modifiers: [.command, .option, .control, .shift]),
                         storageKey: DefaultsKey.spotifyAdMuterLearnShortcut)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appChanged(_:)), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appChanged(_:)), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        spotifyIsRunning = isSpotifyRunning()
        launchWatcher()
    }

    private func stop() {
        stateLock.withLock {
            guard isRunning else { return }
            isRunning = false
            fadeGeneration &+= 1
        }
        learnHotkey.unregister()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        killWatcher()
        // A mute left running when the feature stops must not outlive it.
        if stateLock.withLock({ adActive }) {
            restoreVolume()
        }
        stateLock.withLock { adActive = false }
    }

    deinit {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    // MARK: - The watch process

    private static var adapter: [String]? {
        guard let script = Bundle.main.url(forResource: "now-playing", withExtension: "pl"),
              let library = Bundle.main.privateFrameworksURL?
                .appendingPathComponent("libVorssaintNowPlaying.dylib"),
              FileManager.default.fileExists(atPath: library.path) else { return nil }
        return [script.path, library.path]
    }

    private func launchWatcher() {
        guard stateLock.withLock({ isRunning }), process == nil else { return }
        guard let arguments = Self.adapter else { return }
        let process = Process()
        let output = Pipe()
        let input = Pipe()
        // A child can exit between checking isRunning and writing; keep that a
        // read error, never a SIGPIPE that terminates the app.
        guard fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) != -1 else { return }
        let requested = UUID()
        generation &+= 1
        let myGeneration = generation
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = arguments + ["watch"]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = input
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { handle.readabilityHandler = nil; return }
            self?.append(data, generation: myGeneration, requested: requested)
        }
        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.generation == myGeneration else { return }
                self.killWatcher()
                // A watcher that dies on its own is relaunched once the feature
                // is still wanted, so a crash does not silence the muter.
                if self.stateLock.withLock({ self.isRunning }) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                        self?.launchWatcher()
                    }
                }
            }
        }
        do {
            try process.run()
            self.process = process
            self.generation = myGeneration
        } catch {
            output.fileHandleForReading.readabilityHandler = nil
        }
    }

    private func killWatcher() {
        let old = stateLock.withLock { () -> Process? in
            let current = process
            process = nil
            return current
        }
        // The termination handler is dropped first: a watcher this service is
        // tearing down on purpose must not be relaunched by it.
        old?.terminationHandler = nil
        if let old, old.isRunning {
            old.terminate()
        }
    }

    private func append(_ data: Data, generation: Int, requested: UUID) {
        readerQueue.async { [weak self] in
            guard let self, self.generation == generation else { return }
            self.readerBuffer.append(data)
            if self.readerBuffer.count > RadialNowPlayingSupport.maximumAdapterReplyBytes {
                self.readerBuffer.removeAll(keepingCapacity: false)
                return
            }
            while let end = self.readerBuffer.firstIndex(of: 0x0A) {
                let line = Data(self.readerBuffer[..<end])
                self.readerBuffer.removeSubrange(...end)
                self.receive(line)
            }
        }
    }

    private func receive(_ line: Data) {
        guard let playback = NotchPlayback.decode(line) else { return }
        let track = playback.track
        guard SpotifyAdMuterSupport.isSpotify(bundleID: track.appBundleIdentifier) else {
            // Another player took over: whatever mute was for Spotify's ad is
            // over, so give the volume back.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.stateLock.withLock({ self.adActive }) else { return }
                self.restoreVolume()
            }
            return
        }
        let reading = SpotifyPlayback(name: track.title ?? "",
                                      artist: track.artist ?? "",
                                      album: track.album ?? "",
                                      volume: 0,
                                      isPlaying: playback.isPlaying)
        stateLock.withLock { currentPlayback = reading }
        DispatchQueue.main.async { [weak self] in
            self?.evaluate(reading)
        }
    }

    // MARK: - The decision

    private func evaluate(_ reading: SpotifyPlayback) {
        guard stateLock.withLock({ isRunning }) else { return }
        // A paused player is not an advertisement to mute: the original brought
        // the volume back on pause, which let a resumed ad play at full volume.
        // The mute simply holds until the music is not an ad any more.
        guard reading.isPlaying else { return }
        let known = knownAds
        let thaiRule = UserDefaults.standard.bool(forKey: DefaultsKey.spotifyAdMuterThaiRuleEnabled)
        let ad = SpotifyAdMuterSupport.isAdvertisement(playing: reading.record,
                                                       knownAds: known,
                                                       thaiRuleEnabled: thaiRule)
        if ad {
            if !stateLock.withLock({ adActive }) {
                mute(reading)
            }
        } else if stateLock.withLock({ adActive }) {
            restoreVolume()
        }
    }

    private func mute(_ reading: SpotifyPlayback) {
        guard isSpotifyRunning() else { return }
        fadeQueue.async { [weak self] in
            guard let self else { return }
            // Read the volume the user is actually at, once, before writing.
            let observed = self.readSpotifyVolume() ?? reading.volume
            let audible = SpotifyAdMuterSupport.restorableVolume(observed: observed,
                                                                 lastAudible: self.stateLock.withLock { self.lastAudibleVolume })
            self.stateLock.withLock {
                self.adActive = true
                if observed > 0 { self.lastAudibleVolume = observed }
            }
            self.stateLock.withLock { self.pendingRestoreVolume = audible }
            UserDefaults.standard.set(audible, forKey: DefaultsKey.spotifyAdMuterPendingRestore)
            self.fade(from: observed, to: 0, duration: SpotifyAdMuterSupport.fadeOutDuration)
        }
    }

    private func restoreVolume() {
        guard isSpotifyRunning() else {
            stateLock.withLock { adActive = false }
            return
        }
        let target = stateLock.withLock { pendingRestoreVolume ?? lastAudibleVolume }
            ?? SpotifyAdMuterSupport.defaultVolume
        stateLock.withLock { adActive = false }
        UserDefaults.standard.removeObject(forKey: DefaultsKey.spotifyAdMuterPendingRestore)
        stateLock.withLock { pendingRestoreVolume = nil }
        fadeQueue.async { [weak self] in
            guard let self, self.isSpotifyRunning() else { return }
            self.fade(from: 0, to: target, duration: SpotifyAdMuterSupport.fadeInDuration)
        }
    }

    // MARK: - Fading

    private func fade(from: Double, to: Double, duration: TimeInterval) {
        stateLock.withLock { fadeGeneration &+= 1 }
        let generation = stateLock.withLock { fadeGeneration }
        let plan = SpotifyAdMuterSupport.fadePlan(duration: duration)
        fadeQueue.async { [weak self] in
            guard let self else { return }
            for step in 1...plan.steps {
                guard self.stateLock.withLock({ self.isRunning && self.fadeGeneration == generation }),
                      self.isSpotifyRunning() else { return }
                let progress = Double(step) / Double(plan.steps)
                let volume = SpotifyAdMuterSupport.fadeVolume(from: from, to: to, progress: progress)
                self.setSpotifyVolume(volume)
                if step < plan.steps {
                    Thread.sleep(forTimeInterval: plan.interval)
                }
            }
        }
    }

    // MARK: - Spotify's own volume

    private func readSpotifyVolume() -> Double? {
        guard let app = spotifyApps.first else { return nil }
        _ = AppleScriptRunner.consentToAutomate(bundleID: app.bundleIdentifier ?? "com.spotify.client")
        let result = AppleScriptRunner.run("""
        tell application id "com.spotify.client"
            return sound volume
        end tell
        """)
        guard result.ok else { return nil }
        return Double(result.output.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func setSpotifyVolume(_ volume: Double) {
        guard let app = spotifyApps.first else { return }
        let clamped = Int(SpotifyAdMuterSupport.quantizedVolume(volume))
        _ = AppleScriptRunner.consentToAutomate(bundleID: app.bundleIdentifier ?? "com.spotify.client")
        let result = AppleScriptRunner.runDetailed("""
        tell application id "com.spotify.client"
            set sound volume to \(clamped)
        end tell
        """)
        guard !result.ok else { return }
        // A declined consent (-1743/-1744) is the one failure Settings can fix;
        // anything else is a real failure and is left to the next read to retry.
        if let errorNumber = result.errorNumber,
           errorNumber == -1743 || errorNumber == -1744 {
            DispatchQueue.main.async { [weak self] in
                self?.needsAutomationConsent = true
            }
        }
    }

    // MARK: - Teaching

    private func teachCurrentAdvertisement() {
        guard let reading = stateLock.withLock({ currentPlayback }),
              reading.isPlaying, isSpotifyRunning() else {
            learnFeedback = "notPlaying"
            return
        }
        var ads = knownAds
        let alreadyKnown = ads.contains { $0.matches(reading.record) }
        if !alreadyKnown {
            ads.append(SpotifyAdRecord(name: reading.name, artist: reading.artist, album: reading.album))
            knownAds = ads
            if let data = SpotifyAdMuterSupport.encodedKnownAds(ads) {
                UserDefaults.standard.set(data, forKey: DefaultsKey.spotifyAdMuterKnownAds)
            }
        }
        learnFeedback = alreadyKnown ? "alreadyKnown" : "learned"
        if !stateLock.withLock({ adActive }) {
            mute(reading)
        }
    }

    // MARK: - App watcher

    @objc private func appChanged(_ note: Notification) {
        let key = note.name == NSWorkspace.didTerminateApplicationNotification
            ? NSWorkspace.didTerminateApplicationNotification : NSWorkspace.didLaunchApplicationNotification
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let bundleID = app.bundleIdentifier,
              SpotifyAdMuterSupport.spotifyBundleIDs.contains(bundleID) else { return }
        if key == NSWorkspace.didTerminateApplicationNotification {
            spotifyIsRunning = false
            // Spotify quit with a mute in effect: the volume it left behind is
            // zero, and it will still be zero on the next launch. Remember what
            // to give back so the next launch undoes it.
            if stateLock.withLock({ adActive }) {
                let audible = stateLock.withLock { pendingRestoreVolume ?? lastAudibleVolume }
                stateLock.withLock {
                    adActive = false
                    pendingRestoreVolume = audible
                }
                if let audible {
                    UserDefaults.standard.set(audible, forKey: DefaultsKey.spotifyAdMuterPendingRestore)
                }
                fadeGeneration &+= 1
            }
        } else {
            spotifyIsRunning = true
            // A pending restore from a previous launch: give the volume back as
            // soon as the player reports a track that is not an advertisement.
            let pending = stateLock.withLock { pendingRestoreVolume }
            if pending != nil {
                launchWatcher()
            }
        }
    }
}

extension SpotifyAdRecord {
    var record: SpotifyAdRecord.Playing {
        SpotifyAdRecord.Playing(name: name, artist: artist, album: album)
    }
}

private extension SpotifyPlayback {
    var record: SpotifyAdRecord.Playing {
        SpotifyAdRecord.Playing(name: name, artist: artist, album: album)
    }
}
