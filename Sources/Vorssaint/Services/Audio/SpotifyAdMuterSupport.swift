// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// One remembered advertisement: the metadata that identified it.
///
/// Every field that is filled in has to match exactly; an empty field matches
/// anything. That is the original's rule and it is what makes the store usable
/// by hand: a track remembered by name alone is muted wherever that name
/// appears, and one remembered with its artist is muted only there.
struct SpotifyAdRecord: Codable, Equatable, Identifiable {
    var name: String = ""
    var artist: String = ""
    var album: String = ""

    var id: String { "\(name)\u{1f}\(artist)\u{1f}\(album)" }

    /// A record with nothing in it matches every track, which means permanent
    /// silence. The writer never produces one, and the store reader drops one
    /// it finds, so no caller has to think about it.
    var isEmpty: Bool { name.isEmpty && artist.isEmpty && album.isEmpty }

    /// The three metadata fields of the playing item, in the order the
    /// original tests them.
    struct Playing: Equatable {
        var name: String
        var artist: String
        var album: String
    }

    func matches(_ playing: Playing) -> Bool {
        if !name.isEmpty, name != playing.name { return false }
        if !artist.isEmpty, artist != playing.artist { return false }
        if !album.isEmpty, album != playing.album { return false }
        return !isEmpty
    }

