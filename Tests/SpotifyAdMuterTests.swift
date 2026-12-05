// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The rules behind the Spotify advertisement muter. Every one of these is a
/// decision a listener can only judge by being surprised: an ad heard at full
/// volume, a favourite track muted forever, a volume that never comes back.
enum SpotifyAdMuterTests {
    static func run(_ suite: TestSuite) {
        testSpotifyRecognition(suite)
        testThaiRule(suite)
        testKnownAdMatching(suite)
        testVolumeAndFades(suite)
        testStore(suite)
    }

    // MARK: - Which player

    private static func testSpotifyRecognition(_ suite: TestSuite) {
        suite.expect(SpotifyAdMuterSupport.isSpotify(bundleID: "com.spotify.client"),
                     "the desktop Spotify is recognised")
        suite.expect(SpotifyAdMuterSupport.isSpotify(bundleID: "com.spotify.Music.app.mac"),
                     "the App Store build is recognised")
        suite.expect(!SpotifyAdMuterSupport.isSpotify(bundleID: "com.apple.Music"),
                     "the Music app is not Spotify")
        suite.expect(!SpotifyAdMuterSupport.isSpotify(bundleID: nil),
                     "a player without a bundle identifier is not Spotify")
        suite.expect(!SpotifyAdMuterSupport.isSpotify(bundleID: "com.spotify.client.helper"),
                     "a helper process is not the player itself")
    }

    // MARK: - The one language rule

    private static func testThaiRule(_ suite: TestSuite) {
        suite.expect(SpotifyAdMuterSupport.containsThai("สวัสดี"),
                     "a Thai word is Thai")
        suite.expect(!SpotifyAdMuterSupport.containsThai("Mix Drop #1"),
                     "Latin text is not Thai")
        suite.expect(!SpotifyAdMuterSupport.containsThai(""),
                     "empty text is not Thai")
        // The block boundary: U+0E00 is the first Thai code point, U+0E7F the
        // last. One code point either side is not Thai.
        suite.expect(SpotifyAdMuterSupport.containsThai("\u{0E00}"),
                     "the first Thai code point is Thai")
        suite.expect(SpotifyAdMuterSupport.containsThai("\u{0E7F}"),
                     "the last Thai code point is Thai")
        suite.expect(!SpotifyAdMuterSupport.containsThai("\u{0DFF}"),
                     "the code point before the block is not Thai")
        suite.expect(!SpotifyAdMuterSupport.containsThai("\u{0E80}"),
                     "the code point after the block is not Thai")
        // A single Thai character anywhere is enough, which is the whole point
        // of the rule: one Thai word in an English title still mutes.
        suite.expect(SpotifyAdMuterSupport.containsThai("Hello \u{0E01}raidon"),
                     "one Thai character inside Latin text is enough")

        let thai = SpotifyAdRecord.Playing(name: "เพลง Advertisement", artist: "", album: "")
        suite.expect(SpotifyAdMuterSupport.matchesThaiRule(thai),
                     "a Thai name mutes")
        let thaiArtist = SpotifyAdRecord.Playing(name: "Song", artist: "\u{0E01}", album: "")
        suite.expect(SpotifyAdMuterSupport.matchesThaiRule(thaiArtist),
                     "a Thai artist mutes")
        let thaiAlbum = SpotifyAdRecord.Playing(name: "Song", artist: "", album: "\u{0E01}")
        suite.expect(SpotifyAdMuterSupport.matchesThaiRule(thaiAlbum),
                     "a Thai album mutes")
        let english = SpotifyAdRecord.Playing(name: "Hey Jude", artist: "The Beatles", album: "1")
        suite.expect(!SpotifyAdMuterSupport.matchesThaiRule(english),
                     "an English track does not mute")
    }

    // MARK: - Remembered tracks

    private static func testKnownAdMatching(_ suite: TestSuite) {
        let playing = SpotifyAdRecord.Playing(name: "Apple", artist: "PSYCHIC FEVER", album: "WISH")

        // An empty field is a wildcard; a filled field must match exactly.
        let nameOnly = SpotifyAdRecord(name: "Apple", artist: "", album: "")
        suite.expect(nameOnly.matches(playing),
                     "a name-only record matches regardless of artist and album")
        let full = SpotifyAdRecord(name: "Apple", artist: "PSYCHIC FEVER", album: "WISH")
        suite.expect(full.matches(playing),
                     "a fully specified record matches an identical track")
        let wrongArtist = SpotifyAdRecord(name: "Apple", artist: "NCT WISH", album: "")
        suite.expect(!wrongArtist.matches(playing),
                     "a record whose artist differs does not match")
        // Matching is exact and case-sensitive, as in the original.
        let wrongCase = SpotifyAdRecord(name: "apple", artist: "", album: "")
        suite.expect(!wrongCase.matches(playing),
                     "matching is case-sensitive")

        // A record with nothing in it would match every track and mute the
        // whole session. It is refused here, at the matcher.
        let empty = SpotifyAdRecord(name: "", artist: "", album: "")
        suite.expect(empty.isEmpty, "an all-empty record is empty")
        suite.expect(!empty.matches(playing),
                     "an all-empty record matches nothing, not everything")
    }

