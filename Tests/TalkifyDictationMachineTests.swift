// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The Direct Dictation session's state machine, driven as the pure reducer it
/// is: actions in, transition inside, effects out.
///
/// This is the state the controllers rely on, so the rules a regression breaks
/// are the gesture and race rules: the machine starts nothing before the
/// controller's begin guards approve it, a press opens the session latched and
/// the next press finalizes it — the trigger is a toggle, and a release never
/// ends anything — a press inside a live session never restarts it, Escape
/// while the recognizer is still spinning up is answered by the start task
/// tearing itself down, Escape after the words are being finalized does not
/// take them away, an empty transcript keeps the no-speech policy armed, and the
/// recognizer's final results must not flash a draft over a band that says
/// "Finalizing…".
///
/// Every instant rides in on the action, so these run deterministically: no
/// clock, no service, no task. What the test image cannot show is an effect
/// being executed — that the microphone really opens, that the HUD really
/// draws, that the paste lands — which belongs to the built app.
enum TalkifyDictationMachineTests {
    private typealias Machine = TalkifyDictationSessionMachine
    private typealias Effect = TalkifyDictationSessionMachine.Effect
    private typealias State = TalkifyDictationSessionMachine.State

    private static let t0 = ContinuousClock.now

    private static func at(_ milliseconds: Int) -> ContinuousClock.Instant {
        t0.advanced(by: .milliseconds(milliseconds))
    }

    /// The same arithmetic the machine uses to turn a duration into the
    /// speaking duration it hands the recognizer.
    private static func seconds(_ from: ContinuousClock.Instant,
                                to: ContinuousClock.Instant) -> Double {
        let components = from.duration(to: to).components
        return Double(components.seconds) + Double(components.attoseconds) / 1e18
    }

    private static func speakingDuration(_ effects: [Effect]) -> TimeInterval? {
        for effect in effects {
            if case let .finishRecognition(speakingDuration) = effect { return speakingDuration }
        }
        return nil
    }

    private static func has(_ effect: Effect, in effects: [Effect]) -> Bool {
        effects.contains(effect)
    }

    /// Press and approval: the guards' answer is what opens the session, so
    /// every fixture below that wants a live session starts here.
    private static func approvedPress(_ machine: inout Machine) {
        _ = machine.reduce(.triggerPressed(now: t0))
        _ = machine.reduce(.beginApproved)
    }

    /// A session recognized and recording. Every session opens latched now,
    /// so there is one shape: the press, the approval, and recognition
    /// answering.
    private static func recordingSession(_ machine: inout Machine) {
        approvedPress(&machine)
        _ = machine.reduce(.recognitionStarted(now: at(200)))
    }

    static func run(_ suite: TestSuite) {
        beginsOnlyWhenTheGuardsApprove(suite)
        pressStartsAndPressStops(suite)
        releasesNeverEndTheSession(suite)
        menuKeyLatchesAndFinishes(suite)
        escapeWhileStarting(suite)
        escapeWhileRecording(suite)
        escapeWhileFinalizing(suite)
        restartWhileActive(suite)
        emptyTranscriptKeepsNoSpeechPolicy(suite)
        finalizingDoesNotFlashTheDraft(suite)
        recognitionFailures(suite)
        readAloudYieldsToTheSession(suite)
        sessionEndedIsTheReset(suite)
    }

    // MARK: - Starting