    /// The fields as the user sees them, for the list in Settings.
    var label: String {
        [name, artist, album].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// What the poll found about the player.
struct SpotifyPlayback: Equatable {
    var track: SpotifyAdRecord.Playing
    /// The player's own volume, 0...1, as it is right now.
    var volume: Double
    var isPlaying: Bool
}

enum SpotifyAdMuterSupport {
    /// The Spotify applications this feature watches.
    ///
    /// The original matched the display name `"Spotify"`, which is identical in
    /// every language the app ships, and which the application watcher
    /// reported. Bundle identifiers name the same applications without
    /// depending on a rename, and they cover the Mac App Store build.
    static let spotifyBundleIDs: Set<String> = [
        "com.spotify.client",
        "com.spotify.Music.app.mac",
    ]

    // MARK: - Language rules

    /// The one language rule: Thai. The original's comment gives the reason
    /// ("Mute all the Thai ads by default") and the rule is the whole Thai
    /// block, U+0E00 through U+0E7F, tested against each of the three metadata
    /// fields. Any single Thai code point is enough, so a track named entirely
    /// in Thai, a track with one Thai word, and a track whose artist is Thai
    /// all mute.
    static let thaiCodePointRange: ClosedRange<UInt32> = 0x0E00...0x0E7F

    static func containsThai(_ text: String) -> Bool {
        text.unicodeScalars.contains { thaiCodePointRange.contains($0.value) }
    }

    /// The rule applied the way the original applies it: name, then artist,
    /// then album.
    static func matchesThaiRule(_ playing: SpotifyAdRecord.Playing) -> Bool {
        containsThai(playing.name) || containsThai(playing.artist) || containsThai(playing.album)
    }

    /// Whether the playing item is treated as an advertisement.
    ///
    /// An empty track name is not an advertisement: a player that has just
    /// been opened, a stream with no metadata yet, and a player mid-handshake
    /// all report empty fields, and muting on those leaves a silent Spotify for
    /// a listener who never heard an ad. The original tested its rules against
    /// the empty strings it read, which is how a store record with empty fields
    /// came to look like a match.
    static func isAdvertisement(track: SpotifyAdRecord.Playing,
                                knownAds: [SpotifyAdRecord],
                                thaiRuleEnabled: Bool) -> Bool {
        guard !track.name.isEmpty || !track.artist.isEmpty || !track.album.isEmpty else { return false }
        if thaiRuleEnabled, matchesThaiRule(track) { return true }
        return knownAds.contains { $0.matches(track) }
    }

    /// The rule applied to a playing item, play state included.
    ///
    /// A paused player is not an advertisement in progress. The original asked
    /// Spotify for the player state first and returned nothing while it was not
    /// playing, so an ad that pauses ends the episode and the listener hears
    /// their volume back; a muter that matched on metadata alone would silence a
    /// player that is making no sound and leave it silent.
    static func isAdvertisement(isPlaying: Bool,
                                track: SpotifyAdRecord.Playing,
                                knownAds: [SpotifyAdRecord],
                                thaiRuleEnabled: Bool) -> Bool {
        isPlaying && isAdvertisement(track: track, knownAds: knownAds, thaiRuleEnabled: thaiRuleEnabled)
    }

    // MARK: - The episode

    /// What one poll decided about the player's volume.
    ///
    /// These five answers are the whole state machine, so they are written and
    /// tested here, without a player: a mute that never ends is the same class
    /// of defect as a mute that never starts, and both are silence a listener
    /// cannot explain.
    enum PollAction: Equatable {
        /// Not an advertisement, and nothing is silenced: write nothing.
        case idle
        /// An advertisement, and the player is audible: fade it to silence.
        case mute
        /// The listener moved the volume during a mute. Their value wins, as
        /// the original's rule says, and this feature stops writing.
        case listenerTookControl
        /// The advertisement ended while the player was silenced: put back the
        /// volume the listener had. This is the transition the page promises
        /// ("the volume you had is back in 0.8 s"), and without it the
        /// silence outlives the advertisement, because every later poll reads
        /// the zero this mute wrote.
        case adEnded
        /// Still an advertisement, and already silenced: write nothing.
        case stayMuted
    }

    /// The decision of one poll.
    ///
    /// `isAudible` is the player's own volume above its audible floor, the
    /// `SpotifyAppVolume.audibleFloor` the caller compares. During a mute that
    /// is the only evidence of the listener taking the volume back: this feature
    /// wrote the silence, so anything heard above the floor came from them.
    static func pollAction(muted: Bool, isAudible: Bool, isAdvertisement: Bool) -> PollAction {
        guard muted else { return isAdvertisement ? .mute : .idle }
        if isAudible { return .listenerTookControl }
        return isAdvertisement ? .stayMuted : .adEnded
    }

    // MARK: - Volume and fades

    /// Spotify's own volume, the way the player reports it: an integer 0...100.
    /// A reading outside that range, or not a number at all, is no reading: the
    /// original clamped and floored what it read, and a value that is not a
    /// percent is a script that answered something else.
    static func playerVolume(fromPercent percent: Double) -> Double? {
        guard percent.isFinite, percent >= 0, percent <= 100 else { return nil }
        return percent.rounded(.down) / 100
    }

    /// The value to write to the player: the whole percent at or below
    /// `volume`, the original's floor. Writing 37.9 as 38 would put the listener
    /// one percent louder than the volume the feature promised to hand back.
    static func playerPercent(for volume: Double) -> Int? {
        guard volume.isFinite else { return nil }
        let clamped = min(1, max(0, volume))
        return Int((clamped * 100).rounded(.down))
    }

    /// Every write is a whole percent clamped into range, as in the original.
    static func quantizedVolume(_ volume: Double) -> Double {
        guard volume.isFinite else { return 0 }
        return min(1, max(0, (volume * 100).rounded(.down) / 100))
    }

    /// The volume the feature will restore.
    ///
    /// The original saved whatever it read, including 0, which is the defect
    /// this removes: a reading taken while the player was already silent leaves
    /// the player silent for the rest of the session. A zero reading keeps the
    /// last volume that was audible.
    static func restorableVolume(observed: Double, lastAudible: Double?) -> Double {
        let clamped = min(1, max(0, observed))
        if clamped > 0 { return clamped }
        return lastAudible ?? defaultVolume
    }

    /// What to leave the player at when nothing was ever observed above zero.
    static let defaultVolume: Double = 0.5

    /// Fade lengths, in seconds: quick out, gentler in. The original's values.
    static let fadeOutDuration: TimeInterval = 0.6
    static let fadeInDuration: TimeInterval = 0.8

    /// The fade step budget. Steps are as many as fit in the duration at this
    /// spacing, and the interval is the duration divided by that count, so the
    /// last step lands exactly on the target.
    static let fadeStepBudget: TimeInterval = 0.05

    struct FadePlan: Equatable {
        let steps: Int
        let interval: TimeInterval
    }

    static func fadePlan(duration: TimeInterval) -> FadePlan {
        guard duration.isFinite, duration > 0 else { return FadePlan(steps: 1, interval: 0) }
        let steps = max(1, Int((duration / fadeStepBudget).rounded(.down)))
        return FadePlan(steps: steps, interval: duration / Double(steps))
    }

    static func fadeVolume(from: Double, to: Double, progress: Double) -> Double {
        guard progress.isFinite, from.isFinite, to.isFinite else { return quantizedVolume(to) }
        let clamped = min(1, max(0, progress))
        return quantizedVolume(from + (to - from) * clamped)
    }

    /// The step sequence of one fade, in write order. The last step is the
    /// target itself, so a fade never stops one percent short of silence.
    static func fadeSteps(from: Double, to: Double, duration: TimeInterval) -> [Double] {
        let plan = fadePlan(duration: duration)
        return (1...plan.steps).map { step in
            fadeVolume(from: from, to: to, progress: Double(step) / Double(plan.steps))
        }
    }

    // MARK: - Polling

    /// How often the player is asked what is playing. The original's 0.8 s:
    /// long enough that the question costs nothing on an idle Mac, short
    /// enough that an ad is muted before a listener has heard a line of it.
    static let pollInterval: TimeInterval = 0.8

    /// How long one read of the playing item is allowed to take. It is wider
    /// than the poll on purpose: MediaRemote answers asynchronously, and its
    /// first answer after launch crosses a connection that is not warm. A
    /// budget tighter than the poll interval answers "no player" on every tick
    /// of a slow player, and a muter that never sees a track mutes nothing.
    /// The caller runs one read at a time, so a late answer is used a tick
    /// later, never dropped, and never queued behind the reads that follow it.
    static let readBudget: TimeInterval = 1.5

    /// How long one read of Spotify's own volume is allowed to take. An Apple
    /// Event is answered by its target, and a player that is busy, showing a
    /// dialog, or wedged answers late or never; the poll must not wait on it.
    /// A volume that does not arrive in this window is "no volume": the tick
    /// ends, the page says the volume is unavailable, and a late answer belongs
    /// to a poll the state has outgrown.
    static let volumeReadBudget: TimeInterval = 1.5

    /// A fade belongs to the episode that started it. A fade outliving its
    /// episode (Spotify quit, the feature switched off, the ad over) is the
    /// classic way a muter leaves the audio at zero, so every step checks.
    static func fadeIsCurrent(episode: Int, current: Int) -> Bool { episode == current }

    // MARK: - Storage

    static func encodedKnownAds(_ ads: [SpotifyAdRecord]) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(ads)
    }

    static func decodedKnownAds(_ data: Data?) -> [SpotifyAdRecord] {
        guard let data, let decoded = try? JSONDecoder().decode([SpotifyAdRecord].self, from: data)
        else { return [] }
        return decoded.filter { !$0.isEmpty }
    }

    /// A record from the item now playing: all three fields, so it mutes that
    /// ad and not every track by that artist.
    static func record(for track: SpotifyAdRecord.Playing) -> SpotifyAdRecord {
        SpotifyAdRecord(name: track.name, artist: track.artist, album: track.album)
    }

    /// Adding a record keeps the list small, exact and duplicate free: an ad
    /// learned twice would mute the same way twice.
    static func adding(_ record: SpotifyAdRecord, to ads: [SpotifyAdRecord], limit: Int = 500)
        -> [SpotifyAdRecord] {
        guard !record.isEmpty else { return ads }
        var updated = ads.filter { $0 != record }
        updated.insert(record, at: 0)
        if updated.count > limit { updated = Array(updated.prefix(limit)) }
        return updated
    }

    static func removing(_ record: SpotifyAdRecord, from ads: [SpotifyAdRecord]) -> [SpotifyAdRecord] {
        ads.filter { $0 != record }
    }
}
