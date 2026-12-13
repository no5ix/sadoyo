// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreAudio
import Foundation

enum TalkifyAudioDuckingTests {
    private final class FakeAudio {
        var volumes: [AudioDeviceID: Float] = [:]
        var current: AudioDeviceID?
        var writes: [(device: AudioDeviceID, value: Float)] = []
        var drains = 0
        var unsettable: Set<AudioDeviceID> = []

        /// The session as the suite reads it: the device work runs on the
        /// caller, so a reading answers the moment it is asked for.
        func session(
            scheduling: @escaping (@escaping () -> Void) -> Void = { work in work() },
            drain: @escaping () -> Void = {}
        ) -> TalkifyAudioDuckingSession {
            TalkifyAudioDuckingSession(
                defaultDevice: { [self] in current },
                readVolume: { [self] device in volumes[device] },
                writeVolume: { [self] device, value in
                    guard !unsettable.contains(device) else { return false }
                    volumes[device] = value
                    writes.append((device, value))
                    return true
                },
                schedule: scheduling,
                drain: drain
            )
        }

        /// The queued work, so a test can answer the driver when it likes.
        var pending: [() -> Void] = []
        func queued(_ work: @escaping () -> Void) { pending.append(work) }
        func runQueued() {
            let work = pending
            pending.removeAll()
            for step in work { step() }
        }
    }

    static func run(_ suite: TestSuite) {
        testRestoresOriginalVolume(suite)
        testPreservesUserChanges(suite)
        testRestoresCapturedDevice(suite)
        testDoesNotCompound(suite)
        testLeavesSilenceAndUnavailableOutputsAlone(suite)
        testHandlesNoDefaultOutput(suite)
        testDeviceWorkIsHandedOffTheCaller(suite)
        testRestoreIsAnsweredBeforeTheNextDuck(suite)
        testTerminationAnswersTheDeviceAtOnce(suite)
        testCloseRefusesAQueuedDuck(suite)
        testCloseDrainsAQueuedDuckBeforeRestoring(suite)
    }

    /// A duck the driver queue still holds, and a process that is ending. The
    /// queue is emptied on the calling thread before the volume is answered: a
    /// duck that lands after the restore leaves the output low for every app
    /// that outlives the process, and the drain is what keeps the two in order.
    private static func testCloseDrainsAQueuedDuckBeforeRestoring(_ suite: TestSuite) {
        let audio = FakeAudio()
        let speakers: AudioDeviceID = 1
        audio.volumes = [speakers: 0.8]
        audio.current = speakers
        let session = audio.session(scheduling: audio.queued, drain: { audio.drains += 1 })
        session.duck(to: 0.25)
        session.close()
        suite.expect(audio.drains == 1 && audio.volumes[speakers] == 0.8,
                     "the volume is answered on the calling thread, once the queue has been emptied")
        audio.runQueued()
        suite.expect(audio.volumes[speakers] == 0.8 && !session.isDucked,
                     "a duck drained from the queue is refused and never lands after the restore")
    }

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

    private static func testHandlesNoDefaultOutput(_ suite: TestSuite) {
        let audio = FakeAudio()
        let session = audio.session()
        session.duck()
        session.restore()
        suite.expect(!session.isDucked && audio.writes.isEmpty, "no default output is a safe no-op")
    }

    /// Dictation ends in the same turn that installs the island's closing
    /// spring, on the thread that spring's material follows. A CoreAudio
    /// reading is a round trip to the audio driver, so it is handed to the
    /// driver queue: the volume is answered later, and the spring keeps its
    /// frames.
    private static func testDeviceWorkIsHandedOffTheCaller(_ suite: TestSuite) {
        let audio = FakeAudio()
        let speakers: AudioDeviceID = 1
        audio.volumes = [speakers: 0.8]
        audio.current = speakers
        let session = audio.session(scheduling: audio.queued)
        session.duck(to: 0.25)
        suite.expect(audio.writes.isEmpty, "the duck leaves the caller, so an opening island is not blocked")
        audio.runQueued()
        suite.expect(audio.volumes[speakers] == 0.2 && session.isDucked, "the queued duck lowers the output")
        session.restore()
        suite.expect(audio.volumes[speakers] == 0.2, "the restore is queued too, so a closing island is not blocked")
        audio.runQueued()
        suite.expect(audio.volumes[speakers] == 0.8, "the queued restore returns the original volume")
    }

    /// One queue answers every request, so a restore left by a finished
    /// session is applied before the next session ducks again: the next duck
    /// starts from the volume the user hears, not from the last duck.
    private static func testRestoreIsAnsweredBeforeTheNextDuck(_ suite: TestSuite) {
        let audio = FakeAudio()
        let speakers: AudioDeviceID = 1
        audio.volumes = [speakers: 1.0]
        audio.current = speakers
        let session = audio.session(scheduling: audio.queued)
        session.duck(to: 0.25)
        session.restore()
        session.duck(to: 0.25)
        audio.runQueued()
        suite.expect(audio.writes.map(\.value) == [0.25, 1.0, 0.25], "the duck, the restore, and the next duck keep their order")
        suite.expect(audio.volumes[speakers] == 0.25 && session.isDucked, "the new session holds a duck of its own")
    }
    /// A process that is ending cannot wait for a queue. The duck belongs to it,
    /// and a volume left low outlives the apps that follow the process.
    private static func testTerminationAnswersTheDeviceAtOnce(_ suite: TestSuite) {
        let audio = FakeAudio()
        let speakers: AudioDeviceID = 1
        audio.volumes = [speakers: 0.8]
        audio.current = speakers
        let session = audio.session(scheduling: audio.queued)
        session.duck(to: 0.25)
        audio.runQueued()
        suite.expect(session.isDucked, "the ducked output is tracked")
        session.restoreNow()
        suite.expect(audio.volumes[speakers] == 0.8 && !session.isDucked,
                     "a session ended by termination answers the device on the calling thread")
    }
    /// A duck belongs to the session that asked for it. A session closed by
    /// termination refuses the duck its queue still holds, so the volume a process
    /// leaves behind is the volume the user set.
    private static func testCloseRefusesAQueuedDuck(_ suite: TestSuite) {
        let audio = FakeAudio()
        let speakers: AudioDeviceID = 1
        audio.volumes = [speakers: 0.8]
        audio.current = speakers
        let session = audio.session(scheduling: audio.queued)
        session.duck(to: 0.25)
        session.close()
        audio.runQueued()
        suite.expect(audio.volumes[speakers] == 0.8 && !session.isDucked,
                     "a closed session leaves no duck behind, even one its queue had not answered")
    }
}
