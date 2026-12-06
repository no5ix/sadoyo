// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import Combine
import Foundation

/// Muting Spotify's advertisements.
///
/// The rules are the original's: an item is treated as an advertisement when
/// any of its three metadata fields contains Thai text, and when it matches an
/// entry the user taught the app. The volume fades out over 0.6 s and back in
/// over 0.8 s, in whole-percent steps, and the item now playing is read from
/// the system's Now Playing service every 0.8 s.
///
/// The state machine is the part that has to be right, because every failure
/// mode of a muter is silence a listener cannot explain:
///
/// * The volume to restore is captured **before** the first write, and a
///   reading of zero never replaces it. The original saved what it read, so a
///   poll that caught Spotify already silent left Spotify silent for the rest of
///   the session.
/// * A mute is an **episode**, not a state the feature lives in. When the
///   advertisement ends the saved volume is written back over the original's
///   0.8 s, because every poll after the mute reads the zero the mute wrote:
///   a machine that only ever looks for the next advertisement leaves the
///   listener in silence they cannot switch off.
/// * Every fade belongs to the episode that started it. When the ad ends, the
///   feature switches off, Cleaning Mode runs, or Spotify quits mid-fade, the
///   episode is over and its remaining steps do not run. That is how a fade
///   leaves the audio at zero.
/// * A volume above zero seen during a mute is the listener taking control: the
///   new value is remembered and the mute stops writing, because the original's
///   own rule is that a volume change made during an ad wins.
/// * Nothing is written when the player is not Spotify, and the device's own
///   volume is never touched: muting Spotify must not mute the Mac.
final class SpotifyAdMuterService: ObservableObject {
    static let shared = SpotifyAdMuterService()

    @Published private(set) var isRunning = false
    /// The item the last poll saw, for Settings and for teaching an ad.
    @Published private(set) var nowPlaying: SpotifyNowPlayingReader.Playing?
    @Published private(set) var isMuted = false
    /// The combination that remembers the item now playing, the original's.
    static let learnAdShortcut = GlobalShortcut(keyCode: Int64(kVK_ANSI_A),
                                                modifiers: [.control, .option, .command, .shift])
    /// Names this feature's hotkey to the take-over machinery. The combination
    /// is fixed (the original's), so it is not a user preference and has no
    /// preference key of its own.
    private static let learnAdHotkeyKey = "spotifyAdMuter.learnAdvertisement"
    private static var learnAdHotkeyID: UInt32 { 96 }

    private var timer: DispatchSourceTimer?
    private let hotkey = QuickToolHotkey(id: learnAdHotkeyID)
    private var terminateObserver: Any?
    private var observers: [Any] = []

    /// Muting state, on the main thread only: the poll, the poll's answer (the
    /// reader hands it over rather than running the machine on its own queue),
    /// the fade steps, the launch and terminate observers and the learn key all
    /// run there, so no fade can interleave with an episode change.
    private var episode = 0
    private var muted = false
    /// The volume to return to, captured before the first write of an episode.
    private var restoreVolume: Double?
    /// The loudest volume ever seen from the player: the fallback when the
    /// capture at mute time read zero.
    private var lastAudible: Double?
    /// Polls are asynchronous, so a late answer must not act on state that has
    /// moved on.
    private var pollGeneration = 0
    /// One read of the playing item at a time. The read answers on its own
    /// schedule, so a tick that fired while an answer was still outstanding
    /// would only grow a queue of answers the state has outgrown.
    private var pollInFlight = false
    /// The item last taught, so pressing the learn key twice on the same track
    /// does not report a second success.
    private var lastLearned: SpotifyAdRecord?

    /// The remembered advertisements. Published because Settings lists them and
    /// the learn key adds to them from a notification action.
    @Published private(set) var knownAds: [SpotifyAdRecord] = []
    private var thaiRuleEnabled = true

    private init() {}

    /// The remembered advertisements, for Settings.
    var storedKnownAds: [SpotifyAdRecord] { knownAds }

    func syncWithPreferences() {
        let defaults = UserDefaults.standard
        knownAds = SpotifyAdMuterSupport.decodedKnownAds(
            defaults.data(forKey: DefaultsKey.spotifyAdMuterKnownAds))
        thaiRuleEnabled = defaults.bool(forKey: DefaultsKey.spotifyAdMuterThaiRuleEnabled)
        let enabled = AppFeature.spotifyAdMuter.isAvailable
            && defaults.bool(forKey: DefaultsKey.spotifyAdMuterEnabled)
        hotkey.onPress = { [weak self] in self?.learnCurrentTrack() }
        hotkey.sync(enabled: enabled,
                    shortcut: Self.learnAdShortcut,
                    storageKey: Self.learnAdHotkeyKey)
        if enabled {
            start()
        } else {
            stop()
        }
    }

