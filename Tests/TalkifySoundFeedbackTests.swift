// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Direct Dictation's chimes, opened away from the island's animation.
///
/// A dictation plays its paste chime and its finish chime in the turn that
/// installs the island's closing spring, on the thread that spring's material
/// follows and its settle is answered. Opening a sound reads its file, so a
/// chime opened there is a disk read inside the animation. A set's recordings
/// are opened when dictation is armed, kept, and answered from memory after
/// that; the suite measures the cache the player reads.
struct TalkifySoundFeedbackTests {
    static func run(_ suite: TestSuite) {
        aRecordingIsReadOnce(suite)
        everyMomentOfASetIsOpenedAheadOfTheDictation(suite)
        aChosenSetKeepsItsOwnRecordings(suite)
        anAbsentRecordingIsAskedAgain(suite)
    }

    /// The player asks for a moment of a set, and the cache answers it.
    private static func aRecordingIsReadOnce(_ suite: TestSuite) {
        var reads = 0
        var cache = TalkifyChimeCache<String>()
        func chime(_ suffix: String, _ set: TalkifySoundSet) -> String? {
            cache.sound(named: TalkifyChimeCache<String>.resourceName(set, suffix: suffix)) {
                reads += 1
                return suffix
            }
        }
        suite.expect(chime("Paste", .chime) == "Paste", "a set's recording is answered")
        _ = chime("Paste", .chime)
        _ = chime("Paste", .chime)
        suite.expect(reads == 1, "a recording is read once, so a closing dictation pays no disk read")
    }

    /// Warming opens the three moments of a set: the begin chime sounds as the
    /// island opens, the paste and finish chimes as it closes.
    private static func everyMomentOfASetIsOpenedAheadOfTheDictation(_ suite: TestSuite) {
        var cache = TalkifyChimeCache<String>()
        for suffix in ["Begin", "End", "Paste"] {
            _ = cache.sound(named: TalkifyChimeCache<String>.resourceName(.chime, suffix: suffix)) { suffix }
        }
        suite.expect(cache.openedNames == ["ChimeBegin", "ChimeEnd", "ChimePaste"],
                     "the set's begin, paste, and finish recordings are opened ahead of the dictation")
    }

    /// A set chosen in Settings is a set of recordings of its own, and opening
    /// it leaves the previous set's recordings in place.
    private static func aChosenSetKeepsItsOwnRecordings(_ suite: TestSuite) {
        var cache = TalkifyChimeCache<String>()
        _ = cache.sound(named: TalkifyChimeCache<String>.resourceName(.chime, suffix: "Paste")) { "chime" }
        _ = cache.sound(named: TalkifyChimeCache<String>.resourceName(.synth8, suffix: "Paste")) { "synth8" }
        suite.expect(cache.openedNames == ["ChimePaste", "Synth8Paste"],
                     "each sound set keeps its own recording of a moment")
    }

    /// A recording the bundle does not have is asked for again, because a
    /// bundle can gain it; only an opened recording is kept.
    private static func anAbsentRecordingIsAskedAgain(_ suite: TestSuite) {
        var asks = 0
        var cache = TalkifyChimeCache<String>()
        func ask() -> String? {
            cache.sound(named: "ChimeBegin") {
                asks += 1
                return asks == 1 ? nil : "Begin"
            }
        }
        suite.expect(ask() == nil, "a missing recording is not kept as a recording")
        suite.expect(ask() == "Begin" && asks == 2, "a bundle that gains the recording is asked again")
    }
}
