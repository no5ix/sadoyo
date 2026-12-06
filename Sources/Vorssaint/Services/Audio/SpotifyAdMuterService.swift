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
/// The volume is Spotify's own `sound volume`, written over Apple Events the way
/// the original writes it, because macOS publishes no per-application output
/// volume to clients (`SpotifyAppVolume` records what was measured). Apple
/// Events are answered by the target and block their thread, so the read of the
/// volume runs on one queue of this service and every fade step on a second, off
/// the main thread: the read queue keeps a slow player from the poll, the write
/// queue keeps a fade's steps in order, and the read's budget stops a player that
/// never answers from stopping the poll. The player is only ever asked while it
/// is running: an Apple Event launches its target.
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
/// * Only a player that says it is playing is a candidate: the original asked
///   for the player state before the metadata, and a paused advertisement ends
///   the episode instead of being silenced.
/// * Nothing is written when the player is not Spotify, when Spotify does not
///   answer its own volume, and the device's own volume is never touched:
///   muting Spotify must not mute the Mac.
final class SpotifyAdMuterService: ObservableObject {
    static let shared = SpotifyAdMuterService()

    @Published private(set) var isRunning = false
    /// The item the last poll saw, for Settings and for teaching an ad.
    @Published private(set) var nowPlaying: SpotifyNowPlayingReader.Playing?
    @Published private(set) var isMuted = false
    /// True when Spotify answered the track and refused the volume: Automation
    /// denied, a player with no scripting, a player that did not reply. The page
    /// says so, because a muter that watches and writes nothing is otherwise
    /// indistinguishable from a muter with nothing to mute.
    @Published private(set) var volumeControlUnavailable = false
    /// The combination that remembers the item now playing, the original's.
    static let learnAdShortcut = GlobalShortcut(keyCode: Int64(kVK_ANSI_A),
                                                modifiers: [.control, .option, .command, .shift])
    /// Names this feature's hotkey to the take-over machinery. The combination
    /// is fixed (the original's), so it is not a user preference and has no
    /// preference key of its own.
    private static let learnAdHotkeyKey = "spotifyAdMuter.learnAdvertisement"
    private static var learnAdHotkeyID: UInt32 { 96 }

    private var timer: DispatchSourceTimer?
    /// The writes are Apple Events, and an Apple Event blocks its thread until
    /// the target replies. One serial queue for the writes, so a Spotify that
    /// answers slowly cannot hold the poll, the fades, the published state, or
    /// the UI, and so the steps of a fade reach the player in the order the fade
    /// made them.
    private let volumeQueue = DispatchQueue(label: "com.vorssaint.spotify-ad-muter.volume", qos: .userInitiated)
    /// The reads of the player's volume get their own queue: a reply that never
    /// comes may hold a read open, and it must never sit in front of the writes
    /// that hand the volume back.
    private let volumeReadQueue = DispatchQueue(label: "com.vorssaint.spotify-ad-muter.volume-read", qos: .userInitiated)
    private let hotkey = QuickToolHotkey(id: learnAdHotkeyID)
    private var terminateObserver: Any?
    private var observers: [Any] = []

