// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

/// Original synthesized Talkify sound sets. The imported WAVs are generated
/// assets, not the separately licensed Pop or Click recordings.
enum TalkifySoundSet: String, CaseIterable, Identifiable {
    case chime = "Chime"
    case synth3 = "Synth3"
    case synth7 = "Synth7"
    case synth8 = "Synth8"

    var id: String { rawValue }
}

/// The recordings of the sound sets, opened once.
///
/// Opening a sound reads its file, and asking it for its duration decodes it.
/// Direct Dictation plays its paste chime and its finish chime in the turn that
/// installs the island's closing spring, on the thread that spring's material
/// follows and its settle is answered, so a chime opened there is a disk read
/// inside the animation. A set is opened when dictation is armed and its recordings
/// are kept, which makes a chime a memory read; a kept recording is restarted from
/// its top by the player.
struct TalkifyChimeCache<Sound> {
    private var opened: [String: Sound] = [:]

    /// The name a moment of a set answers to inside the bundle.
    static func resourceName(_ set: TalkifySoundSet, suffix: String) -> String { set.rawValue + suffix }

    /// The recording for a name, opened by the caller the first time it is asked
    /// for. A recording that is absent is asked for again, because a bundle can
    /// gain it: only an opened recording is kept.
    mutating func sound(named name: String, open: () -> Sound?) -> Sound? {
        if let sound = opened[name] { return sound }
        guard let sound = open() else { return nil }
        opened[name] = sound
        return sound
    }

    /// The names opened so far.
    var openedNames: Set<String> { Set(opened.keys) }
}