    /// Force-stops everything regardless of preference, handing the volume back
    /// first: Cleaning Mode and the permission reset must not leave the player
    /// silenced with nothing left to restore it.
    func suspend() {
        restoreVolumeNow()
        stop()
    }

    // MARK: - Lifecycle

    private func start() {
        installObservers()
        if timer == nil {
            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(deadline: .now() + SpotifyAdMuterSupport.pollInterval,
                           repeating: SpotifyAdMuterSupport.pollInterval,
                           leeway: .milliseconds(50))
            timer.setEventHandler { [weak self] in self?.poll() }
            self.timer = timer
            timer.resume()
        }
        isRunning = true
    }

    private func stop() {
        timer?.cancel()
        timer = nil
        hotkey.unregister()
        let center = NSWorkspace.shared.notificationCenter
        if let terminateObserver {
            center.removeObserver(terminateObserver)
            self.terminateObserver = nil
        }
        for observer in observers {
            center.removeObserver(observer)
        }
        observers = []
        // The episodes end here, so every fade still in flight stops with them.
        episode += 1
        muted = false
        restoreVolume = nil
        lastAudible = nil
        pollGeneration += 1
        // An answer outstanding when the feature stops belongs to a dead poll.
        // The read delivers exactly once, so the flag is cleared here rather
        // than left to an answer that is now ignored: leaving it set would stop
        // the feature polling for good when it starts again.
        pollInFlight = false
        isMuted = false
        nowPlaying = nil
        isRunning = false
    }

