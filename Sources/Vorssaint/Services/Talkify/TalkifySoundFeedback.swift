// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Original synthesized Talkify sound sets. The imported WAVs are generated
/// assets, not the separately licensed Pop or Click recordings.
enum TalkifySoundSet: String, CaseIterable, Identifiable {
    case chime = "Chime"
    case synth3 = "Synth3"
    case synth7 = "Synth7"
    case synth8 = "Synth8"

    var id: String { rawValue }
}

@MainActor
final class TalkifySoundFeedback {
    enum Moment {
        case begin
        case finish
        case paste

        var suffix: String {
            switch self {
            case .begin: "Begin"
            case .finish: "End"
            case .paste: "Paste"
            }
        }

        var fallbackName: NSSound.Name {
            switch self {
            case .begin: NSSound.Name("Tink")
            case .finish: NSSound.Name("Pop")
            case .paste: NSSound.Name("Glass")
            }
        }
    }

    private var playingSound: NSSound?

    @discardableResult
    func play(_ moment: Moment, settings: TalkifySettings) -> TimeInterval {
        play(moment, enabled: settings.soundsEnabled, volume: settings.soundVolume, soundSet: settings.soundSet)
    }

    @discardableResult
    func play(_ moment: Moment, enabled: Bool, volume: Double, soundSet: TalkifySoundSet = .chime) -> TimeInterval {
        guard enabled else { return 0 }
        playingSound?.stop()
        let resourceName = soundSet.rawValue + moment.suffix
        let sound: NSSound?
        if let url = Bundle.main.url(forResource: resourceName, withExtension: "wav", subdirectory: "TalkifySounds") {
            sound = NSSound(contentsOf: url, byReference: true)
        } else {
            sound = NSSound(named: moment.fallbackName)
        }
        guard let sound else {
            NSSound.beep()
            return 0
        }
        sound.volume = Float(min(max(volume, 0), 1))
        playingSound = sound
        sound.play()
        return sound.duration
    }

    func stop() {
        playingSound?.stop()
        playingSound = nil
    }
}