    private static func beginsOnlyWhenTheGuardsApprove(_ suite: TestSuite) {
        var machine = Machine()
        suite.expect(machine.state == .idle && !machine.isSessionActive,
                     "a machine begins idle and inactive")
        suite.expect(machine.reduce(.triggerPressed(now: t0)) == [.checkAndBegin],
                     "pressing the trigger runs the begin guards, nothing else")
        suite.expect(machine.state == .idle && !machine.isSessionActive,
                     "a press alone opens no session: the guards own the start")
        suite.expect(machine.reduce(.triggerPressed(now: at(60))) == [.checkAndBegin],
                     "pressing again while waiting on the guards re-runs the guards, and nothing else")
        suite.expect(machine.state == .idle, "waiting on the guards is still not a session")
        // Every press asks for a latched session now; the newest press is the
        // one the guards answer.
        suite.expect(machine.reduce(.beginApproved).contains(.showListening(latched: true))
                         && machine.state == .starting(.latched),
                     "the session opens latched on the newest press, got \(machine.state)")
        suite.expect(machine.reduce(.sessionEnded).contains(.notifyRecording(false)),
                     "the reset releases the session that opened on that press")
        suite.expect(machine.state == .idle, "the reset leaves the machine idle")

        // The plain sequence, one press to a live session.
        var session = Machine()
        _ = session.reduce(.triggerPressed(now: t0))
        suite.expect(session.reduce(.beginApproved) == [
            .setEscapeCapture(true), .showListening(latched: true),
            .notifyRecording(true), .beginRecognition,
        ], "an approved begin shows listening, marks recording, and starts recognition")
        suite.expect(session.state == .starting(.latched) && session.isSessionActive,
                     "the session exists from the approval, latched on the press that asked for it")
        suite.expect(session.reduce(.triggerPressed(now: at(300))) == [],
                     "a press inside a session that is starting queues its finish, and begins no second session")
        suite.expect(session.reduce(.recognitionStarted(now: at(200))) == [.startNoSpeechTimer, .stopNoSpeechTimer,
                                                                         .setEscapeCapture(false), .showFinalizing,
                                                                         .finishRecognition(speakingDuration: 0)],
                     "recognition starting answers the queued finish at once")
        suite.expect(session.state == .finishing, "the queued press finalizes the session that was starting")

        // The guards' own rejection: nothing starts, and a late approval for a
        // begin that was rejected cannot open a session behind the rejection.
        var rejected = Machine()
        _ = rejected.reduce(.triggerPressed(now: t0))
        suite.expect(rejected.reduce(.beginRejected) == [], "a rejected begin produces no effect")
        suite.expect(rejected.state == .idle, "a rejected begin leaves the machine idle")
        suite.expect(rejected.reduce(.beginApproved) == [],
                     "an approval for a begin that was already rejected does nothing")
        suite.expect(rejected.reduce(.recognitionStarted(now: at(300))) == [] && rejected.state == .idle,
                     "a recognition reply for a begin that was rejected starts nothing")

        var late = Machine()
        suite.expect(late.reduce(.beginApproved) == [] && late.state == .idle,
                     "an approval with no gesture waiting never starts a session")
        var noSession = Machine()
        suite.expect(noSession.reduce(.recognitionStarted(now: at(100))) == [],
                     "a recognition reply with no session waiting is ignored")
    }

    // MARK: - The gesture

    private static func pressStartsAndPressStops(_ suite: TestSuite) {
        var machine = Machine()
        approvedPress(&machine)
        suite.expect(machine.reduce(.triggerReleased(now: at(120))) == [],
                     "releasing never ends a session: the trigger is a toggle now")
        suite.expect(machine.state == .starting(.latched), "the latch is kept through starting")
        _ = machine.reduce(.recognitionStarted(now: at(200)))
        suite.expect(machine.state == .recording(.latched),
                     "recognition starting keeps the session latched")
        // A latched session ends on the next press of the same key, not on a
        // release: the key is already up.
        let effects = machine.reduce(.triggerPressed(now: at(1_200)))
        suite.expect(effects.first == .stopNoSpeechTimer
                         && has(.setEscapeCapture(false), in: effects)
                         && has(.showFinalizing, in: effects),
                     "pressing again closes a latched session and finalizes it: \(effects)")
        suite.expect(machine.state == .finishing, "the latched session is finalizing")
        suite.expectClose(speakingDuration(effects) ?? -1, seconds(at(200), to: at(1_200)),
                          "the speaking duration is measured from recognition start")

        // A release mid-session does nothing at any moment: the key being up
        // is not a stop, the next press is.
        var recording = Machine()
        recordingSession(&recording)
        suite.expect(recording.reduce(.triggerReleased(now: at(240))) == []
                     && recording.reduce(.triggerReleased(now: at(2_000))) == [],
                     "releases mid-session never touch the live session")
        suite.expect(recording.state == .recording(.latched), "the live session keeps running latched")
        suite.expect(has(.showFinalizing, in: recording.reduce(.triggerPressed(now: at(900)))),
                     "the live session finalizes on the next press")
    }

