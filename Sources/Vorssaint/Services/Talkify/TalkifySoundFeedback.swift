// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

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

    /// Every moment of a sound set, so a set can be opened ahead of the
    /// dictation that plays it.
    static let allMoments: [Moment] = [.begin, .finish, .paste]

    private var playingSound: NSSound?

    /// The set's recordings, opened ahead of the dictation that plays them.
    private var chimes = TalkifyChimeCache<NSSound>()

    private let load: (_ resourceName: String, _ moment: Moment) -> NSSound?

    init(load: @escaping (_ resourceName: String, _ moment: Moment) -> NSSound? = { resourceName, moment in
        if let url = Bundle.main.url(forResource: resourceName, withExtension: "wav", subdirectory: "TalkifySounds") {
            return NSSound(contentsOf: url, byReference: true)
        }
        return NSSound(named: moment.fallbackName)
    }) {
        self.load = load
    }

    /// Open a set's sounds ahead of the dictation that plays them, so the
    /// begin, paste, and finish chimes never pay for their file on screen.
    func warm(_ soundSet: TalkifySoundSet) {
        for moment in Self.allMoments { _ = sound(for: moment, soundSet: soundSet) }
    }

    @discardableResult
    func play(_ moment: Moment, settings: TalkifySettings) -> TimeInterval {
        play(moment, enabled: settings.soundsEnabled, volume: settings.soundVolume, soundSet: settings.soundSet)
    }

    @discardableResult
    func play(_ moment: Moment, enabled: Bool, volume: Double, soundSet: TalkifySoundSet = .chime) -> TimeInterval {
        guard enabled else { return 0 }
        playingSound?.stop()
        guard let sound = sound(for: moment, soundSet: soundSet) else {
            NSSound.beep()
            return 0
        }
        sound.volume = Float(min(max(volume, 0), 1))
        playingSound = sound
        // A kept sound has played to its end: rewind it, so the new play
        // starts at the top without opening the file again.
        sound.currentTime = 0
        sound.play()
        return sound.duration
    }

    func stop() {
        playingSound?.stop()
        playingSound = nil
    }

    /// The sound for a moment of a set, opened once.
    private func sound(for moment: Moment, soundSet: TalkifySoundSet) -> NSSound? {
        let name = TalkifyChimeCache<NSSound>.resourceName(soundSet, suffix: moment.suffix)
        return chimes.sound(named: name) { load(name, moment) }
    }
}
