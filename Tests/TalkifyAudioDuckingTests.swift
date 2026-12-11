// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreAudio
import Testing
@testable import Vorssaint

@MainActor
struct TalkifyAudioDuckingTests {
    private final class FakeAudio {
        var volumes: [AudioDeviceID: Float] = [:]
        var current: AudioDeviceID?
        var writes: [(device: AudioDeviceID, value: Float)] = []
        var unsettable: Set<AudioDeviceID> = []

        func session() -> TalkifyAudioDuckingSession {
            TalkifyAudioDuckingSession(
                defaultDevice: { [self] in current },
                readVolume: { [self] device in volumes[device] },
                writeVolume: { [self] device, value in
                    guard !unsettable.contains(device) else { return false }
                    volumes[device] = value
                    writes.append((device, value))
                    return true
                }
            )
        }
    }

    private let speakers: AudioDeviceID = 1
    private let headphones: AudioDeviceID = 2

    @Test func restoresTheOriginalVolume() {
        let audio = FakeAudio()
        audio.volumes = [speakers: 0.8]
        audio.current = speakers
        let session = audio.session()

        session.duck(to: 0.25)
        #expect(audio.volumes[speakers] == 0.2)
        #expect(session.isDucked)

        session.restore()
        #expect(audio.volumes[speakers] == 0.8)
        #expect(!session.isDucked)
    }

    @Test func preservesAUserVolumeChangeMadeDuringDictation() {
        let audio = FakeAudio()
        audio.volumes = [speakers: 0.8]
        audio.current = speakers
        let session = audio.session()

        session.duck(to: 0.25)
        audio.volumes[speakers] = 0.5
        session.restore()

        #expect(audio.volumes[speakers] == 0.5)
        #expect(!session.isDucked)
    }

    @Test func restoresTheDeviceThatWasDuckedEvenIfTheDefaultChanges() {
        let audio = FakeAudio()
        audio.volumes = [speakers: 1.0, headphones: 0.5]
        audio.current = speakers
        let session = audio.session()

        session.duck(to: 0.2)
        audio.current = headphones
        session.restore()

        #expect(audio.volumes[speakers] == 1.0)
        #expect(audio.volumes[headphones] == 0.5)
    }

    @Test func repeatedDuckingDoesNotCompound() {
        let audio = FakeAudio()
        audio.volumes = [speakers: 1.0]
        audio.current = speakers
        let session = audio.session()

        session.duck(to: 0.5)
        session.duck(to: 0.5)
        #expect(audio.volumes[speakers] == 0.5)

        session.restore()
        #expect(audio.volumes[speakers] == 1.0)
    }

    @Test func silenceAndUnavailableOutputsAreLeftAlone() {
        let silent = FakeAudio()
        silent.volumes = [speakers: 0]
        silent.current = speakers
        let silentSession = silent.session()
        silentSession.duck()
        #expect(!silentSession.isDucked)
        #expect(silent.writes.isEmpty)

        let unavailable = FakeAudio()
        unavailable.volumes = [speakers: 0.7]
        unavailable.current = speakers
        unavailable.unsettable = [speakers]
        let unavailableSession = unavailable.session()
        unavailableSession.duck()
        #expect(!unavailableSession.isDucked)
    }

    @Test func noDefaultOutputIsSafe() {
        let audio = FakeAudio()
        let session = audio.session()
        session.duck()
        session.restore()
        #expect(!session.isDucked)
        #expect(audio.writes.isEmpty)
    }
}