    private static func releasesNeverEndTheSession(_ suite: TestSuite) {
        // The released-key paths of the old push-to-talk gesture: a release
        // while starting, while recording, and while finishing. None of them
        // ends anything now; the toggle's stop is the next press.
        var starting = Machine()
        approvedPress(&starting)
        suite.expect(starting.reduce(.triggerReleased(now: at(600))) == []
                     && starting.state == .starting(.latched),
                     "a release while starting changes nothing")
        let effects = starting.reduce(.recognitionStarted(now: at(700)))
        suite.expect(effects == [.startNoSpeechTimer],
                     "recognition answering runs no queued finish: \(effects)")
        suite.expect(starting.state == .recording(.latched), "the session records on")

        var recording = Machine()
        recordingSession(&recording)
        suite.expect(recording.reduce(.triggerReleased(now: at(2_000))) == [],
                     "a release while recording finalizes nothing")
        suite.expect(recording.state == .recording(.latched), "the recording session is untouched")

        var finishing = Machine()
        recordingSession(&finishing)
        _ = finishing.reduce(.triggerPressed(now: at(1_000)))
        suite.expect(finishing.state == .finishing, "the press put the session into finishing")
        suite.expect(finishing.reduce(.triggerReleased(now: at(2_500))) == [],
                     "a release in the finishing state does nothing")
        suite.expect(finishing.reduce(.triggerPressed(now: at(2_600))) == [],
                     "pressing while finalizing starts nothing")
    }

    private static func menuKeyLatchesAndFinishes(_ suite: TestSuite) {
        // The tap-to-latch key: one press, no release gesture at all.
        var machine = Machine()
        suite.expect(machine.reduce(.menuToggled(now: t0)) == [.checkAndBegin],
                     "the menu key runs the begin guards")
        suite.expect(machine.state == .idle, "the menu key's begin is still waiting on the guards")
        suite.expect(machine.reduce(.beginApproved).contains(.showListening(latched: true)),
                     "the menu key's session opens latched")
        suite.expect(machine.state == .starting(.latched), "the menu session starts latched")
        _ = machine.reduce(.recognitionStarted(now: at(200)))
        let effects = machine.reduce(.menuToggled(now: at(900)))
        suite.expect(has(.showFinalizing, in: effects) && machine.state == .finishing,
                     "the menu key again finalizes the live session")
        suite.expectClose(speakingDuration(effects) ?? -1, seconds(at(200), to: at(900)),
                          "the menu key's finish measures from recognition start")

        // The menu key while starting queues; while finishing or cancelling it
        // is the key of a session that is already on its way out, so nothing.
        var starting = Machine()
        _ = starting.reduce(.menuToggled(now: t0))
        _ = starting.reduce(.beginApproved)
        suite.expect(starting.state == .starting(.latched), "the menu session is starting")
        suite.expect(starting.reduce(.menuToggled(now: at(100))) == [],
                     "the menu key while starting queues the finish")
        suite.expect(has(.showFinalizing, in: starting.reduce(.recognitionStarted(now: at(150)))),
                     "the queued menu finish runs when recognition answers")
        suite.expect(starting.state == .finishing, "the queued menu finish finalized the session")

        var finishing = Machine()
        recordingSession(&finishing)
        _ = finishing.reduce(.triggerPressed(now: at(2_000)))
        suite.expect(finishing.state == .finishing, "fixture reaches finishing")
        suite.expect(finishing.reduce(.menuToggled(now: at(3_000))) == [],
                     "the menu key does nothing while finishing")
        var cancelling = Machine()
        recordingSession(&cancelling)
        _ = cancelling.reduce(.escapePressed)
        suite.expect(cancelling.state == .cancelling, "fixture reaches cancelling")
        suite.expect(cancelling.reduce(.menuToggled(now: at(3_000))) == [],
                     "the menu key does nothing while cancelling")
    }

    // MARK: - Escape

