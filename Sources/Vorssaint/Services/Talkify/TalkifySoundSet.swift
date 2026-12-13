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
