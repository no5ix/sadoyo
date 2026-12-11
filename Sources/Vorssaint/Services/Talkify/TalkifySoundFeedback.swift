// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Lightweight feedback using macOS system sounds; no separately licensed
/// audio assets are bundled with SADOYO.
@MainActor
final class TalkifySoundFeedback {
    enum Moment {
        case begin
        case finish
        case paste
    }

    private var playingSound: NSSound?

    func play(_ moment: Moment, settings: TalkifySettings) {
        guard settings.soundsEnabled else { return }
        let name: NSSound.Name
        switch moment {
        case .begin: name = NSSound.Name("Tink")
        case .finish: name = NSSound.Name("Pop")
        case .paste: name = NSSound.Name("Glass")
        }
        guard let sound = NSSound(named: name) else {
            NSSound.beep()
            return
        }
        playingSound?.stop()
        sound.volume = Float(min(max(settings.soundVolume, 0), 1))
        playingSound = sound
        sound.play()
    }

    func stop() {
        playingSound?.stop()
        playingSound = nil
    }
}