    private static func escapeWhileStarting(_ suite: TestSuite) {
        var machine = Machine()
        approvedPress(&machine)
        suite.expect(machine.reduce(.escapePressed) == [
            .cancelStartTask, .stopNoSpeechTimer, .setEscapeCapture(false), .hideHUD,
        ], "Escape while starting tears the start task down and hides the HUD")
        suite.expect(machine.state == .cancelling, "the session is cancelling")
        suite.expect(machine.reduce(.recognitionStarted(now: at(400))) == [.cancelRecognition],
                     "the start task reporting back after Escape only cancels recognition")
        suite.expect(machine.state == .cancelling,
                     "a late start reply does not put the session back into recording")
        suite.expect(machine.reduce(.escapePressed) == [],
                     "Escape again while cancelling does nothing")
        suite.expect(machine.reduce(.updateReceived(hasVisibleText: true)) == [.stopNoSpeechTimer, .showLiveText],
                     "an update that arrives mid-cancel is not swallowed by the machine")
        // Escape's own cancel is not overwritten by a queued finish: the
        // release that queued it is behind the Escape now.
        var queued = Machine()
        approvedPress(&queued)
        _ = queued.reduce(.triggerReleased(now: at(600)))
        _ = queued.reduce(.escapePressed)
        suite.expect(queued.reduce(.recognitionStarted(now: at(800))) == [.cancelRecognition],
                     "Escape wins a queued finish: the reply only cancels")
        suite.expect(queued.state == .cancelling, "the escaped session stays cancelling")
    }

    private static func escapeWhileRecording(_ suite: TestSuite) {
        var machine = Machine()
        recordingSession(&machine)
        suite.expect(machine.reduce(.escapePressed) == [
            .stopNoSpeechTimer, .setEscapeCapture(false), .hideHUD, .cancelRecognition,
        ], "Escape while recording cancels recognition and hides the HUD")
        suite.expect(machine.state == .cancelling, "the live session is cancelling")
        suite.expect(machine.isSessionActive,
                     "a cancelling session is still a session until it is reset")
        suite.expect(machine.reduce(.triggerPressed(now: at(900))) == [],
                     "Escape's session cannot be re-pressed into a new session")
        suite.expect(machine.reduce(.noSpeechTimedOut) == [],
                     "the no-speech timer cannot cancel a session Escape already cancelled")
        suite.expect(machine.reduce(.beginApproved) == [],
                     "a stray approval cannot revive a cancelled session")
    }

    private static func escapeWhileFinalizing(_ suite: TestSuite) {
        // The words are already being finalized: Escape must not take them
        // away, and it must not cancel the finish that is running.
        var machine = Machine()
        recordingSession(&machine)
        _ = machine.reduce(.triggerPressed(now: at(2_000)))
        suite.expect(machine.state == .finishing, "the second press finalized")
        suite.expect(machine.reduce(.escapePressed) == [],
                     "Escape while finalizing does nothing: the words are on their way out")
        suite.expect(machine.state == .finishing, "the session stays finalizing")
        suite.expect(machine.reduce(.updateReceived(hasVisibleText: true)) == [.stopNoSpeechTimer],
                     "the recognizer's final results do not flash a draft over the finalizing band")
        suite.expect(machine.reduce(.noSpeechTimedOut) == [],
                     "the no-speech policy is spent once the session is finalizing")
        suite.expect(machine.reduce(.triggerPressed(now: at(2_400))) == [],
                     "the trigger cannot claim a finalizing session as a new one")
    }

    private static func restartWhileActive(_ suite: TestSuite) {
        // A press inside a live recording session is the trigger of that
        // session: it queues that session's finish, and it must never open a
        // second one on top of the first.
        var machine = Machine()
        recordingSession(&machine)
        let stopped = machine.reduce(.triggerPressed(now: at(400)))
        suite.expect(has(.showFinalizing, in: stopped) && machine.state == .finishing,
                     "the press inside a live session is that session's stop, not a new one: \(stopped)")
        suite.expect(machine.reduce(.beginApproved) == [],
                     "a stray approval during the closing session starts no second session")
        suite.expect(machine.reduce(.menuToggled(now: at(600))) == [],
                     "the menu key does not touch a session that is already closing")

        // The same press on a latched session is the gesture that ends it.
        var latched = Machine()
        recordingSession(&latched)
        suite.expect(latched.state == .recording(.latched), "a latched session is recording")
        suite.expect(has(.showFinalizing, in: latched.reduce(.triggerPressed(now: at(600)))),
                     "the press that ends a latched session finalizes it")
        suite.expect(latched.reduce(.triggerPressed(now: at(700))) == [],
                     "a further press inside the finalizing session is ignored")
    }