    private static func testAdvertisementDecision(_ suite: TestSuite) {
        let thai = SpotifyAdRecord.Playing(name: "\u{0E42}ทิกtok", artist: "", album: "")
        suite.expect(SpotifyAdMuterSupport.isAdvertisement(playing: thai, knownAds: [], thaiRuleEnabled: true),
                     "the Thai rule mutes on its own")
        suite.expect(!SpotifyAdMuterSupport.isAdvertisement(playing: thai, knownAds: [], thaiRuleEnabled: false),
                     "with the rule off, Thai text alone does not mute")
        let known = SpotifyAdRecord(name: "Ad", artist: "", album: "")
        let knownPlaying = SpotifyAdRecord.Playing(name: "Ad", artist: "", album: "")
        suite.expect(SpotifyAdMuterSupport.isAdvertisement(playing: knownPlaying, knownAds: [known], thaiRuleEnabled: false),
                     "a remembered track mutes with the rule off")
        let music = SpotifyAdRecord.Playing(name: "Song", artist: "Artist", album: "Album")
        suite.expect(!SpotifyAdMuterSupport.isAdvertisement(playing: music, knownAds: [known], thaiRuleEnabled: true),
                     "an unremembered, non-Thai track does not mute")
    }

    // MARK: - Volume and fades

    private static func testVolumeAndFades(_ suite: TestSuite) {
        // Every write is a whole number in 0...100, floored, as in the original.
        suite.expect(SpotifyAdMuterSupport.quantizedVolume(66.7) == 66,
                     "a fractional volume is floored to a whole number")
        suite.expect(SpotifyAdMuterSupport.quantizedVolume(150) == 100,
                     "a volume above 100 is clamped")
        suite.expect(SpotifyAdMuterSupport.quantizedVolume(-5) == 0,
                     "a negative volume is clamped to silence")
        suite.expect(SpotifyAdMuterSupport.quantizedVolume(.nan) == 0,
                     "a non-finite volume is silence, never a crash")

        // The defect the port fixes: a zero reading must not become the volume
        // the player is restored to.
        suite.expect(SpotifyAdMuterSupport.restorableVolume(observed: 80, lastAudible: nil) == 80,
                     "an audible reading is the restore target")
        suite.expect(SpotifyAdMuterSupport.restorableVolume(observed: 0, lastAudible: 70) == 70,
                     "a zero reading keeps the last audible volume")
        suite.expect(SpotifyAdMuterSupport.restorableVolume(observed: 0, lastAudible: nil) == SpotifyAdMuterSupport.defaultVolume,
                     "a zero reading with no history falls back to the default")

        // The fade shape follows the original's formula, max(1, floor(duration /
        // 0.05)), so the last step lands exactly on the target volume. The exact
        // step count depends on how duration / 0.05 floors in binary floating
        // point, so the invariant is asserted, not a magic number.
        for duration in [SpotifyAdMuterSupport.fadeOutDuration, SpotifyAdMuterSupport.fadeInDuration] {
            let plan = SpotifyAdMuterSupport.fadePlan(duration: duration)
            suite.expect(plan.steps >= 1, "a fade has at least one step")
            suite.expect(abs(plan.interval * Double(plan.steps) - duration) < 0.0001,
                         "the steps add up to the fade duration")
        }
        suite.expect(SpotifyAdMuterSupport.fadePlan(duration: 0).steps == 1,
                     "a zero-duration fade is a single step, not a divide-by-zero")
        suite.expect(SpotifyAdMuterSupport.fadePlan(duration: -0.1).steps == 1,
                     "a negative duration is a single step")

        // The interpolation lands exactly on both ends and moves linearly.
        suite.expect(SpotifyAdMuterSupport.fadeVolume(from: 80, to: 0, progress: 0) == 80,
                     "the fade starts at the current volume")
        suite.expect(SpotifyAdMuterSupport.fadeVolume(from: 80, to: 0, progress: 1) == 0,
                     "the fade ends at the target volume")
        suite.expect(SpotifyAdMuterSupport.fadeVolume(from: 80, to: 0, progress: 0.5) == 40,
                     "the midpoint is halfway")
        suite.expect(SpotifyAdMuterSupport.fadeVolume(from: 0, to: 100, progress: 2) == 100,
                     "progress past the end is clamped to the target")
    }

    // MARK: - The store

    private static func testStore(_ suite: TestSuite) {
        let ads = [SpotifyAdRecord(name: "Apple", artist: "", album: ""),
                   SpotifyAdRecord(name: "", artist: "", album: "")]
        guard let data = SpotifyAdMuterSupport.encodedKnownAds(ads) else {
            suite.expect(false, "the store encodes")
            return
        }
        let decoded = SpotifyAdMuterSupport.decodedKnownAds(data)
        suite.expect(decoded.count == 1,
                     "an all-empty record is dropped when the store is read back")
        suite.expect(decoded.first?.name == "Apple",
                     "the real record survives the round trip")
        suite.expect(SpotifyAdMuterSupport.decodedKnownAds(nil).isEmpty,
                     "a missing store is empty, not a crash")
        suite.expect(SpotifyAdMuterSupport.decodedKnownAds(Data("not json".utf8)).isEmpty,
                     "a corrupt store is empty, not a crash")
    }
}