    private func installObservers() {
        guard terminateObserver == nil else { return }
        terminateObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey]
                    as? NSRunningApplication else { return }
            guard let identifier = app.bundleIdentifier,
                  SpotifyAdMuterSupport.spotifyBundleIDs.contains(identifier) else { return }
            // The player is gone: there is nothing left to silence and no
            // process to restore. The saved volume goes with it, because
            // Spotify keeps its own volume across launches, and writing a stale
            // value into the next session is a defect of its own.
            self?.episode += 1
            self?.muted = false
            self?.restoreVolume = nil
            self?.lastAudible = nil
            self?.isMuted = false
            self?.nowPlaying = nil
        }
    }

    // MARK: - Poll

    private func poll() {
        guard isRunning, SessionActivity.shared.isActive, !pollInFlight else { return }
        pollInFlight = true
        pollGeneration += 1
        let generation = pollGeneration
        // The feature is about one application: while it runs nothing is asked
        // of the system at all.
        guard let pid = SpotifyAppVolume
            .processIDs(bundledAs: SpotifyAdMuterSupport.spotifyBundleIDs).first else {
            pollInFlight = false
            if muted { restoreVolumeNow() }
            nowPlaying = nil
            return
        }
        SpotifyNowPlayingReader.read { [weak self] playing in
            // The answer lands on the reader's own queue. The state machine,
            // the fades and the published state are the main thread's, so the
            // answer is handed over rather than acted on where it arrives:
            // acting on it off-main races the poll that follows and the
            // generation check that guards it, and a poll whose answer is lost
            // is a poll that mutes nothing.
            DispatchQueue.main.async {
                // A slow answer belongs to a poll the state has outgrown.
                guard let self, self.pollInFlight, self.pollGeneration == generation,
                      self.isRunning else { return }
                self.pollInFlight = false
                self.settle(playing, pid: pid)
            }
        }
    }

    private func settle(_ playing: SpotifyNowPlayingReader.Playing?, pid: pid_t) {
        guard isRunning else { return }
        guard let playing,
              let identifier = playing.playerBundleID,
              SpotifyAdMuterSupport.spotifyBundleIDs.contains(identifier) else {
            nowPlaying = nil
            if muted { restoreVolumeNow() }
            return
        }
        nowPlaying = playing
        guard let observed = SpotifyAppVolume.volume(forPID: pid) else {
            // No per-application volume to write: leave the audio alone. A mute
            // that cannot be undone is worse than an ad that gets heard.
            return
        }
        if observed > 0 { lastAudible = max(lastAudible ?? 0, observed) }

        let isAdvertisement = SpotifyAdMuterSupport.isAdvertisement(
            track: playing.track,
            knownAds: knownAds,
            thaiRuleEnabled: thaiRuleEnabled)
        switch SpotifyAdMuterSupport.pollAction(muted: muted,
                                                isAudible: observed > SpotifyAppVolume.audibleFloor,
                                                isAdvertisement: isAdvertisement) {
        case .idle, .stayMuted:
            return
        case .listenerTookControl:
            // The listener raised the volume during the ad. Their value wins,
            // as the original's rule says, and this feature stops writing.
            restoreVolume = SpotifyAdMuterSupport.restorableVolume(observed: observed,
                                                                   lastAudible: lastAudible)
            episode += 1
            muted = false
            isMuted = false
        case .mute:
            restoreVolume = SpotifyAdMuterSupport.restorableVolume(observed: observed,
                                                                   lastAudible: lastAudible)
            muted = true
            isMuted = true
            episode += 1
            fade(to: 0, from: observed, duration: SpotifyAdMuterSupport.fadeOutDuration,
                 episode: episode, pid: pid)
        case .adEnded:
            // The page promises the listener their volume back when the
            // advertisement ends. Every poll after the mute reads the zero the
            // mute wrote, so a machine that only ever looks for the next ad
            // leaves Spotify silent for the rest of the session.
            restoreVolumeNow()
        }
    }

    // MARK: - Fades

    /// The fade is a sequence of whole-percent writes on the main queue, each
    /// step checking that its episode is the live one. The original drove the
    /// same ramp through scripting; the steps and their spacing are kept.
    private func fade(to target: Double, from start: Double, duration: TimeInterval,
                      episode: Int, pid: pid_t) {
        guard SpotifyAdMuterSupport.fadeIsCurrent(episode: episode, current: self.episode) else { return }
        let steps = SpotifyAdMuterSupport.fadeSteps(from: start, to: target, duration: duration)
        let plan = SpotifyAdMuterSupport.fadePlan(duration: duration)
        for (index, value) in steps.enumerated() {
            let last = index == steps.count - 1
            DispatchQueue.main.asyncAfter(deadline: .now() + plan.interval * Double(index + 1)) { [weak self] in
                guard let self, self.episode == episode,
                      let application = NSRunningApplication(processIdentifier: pid),
                      !application.isTerminated else { return }
                SpotifyAppVolume.setVolume(value, forPID: pid)
                guard last else { return }
                self.muted = target <= SpotifyAppVolume.audibleFloor
                self.isMuted = self.muted
                if !self.muted { self.restoreVolume = nil }
            }
        }
    }

    /// Ends an episode by writing the saved volume back. Used where a ramp has
    /// no room: the player is gone, the feature switched off, Cleaning Mode, a
    /// permission reset.
    private func restoreVolumeNow() {
        episode += 1
        muted = false
        isMuted = false
        defer { restoreVolume = nil }
        guard let volume = restoreVolume,
              let pid = SpotifyAppVolume
                .processIDs(bundledAs: SpotifyAdMuterSupport.spotifyBundleIDs).first else { return }
        fade(to: SpotifyAdMuterSupport.quantizedVolume(volume), from: 0,
             duration: SpotifyAdMuterSupport.fadeInDuration, episode: episode, pid: pid)
    }

    // MARK: - Teaching an ad

    /// The original's key: remember the item now playing, so the next time it
    /// appears it is muted by the store, not by a guess.
    func learnCurrentTrack() {
        guard let playing = nowPlaying else { return }
        let record = SpotifyAdMuterSupport.record(for: playing.track)
        guard !record.isEmpty, record != lastLearned else { return }
        lastLearned = record
        setKnownAds(SpotifyAdMuterSupport.adding(record, to: knownAds))
        Notifier.post(title: FeatureStrings.spotifyAdMuter(L10n.shared.language).learnedTitle,
                      body: record.label)
    }

    func setKnownAds(_ ads: [SpotifyAdRecord]) {
        knownAds = ads
        guard let data = SpotifyAdMuterSupport.encodedKnownAds(ads) else { return }
        UserDefaults.standard.set(data, forKey: DefaultsKey.spotifyAdMuterKnownAds)
    }

    func removeKnownAd(_ record: SpotifyAdRecord) {
        setKnownAds(SpotifyAdMuterSupport.removing(record, from: knownAds))
    }
}