    // MARK: - The no-speech policy and the draft

    private static func emptyTranscriptKeepsNoSpeechPolicy(_ suite: TestSuite) {
        var machine = Machine()
        recordingSession(&machine)
        suite.expect(machine.reduce(.updateReceived(hasVisibleText: false)) == [.showLiveText],
                     "an empty transcript shows the draft and leaves the no-speech timer armed")
        suite.expect(machine.reduce(.noSpeechTimedOut) == [
            .stopNoSpeechTimer, .setEscapeCapture(false), .hideHUD, .cancelRecognition,
        ], "a session that heard nothing cancels itself")
        suite.expect(machine.state == .cancelling, "the silent session is cancelling")

        var spoke = Machine()
        recordingSession(&spoke)
        suite.expect(spoke.reduce(.updateReceived(hasVisibleText: true)) == [.stopNoSpeechTimer, .showLiveText],
                     "the first visible word stops the no-speech timer")
        suite.expect(spoke.reduce(.noSpeechTimedOut) == [],
                     "a session that has spoken is never cancelled for silence")
        suite.expect(spoke.reduce(.updateReceived(hasVisibleText: false)) == [.showLiveText],
                     "a transcript that empties again does not re-arm the no-speech timer")
        suite.expect(spoke.reduce(.noSpeechTimedOut) == [],
                     "the policy stays disarmed for the rest of the session")

        // An empty session still finalizes: the machine never decides the
        // transcript is too short to insert, and never drops words on its own.
        let spoken = spoke.reduce(.triggerPressed(now: at(3_000)))
        suite.expect(has(.finishRecognition(speakingDuration: seconds(at(200), to: at(3_000))), in: spoken),
                     "a session that spoke finalizes on the next press")
        var quiet = Machine()
        recordingSession(&quiet)
        let silent = quiet.reduce(.triggerPressed(now: at(3_000)))
        suite.expect(has(.finishRecognition(speakingDuration: seconds(at(200), to: at(3_000))), in: silent),
                     "a session that said nothing finalizes the same way, on the next press")
    }

    private static func finalizingDoesNotFlashTheDraft(_ suite: TestSuite) {
        var machine = Machine()
        recordingSession(&machine)
        _ = machine.reduce(.triggerPressed(now: at(2_000)))
        suite.expect(machine.reduce(.updateReceived(hasVisibleText: false)) == [],
                     "no draft is shown while the band says Finalizing")
        suite.expect(machine.reduce(.updateReceived(hasVisibleText: true)) == [.stopNoSpeechTimer],
                     "only the timer is stopped for a late final result")
        suite.expect(machine.reduce(.updateReceived(hasVisibleText: false)) == [],
                     "an empty late result adds nothing to the finalizing band")
        // An update from a session that already ended is dropped entirely.
        var ended = Machine()
        suite.expect(ended.reduce(.updateReceived(hasVisibleText: true)) == [],
                     "an update with no session is ignored")
        suite.expect(ended.reduce(.noSpeechTimedOut) == [],
                     "the no-speech timer of a session that never started cancels nothing")
    }

    // MARK: - Failures

