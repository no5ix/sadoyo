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

    /// A record with nothing in it would match every track, which would mean
    /// permanent silence. The writer never produces one; a store edited by hand
    /// can, and the store is data, not a wish.
    var isEmpty: Bool { name.isEmpty && artist.isEmpty && album.isEmpty }

    /// The three metadata fields of the playing item, in the order the
    /// original tests them.
    struct Playing: Equatable {
        var name: String
        var artist: String
        var album: String
    }

    func matches(_ playing: Playing) -> Bool {
        guard !isEmpty else { return false }
        if !name.isEmpty, name != playing.name { return false }
        if !artist.isEmpty, artist != playing.artist { return false }
        if !album.isEmpty, album != playing.album { return false }
        return true
    }
}

/// What one reading of the player found out.
struct SpotifyPlayback: Equatable {
    var name: String
    var artist: String
    var album: String
    /// The player's own volume, 0...100, as it was before this feature touched
    /// it. Spotify's internal sound volume, the same knob the original moved.
    var volume: Double
    var isPlaying: Bool
}

enum SpotifyAdMuterSupport {
    /// The Spotify applications this feature watches.
    ///
    /// The original matched the display name `"Spotify"`, which is the same in
    /// every language here, and which the application watcher reported. Bundle
    /// identifiers name the same applications without depending on what a user
    /// renamed, and they cover the Mac App Store build.
    static let spotifyBundleIDs: Set<String> = [
        "com.spotify.client",
        "com.spotify.Music.app.mac",
    ]

    static func isSpotify(bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return spotifyBundleIDs.contains(bundleID)
    }

    // MARK: - Language rule

    /// The one language rule: Thai. The original's comment is the reason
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

    /// Whether a reading is an advertisement: the Thai rule, or a remembered
    /// track. The Thai rule is on by default, as in the original.
    static func isAdvertisement(playing: SpotifyAdRecord.Playing,
                                knownAds: [SpotifyAdRecord],
                                thaiRuleEnabled: Bool) -> Bool {
        if thaiRuleEnabled, matchesThaiRule(playing) { return true }
        return knownAds.contains { $0.matches(playing) }
    }

    // MARK: - Volume and fades

    /// Every write is a whole number clamped into 0...100, as in the original
    /// (`math.max(0, math.min(100, math.floor(volume)))`). Spotify's sound
    /// volume is already on a 0...100 scale, so this floors it, it does not
    /// scale it.
    static func quantizedVolume(_ volume: Double) -> Double {
        guard volume.isFinite else { return 0 }
        return min(100, max(0, volume.rounded(.down)))
    }

    /// A volume the feature will restore. The original saved whatever it read,
    /// including 0, and that is the defect this removes: a reading taken while
    /// the player was already silent, or a malformed one, leaves the player
    /// silent for the rest of the session. A zero reading keeps the last volume
    /// that was audible; with none, it falls back to the player's own default.
    static let defaultVolume: Double = 100

    static func restorableVolume(observed: Double, lastAudible: Double?) -> Double {
        let clamped = min(100, max(0, observed))
        if clamped > 0 { return clamped }
        return lastAudible ?? defaultVolume
    }

    /// Fade lengths, in seconds: quick out, gentler in, as in the original.
    static let fadeOutDuration: TimeInterval = 0.6
    static let fadeInDuration: TimeInterval = 0.8

    /// The fade step budget. Steps are as many as fit in the duration at this
    /// spacing, and the interval is the duration divided by that count, so the
    /// last step lands exactly on the target.
    static let fadeStepBudget: TimeInterval = 0.05

    /// The fade's shape: `steps` writes, the first at `interval` and the last
    /// at `duration`, linearly interpolated between the two volumes.
    struct FadePlan {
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

    // MARK: - Polling

    /// How often the player is asked what is playing when no watch stream is
    /// running. The original's 0.8 s: long enough that a question costs nothing
    /// on an idle Mac, short enough that an ad is muted before a listener has
    /// heard a line of it.
    static let pollInterval: TimeInterval = 0.8

    // MARK: - Storage

    static func encodedKnownAds(_ ads: [SpotifyAdRecord]) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(ads)
    }

    static func decodedKnownAds(_ data: Data?) -> [SpotifyAdRecord] {
        guard let data, let decoded = try? JSONDecoder().decode([SpotifyAdRecord].self, from: data)
        else { return [] }
        // A store edited outside the app can carry a record that matches every
        // track. It is dropped here, at the boundary, so no caller has to.
        return decoded.filter { !$0.isEmpty }
    }

    /// The shortcut that learns the track now playing: the original's
    /// Command + Option + Control + Shift + A. It lives in the service, not
    /// here, because registering it needs Carbon and a conflict check.
    static let learnAdKeyName = "A"
}
