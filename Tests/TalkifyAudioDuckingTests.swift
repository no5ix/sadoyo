// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreAudio
import Foundation

enum TalkifyAudioDuckingTests {
    @MainActor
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

    static func run(_ suite: TestSuite) {
        testRestoresOriginalVolume(suite)
        testPreservesUserChanges(suite)
        testRestoresCapturedDevice(suite)
        testDoesNotCompound(suite)
        testLeavesSilenceAndUnavailableOutputsAlone(suite)
        testHandlesNoDefaultOutput(suite)
    }

    @MainActor
    private static func testRestoresOriginalVolume(_ suite: TestSuite) {
        let audio = FakeAudio()
        let speakers: AudioDeviceID = 1
        audio.volumes = [speakers: 0.8]
        audio.current = speakers
        let session = audio.session()
        session.duck(to: 0.25)
        suite.expect(audio.volumes[speakers] == 0.2, "ducking lowers the selected output")
        suite.expect(session.isDucked, "a successful volume change is tracked")
        session.restore()
        suite.expect(audio.volumes[speakers] == 0.8, "restore returns the original volume")
        suite.expect(!session.isDucked, "restore clears the owned duck")
    }

    @MainActor
    private static func testPreservesUserChanges(_ suite: TestSuite) {
        let audio = FakeAudio()
        let speakers: AudioDeviceID = 1
        audio.volumes = [speakers: 0.8]
        audio.current = speakers
        let session = audio.session()
        session.duck(to: 0.25)
        audio.volumes[speakers] = 0.5
        session.restore()
        suite.expect(audio.volumes[speakers] == 0.5, "a volume change made by the user is never overwritten")
    }

    @MainActor
    private static func testRestoresCapturedDevice(_ suite: TestSuite) {
        let audio = FakeAudio()
        let speakers: AudioDeviceID = 1
        let headphones: AudioDeviceID = 2
        audio.volumes = [speakers: 1.0, headphones: 0.5]
        audio.current = speakers
        let session = audio.session()
        session.duck(to: 0.2)
        audio.current = headphones
        session.restore()
        suite.expect(audio.volumes[speakers] == 1.0, "the originally ducked device is restored")
        suite.expect(audio.volumes[headphones] == 0.5, "a newly selected output is left untouched")
    }

    @MainActor
    private static func testDoesNotCompound(_ suite: TestSuite) {
        let audio = FakeAudio()
        let speakers: AudioDeviceID = 1
        audio.volumes = [speakers: 1.0]
        audio.current = speakers
        let session = audio.session()
        session.duck(to: 0.5)
        session.duck(to: 0.5)
        suite.expect(audio.volumes[speakers] == 0.5, "repeated duck calls do not compound")
        session.restore()
        suite.expect(audio.volumes[speakers] == 1.0, "one restore returns the pre-session volume")
    }

    @MainActor
    private static func testLeavesSilenceAndUnavailableOutputsAlone(_ suite: TestSuite) {
        let speakers: AudioDeviceID = 1
        let silent = FakeAudio()
        silent.volumes = [speakers: 0]
        silent.current = speakers
        let silentSession = silent.session()
        silentSession.duck()
        suite.expect(!silentSession.isDucked && silent.writes.isEmpty, "silence is not ducked")

        let unavailable = FakeAudio()
        unavailable.volumes = [speakers: 0.7]
        unavailable.current = speakers
        unavailable.unsettable = [speakers]
        let unavailableSession = unavailable.session()
        unavailableSession.duck()
        suite.expect(!unavailableSession.isDucked, "an output without writable volume is ignored")
    }

    @MainActor
    private static func testHandlesNoDefaultOutput(_ suite: TestSuite) {
        let audio = FakeAudio()
        let session = audio.session()
        session.duck()
        session.restore()
        suite.expect(!session.isDucked && audio.writes.isEmpty, "no default output is a safe no-op")
    }
}