    private static func recognitionFailures(_ suite: TestSuite) {
        var recording = Machine()
        recordingSession(&recording)
        suite.expect(recording.reduce(.recognitionFailed(wasCancelled: false)) == [
            .stopNoSpeechTimer, .setEscapeCapture(false), .cancelRecognition,
        ], "a recognition failure mid-session releases the session's holds")
        suite.expect(recording.state == .cancelling, "the failed session is cancelling")

        var cancelled = Machine()
        recordingSession(&cancelled)
        _ = cancelled.reduce(.escapePressed)
        suite.expect(cancelled.reduce(.recognitionFailed(wasCancelled: true)) == [
            .stopNoSpeechTimer, .setEscapeCapture(false), .notifyRecording(false),
        ], "the cancelled start task reports back as a reset")
        suite.expect(cancelled.state == .idle && !cancelled.isSessionActive,
                     "a cancelled failure leaves the machine idle")

        var escapeBeforeStart = Machine()
        approvedPress(&escapeBeforeStart)
        _ = escapeBeforeStart.reduce(.escapePressed)
        suite.expect(escapeBeforeStart.reduce(.recognitionFailed(wasCancelled: false)) == [
            .stopNoSpeechTimer, .setEscapeCapture(false), .notifyRecording(false),
        ], "a failure of a start Escape already cancelled is the reset, not a second cancel")

        var idle = Machine()
        suite.expect(idle.reduce(.recognitionFailed(wasCancelled: false)) == [],
                     "a failure with no session does nothing")
        suite.expect(idle.state == .idle, "a late failure cannot leave the machine in a session")
    }

    // MARK: - Coexistence with read-aloud

    private static func readAloudYieldsToTheSession(_ suite: TestSuite) {
        var machine = Machine()
        suite.expect(machine.reduce(.readAloudPressed) == [.triggerReadAloud],
                     "with no session, the read-aloud key is answered")
        recordingSession(&machine)
        suite.expect(machine.reduce(.readAloudPressed) == [],
                     "a live dictation session keeps the key: no read-aloud on top of it")
        _ = machine.reduce(.triggerReleased(now: at(2_000)))
        suite.expect(machine.reduce(.readAloudPressed) == [],
                     "the key stays taken through the finalizing session")
        _ = machine.reduce(.sessionEnded)
        suite.expect(machine.reduce(.readAloudPressed) == [.triggerReadAloud],
                     "the key is the app's again once the session is reset")
    }

    // MARK: - The terminal reset

    private static func sessionEndedIsTheReset(_ suite: TestSuite) {
        var machine = Machine()
        recordingSession(&machine)
        _ = machine.reduce(.escapePressed)
        suite.expect(machine.reduce(.sessionEnded) == [
            .stopNoSpeechTimer, .setEscapeCapture(false), .notifyRecording(false),
        ], "the terminal reset releases every hold of the session")
        suite.expect(machine.state == .idle && !machine.isSessionActive,
                     "the reset leaves the machine idle")
        // Only after that reset may a new session begin: a press inside a live
        // session is ignored (restartWhileActive), and after the reset the
        // guards run again, on the new press's own gesture.
        suite.expect(machine.reduce(.triggerPressed(now: at(5_000))) == [.checkAndBegin],
                     "a new press after the reset runs the guards for a new session")
        suite.expect(machine.state == .idle, "the new session is not open before the guards answer")
        suite.expect(machine.reduce(.beginApproved).contains(.showListening(latched: true)),
                     "the new session opens latched, with a fresh listening state")
        suite.expect(machine.state == .starting(.latched),
                     "the new session is its own, not the old one's")

        // The reset is also what ends a finished session, and it clears the
        // queued gestures: a finish queued for a start that never answered is
        // gone, so a later recognition reply cannot finalize a session that is
        // already over.
        var queued = Machine()
        approvedPress(&queued)
        _ = queued.reduce(.triggerPressed(now: at(600)))
        _ = queued.reduce(.sessionEnded)
        suite.expect(queued.state == .idle, "the reset clears a session that was still starting")
        suite.expect(queued.reduce(.recognitionStarted(now: at(900))) == [],
                     "a recognition reply for a session that was reset does nothing")
        suite.expect(queued.state == .idle, "the machine stays idle for that late reply")

        // A gesture waiting on the guards is cleared by the reset too: the next
        // approval cannot open a session for a press that has been forgotten.
        var gesture = Machine()
        _ = gesture.reduce(.menuToggled(now: t0))
        suite.expect(gesture.state == .idle, "a menu press waiting on the guards is still idle")
        _ = gesture.reduce(.sessionEnded)
        suite.expect(gesture.reduce(.beginApproved) == [] && gesture.state == .idle,
                     "the reset drops a gesture that never got its approval")
    }
}