    /// Muting state, on the main thread only: the poll, the poll's answer (the
    /// reader hands it over rather than running the machine on its own queue),
    /// the fade steps, the launch and terminate observers and the learn key all
    /// run there, so no fade can interleave with an episode change.
    /// The live mute episode. The main thread is its only writer; the volume
    /// queue reads it, because a write queued behind a slow Apple Event must not
    /// land in an episode that has ended. A mute whose steps outlive its episode
    /// is how a muter leaves a player at zero.
    private let episodeLock = NSLock()
    private var episodeValue = 0
    private var episode: Int {
        get { episodeLock.withLock { episodeValue } }
        set { episodeLock.withLock { episodeValue = newValue } }
    }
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
            // The consent prompt belongs to the feature starting, not to the
            // first advertisement: the mute must not be the first thing that asks
            // for permission, because the answer arrives too late for that ad.
            if let bundleID = SpotifyAppVolume
                .runningBundleID(in: SpotifyAdMuterSupport.spotifyBundleIDs) {
                volumeReadQueue.async { SpotifyAppVolume.consent(bundleID: bundleID) }
            }
        } else {
            stop()
        }
    }

    /// Force-stops everything regardless of preference, handing the volume back
    /// first: Cleaning Mode and the permission reset must not leave the player
    /// silenced with nothing left to restore it.
    func suspend() {
        restoreVolumeNow(bundleID: nil)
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
        volumeControlUnavailable = false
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
        // of the system at all, and nothing is asked of Spotify that is closed,
        // because an Apple Event launches its target.
        guard let bundleID = SpotifyAppVolume
            .runningBundleID(in: SpotifyAdMuterSupport.spotifyBundleIDs) else {
            pollInFlight = false
            if muted { restoreVolumeNow(bundleID: nil) }
            nowPlaying = nil
            return
        }
        let answers = PollAnswers()
        SpotifyNowPlayingReader.read { [weak self] playing in
            // The answer lands on the reader's own queue. The state machine,
            // the fades and the published state are the main thread's, so the
            // answer is handed over rather than acted on where it arrives:
            // acting on it off-main races the poll that follows and the
            // generation check that guards it, and a poll whose answer is lost
            // is a poll that mutes nothing.
            answers.noteMetadata(playing)
            self?.deliver(generation: generation, bundleID: bundleID, answers: answers)
        }
        volumeReadQueue.async { [weak self] in
            let observed = SpotifyAppVolume.volume(bundleID: bundleID)
            DispatchQueue.main.async {
                answers.noteVolume(observed)
                self?.deliver(generation: generation, bundleID: bundleID, answers: answers)
            }
        }
        // A player that does not answer its volume must not sit at the front of
        // the poll: the budget answers "no volume", the tick ends, and the page
        // says the volume is unavailable. A late reply belongs to a poll the
        // state has outgrown.
        DispatchQueue.main.asyncAfter(deadline: .now() + SpotifyAdMuterSupport.volumeReadBudget) {
            answers.noteVolumeTimeout()
            self.deliver(generation: generation, bundleID: bundleID, answers: answers)
        }
    }

    /// The two answers of one poll belong together: the metadata says what is
    /// playing and Spotify's own volume says what the player is at, and the
    /// machine needs both. Whichever arrives last runs the poll, and a late
    /// answer belonging to a poll the state has outgrown is dropped by the
    /// generation check.
    private func deliver(generation: Int, bundleID: String, answers: PollAnswers) {
        guard pollInFlight, pollGeneration == generation, isRunning, answers.isComplete else { return }
        pollInFlight = false
        let snapshot = answers.snapshot()
        settle(snapshot.playing, observed: snapshot.volume, bundleID: bundleID)
    }

    /// One poll's two answers. The metadata answer arrives on the main thread
    /// and the volume answer is handed to it; the lock is there so the pair
    /// cannot be read half-filled, and so the budget's "no volume" and a real
    /// late answer cannot both count. Only the main thread reads the snapshot.
    private final class PollAnswers {
        private let lock = NSLock()
        private var arrived = 0
        private var playing: SpotifyNowPlayingReader.Playing?
        private var volume: Double?

        func noteMetadata(_ playing: SpotifyNowPlayingReader.Playing?) {
            lock.withLock {
                self.playing = playing
                arrived += 1
            }
        }

        func noteVolume(_ volume: Double?) {
            lock.withLock {
                guard arrived < 2 else { return }
                self.volume = volume
                arrived += 1
            }
        }

        /// The budget running out: no volume, and the poll ends with that.
        func noteVolumeTimeout() {
            lock.withLock {
                guard arrived < 2 else { return }
                volume = nil
                arrived += 1
            }
        }

        var isComplete: Bool { lock.withLock { arrived >= 2 } }

        func snapshot() -> (playing: SpotifyNowPlayingReader.Playing?, volume: Double?) {
            lock.withLock { (playing, volume) }
        }
    }

    private func settle(_ playing: SpotifyNowPlayingReader.Playing?, observed: Double?, bundleID: String) {
        guard isRunning else { return }
        guard let playing,
              let identifier = playing.playerBundleID,
              SpotifyAdMuterSupport.spotifyBundleIDs.contains(identifier) else {
            nowPlaying = nil
            volumeControlUnavailable = false
            if muted { restoreVolumeNow(bundleID: bundleID) }
            return
        }
        nowPlaying = playing
        guard let observed else {
            // No volume to read and therefore none to write: no consent, a
            // player without the scripting property, a player that did not
            // reply. A mute that cannot be undone is worse than an ad that gets
            // heard, so the audio is left alone and the page says why.
            volumeControlUnavailable = true
            if muted { restoreVolumeNow(bundleID: bundleID) }
            return
        }
        volumeControlUnavailable = false
        if observed > 0 { lastAudible = max(lastAudible ?? 0, observed) }

        let isAdvertisement = SpotifyAdMuterSupport.isAdvertisement(isPlaying: playing.isPlaying,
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
                 episode: episode, bundleID: bundleID)
        case .adEnded:
            // The page promises the listener their volume back when the
            // advertisement ends. Every poll after the mute reads the zero the
            // mute wrote, so a machine that only ever looks for the next ad
            // leaves Spotify silent for the rest of the session.
            restoreVolumeNow(bundleID: bundleID)
        }
    }

    // MARK: - Fades

    /// The fade is a sequence of whole-percent writes on the main queue, each
    /// step checking that its episode is the live one before its write is
    /// queued, and every write going to the volume queue, where a Spotify that
    /// answers slowly cannot hold the poll. The original drove the same ramp
    /// through scripting; the steps and their spacing are kept.
    private func fade(to target: Double, from start: Double, duration: TimeInterval,
                      episode: Int, bundleID: String) {
        guard SpotifyAdMuterSupport.fadeIsCurrent(episode: episode, current: self.episode) else { return }
        let steps = SpotifyAdMuterSupport.fadeSteps(from: start, to: target, duration: duration)
        let plan = SpotifyAdMuterSupport.fadePlan(duration: duration)
        for (index, value) in steps.enumerated() {
            let last = index == steps.count - 1
            DispatchQueue.main.asyncAfter(deadline: .now() + plan.interval * Double(index + 1)) { [weak self] in
                guard let self, self.episode == episode,
                      SpotifyAppVolume.isRunning(bundleID: bundleID) else { return }
                // The episode is checked again where the write runs: a step can
                // sit behind a reply that took a long time, and the episode it
                // belongs to can be over by the time the queue reaches it.
                self.volumeQueue.async { [weak self] in
                    guard let self,
                          SpotifyAdMuterSupport.fadeIsCurrent(episode: episode, current: self.episode) else { return }
                    SpotifyAppVolume.setVolume(value, bundleID: bundleID)
                }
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
    private func restoreVolumeNow(bundleID: String?) {
        episode += 1
        muted = false
        isMuted = false
        defer { restoreVolume = nil }
        guard let volume = restoreVolume,
              let bundleID = bundleID ?? SpotifyAppVolume
                .runningBundleID(in: SpotifyAdMuterSupport.spotifyBundleIDs) else { return }
        fade(to: SpotifyAdMuterSupport.quantizedVolume(volume), from: 0,
             duration: SpotifyAdMuterSupport.fadeInDuration, episode: episode, bundleID: bundleID)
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
