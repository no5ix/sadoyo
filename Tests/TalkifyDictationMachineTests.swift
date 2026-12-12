// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The Direct Dictation session's state machine, driven as the pure reducer it
/// is: actions in, transition inside, effects out.
///
/// This is the state the controllers rely on, so the rules a regression breaks
/// are the gesture and race rules: the machine starts nothing before the
/// controller's begin guards approve it, a quick tap latches and a long hold
/// finalizes, a release that lands before recognition answers is *queued*
/// rather than lost, a press inside a live session never restarts it, Escape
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

    /// A session recognized and recording, on a held key.
    private static func heldSession(_ machine: inout Machine) {
        approvedPress(&machine)
        _ = machine.reduce(.recognitionStarted(now: at(200)))
    }

    /// A session recognized and recording, latched by a quick tap: the press
    /// and the release both land before the guards answer.
    private static func latchedSession(_ machine: inout Machine) {
        approvedPress(&machine)
        _ = machine.reduce(.triggerReleased(now: at(50)))
        _ = machine.reduce(.recognitionStarted(now: at(200)))
    }

    static func run(_ suite: TestSuite) {
        beginsOnlyWhenTheGuardsApprove(suite)
        quickTapLatches(suite)
        longHoldFinishes(suite)
        tapThresholdBoundary(suite)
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
        // The newest press is the gesture the session opens on: a latch that
        // has been released and pressed again must not open the old gesture.
        suite.expect(machine.reduce(.beginApproved).contains(.showListening(latched: false))
                         && machine.state == .starting(.held(startedAt: at(60))),
                     "the session opens on the newest press, got \(machine.state)")
        suite.expect(machine.reduce(.sessionEnded).contains(.notifyRecording(false)),
                     "the reset releases the session that opened on that press")
        suite.expect(machine.state == .idle, "the reset leaves the machine idle")

        // The plain sequence, one press to a live session.
        var session = Machine()
        _ = session.reduce(.triggerPressed(now: t0))
        suite.expect(session.reduce(.beginApproved) == [
            .setEscapeCapture(true), .showListening(latched: false),
            .notifyRecording(true), .beginRecognition,
        ], "an approved begin shows listening, marks recording, and starts recognition")
        suite.expect(session.state == .starting(.held(startedAt: t0)) && session.isSessionActive,
                     "the session exists from the approval, on the gesture that asked for it")
        suite.expect(session.reduce(.triggerPressed(now: at(300))) == [],
                     "a press inside a session that is starting begins no second session")
        suite.expect(session.state == .starting(.held(startedAt: t0)),
                     "the extra press leaves the starting session untouched")
        suite.expect(session.reduce(.recognitionStarted(now: at(200))) == [.startNoSpeechTimer],
                     "recognition starting moves to recording and arms the no-speech policy")
        suite.expect(session.state == .recording(.held(startedAt: t0)),
                     "the held gesture survives into the recording state")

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

    private static func quickTapLatches(_ suite: TestSuite) {
        var machine = Machine()
        approvedPress(&machine)
        suite.expect(machine.reduce(.triggerReleased(now: at(120))) == [.showLatched],
                     "releasing inside the tap threshold latches")
        suite.expect(machine.state == .starting(.latched), "the latch is kept through starting")
        // The latch is a gesture change, not a new session: the start task is
        // already running and Escape is already captured.
        suite.expect(machine.state != .starting(.held(startedAt: t0)),
                     "a latched session is not the held form any more")
        _ = machine.reduce(.recognitionStarted(now: at(200)))
        suite.expect(machine.state == .recording(.latched),
                     "a latched session is latched once recognition starts")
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

        // A quick release mid-session latches too, and does not finalize: the
        // tap is the latch, not the send.
        var recording = Machine()
        heldSession(&recording)
        suite.expect(recording.state == .recording(.held(startedAt: t0)), "recording on a held key")
        // The threshold is measured from the press, not from recognition: a
        // release under it, once the session is live, is the tap that latches.
        suite.expect(recording.reduce(.triggerReleased(now: at(240))) == [.showLatched],
                     "a release under the threshold mid-session latches rather than finalizing")
        suite.expect(recording.state == .recording(.latched), "the live session keeps running latched")
        suite.expect(has(.showFinalizing, in: recording.reduce(.triggerPressed(now: at(900)))),
                     "the latched live session then finalizes on the next press")
    }

    private static func longHoldFinishes(_ suite: TestSuite) {
        // Released after the threshold while the start task is still running:
        // the finish is queued, because there is nothing to finish yet, and
        // runs the moment recognition answers.
        var machine = Machine()
        approvedPress(&machine)
        suite.expect(machine.state == .starting(.held(startedAt: t0)), "the session is starting")
        suite.expect(machine.reduce(.triggerReleased(now: at(600))) == [],
                     "a long release while starting queues the finish")
        suite.expect(machine.state == .starting(.held(startedAt: t0)),
                     "queueing the finish leaves the session starting")
        let effects = machine.reduce(.recognitionStarted(now: at(700)))
        suite.expect(effects == [.startNoSpeechTimer, .stopNoSpeechTimer, .setEscapeCapture(false),
                                 .showFinalizing, .finishRecognition(speakingDuration: 0)],
                     "recognition starting runs the queued finish at once: \(effects)")
        suite.expect(machine.state == .finishing, "the queued finish lands in the finishing state")
        // The queued finish is spent: recognition answering twice does not
        // finalize twice.
        suite.expect(machine.reduce(.recognitionStarted(now: at(800))) == [],
                     "a second start reply finalizes nothing a second time")

        // Released after the threshold while recording: finish immediately.
        var recording = Machine()
        heldSession(&recording)
        let done = recording.reduce(.triggerReleased(now: at(2_000)))
        suite.expect(done == [.stopNoSpeechTimer, .setEscapeCapture(false), .showFinalizing,
                              .finishRecognition(speakingDuration: seconds(at(200), to: at(2_000)))],
                     "a long release finalizes with the words spoken so far: \(done)")
        suite.expect(recording.state == .finishing, "the released session is finalizing")
        suite.expect(recording.reduce(.triggerReleased(now: at(2_500))) == [],
                     "a second release in the finishing state does nothing")
        suite.expect(recording.reduce(.triggerPressed(now: at(2_600))) == [],
                     "pressing while finalizing starts nothing")
    }

    private static func tapThresholdBoundary(_ suite: TestSuite) {
        suite.expect(Machine.tapThreshold == .milliseconds(250),
                     "the tap threshold is the documented 250 ms, got \(Machine.tapThreshold)")
        var quick = Machine()
        approvedPress(&quick)
        suite.expect(quick.reduce(.triggerReleased(now: at(249))) == [.showLatched],
                     "a release just inside the threshold latches")
        suite.expect(quick.state == .starting(.latched), "the tap's latch is the session's gesture now")
        var exact = Machine()
        approvedPress(&exact)
        suite.expect(exact.reduce(.triggerReleased(now: at(250))) == [],
                     "a release exactly at the threshold is a long hold, not a tap")
        suite.expect(exact.state == .starting(.held(startedAt: t0)),
                     "the long hold keeps the held gesture, so the finish is queued")
        suite.expect(has(.showFinalizing, in: exact.reduce(.recognitionStarted(now: at(300)))),
                     "the queued long-hold finish runs when recognition answers")
        // A release before the guards answer is a tap on the way in: the
        // gesture latches as soon as the session exists.
        var beforeGuards = Machine()
        _ = beforeGuards.reduce(.triggerPressed(now: t0))
        _ = beforeGuards.reduce(.triggerReleased(now: at(60)))
        suite.expect(beforeGuards.reduce(.beginApproved).contains(.showListening(latched: false)),
                     "a release that lands while the guards run is not a gesture yet: the session opens on the held key")
        suite.expect(beforeGuards.state == .starting(.held(startedAt: t0)),
                     "the machine keeps the press's own gesture, since the release preceded the approval")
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
        heldSession(&finishing)
        _ = finishing.reduce(.triggerReleased(now: at(2_000)))
        suite.expect(finishing.state == .finishing, "fixture reaches finishing")
        suite.expect(finishing.reduce(.menuToggled(now: at(3_000))) == [],
                     "the menu key does nothing while finishing")
        var cancelling = Machine()
        heldSession(&cancelling)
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
        heldSession(&machine)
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
        heldSession(&machine)
        _ = machine.reduce(.triggerReleased(now: at(2_000)))
        suite.expect(machine.state == .finishing, "the long release finalized")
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
        // session: on a held key it means nothing, and it must never open a
        // second one on top of the first.
        var machine = Machine()
        heldSession(&machine)
        suite.expect(machine.reduce(.triggerPressed(now: at(400))) == [],
                     "a press inside a held recording session is ignored")
        suite.expect(machine.state == .recording(.held(startedAt: t0)),
                     "the live session is untouched by the extra press")
        suite.expect(machine.reduce(.beginApproved) == [],
                     "a stray approval during a live session starts no second session")
        // The menu key is a toggle: inside a live session it closes that
        // session, and it can never open a second one beside it.
        let closed = machine.reduce(.menuToggled(now: at(500)))
        suite.expect(has(.showFinalizing, in: closed) && machine.state == .finishing,
                     "the menu key inside a held session closes it, as the same session: \(closed)")
        suite.expect(machine.reduce(.menuToggled(now: at(600))) == [],
                     "the menu key does not touch a session that is already closing")

        // The same press on a latched session is the gesture that ends it.
        var latched = Machine()
        latchedSession(&latched)
        suite.expect(latched.state == .recording(.latched), "a latched session is recording")
        suite.expect(has(.showFinalizing, in: latched.reduce(.triggerPressed(now: at(600)))),
                     "the press that ends a latched session finalizes it")
        suite.expect(latched.reduce(.triggerPressed(now: at(700))) == [],
                     "a further press inside the finalizing session is ignored")
    }

    // MARK: - The no-speech policy and the draft

    private static func emptyTranscriptKeepsNoSpeechPolicy(_ suite: TestSuite) {
        var machine = Machine()
        heldSession(&machine)
        suite.expect(machine.reduce(.updateReceived(hasVisibleText: false)) == [.showLiveText],
                     "an empty transcript shows the draft and leaves the no-speech timer armed")
        suite.expect(machine.reduce(.noSpeechTimedOut) == [
            .stopNoSpeechTimer, .setEscapeCapture(false), .hideHUD, .cancelRecognition,
        ], "a session that heard nothing cancels itself")
        suite.expect(machine.state == .cancelling, "the silent session is cancelling")

        var spoke = Machine()
        heldSession(&spoke)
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
        let spoken = spoke.reduce(.triggerReleased(now: at(3_000)))
        suite.expect(has(.finishRecognition(speakingDuration: seconds(at(200), to: at(3_000))), in: spoken),
                     "a session that spoke finalizes normally")
        var quiet = Machine()
        heldSession(&quiet)
        let silent = quiet.reduce(.triggerReleased(now: at(3_000)))
        suite.expect(has(.finishRecognition(speakingDuration: seconds(at(200), to: at(3_000))), in: silent),
                     "a session that said nothing finalizes the same way, on the same clock")
    }

    private static func finalizingDoesNotFlashTheDraft(_ suite: TestSuite) {
        var machine = Machine()
        heldSession(&machine)
        _ = machine.reduce(.triggerReleased(now: at(2_000)))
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
        heldSession(&recording)
        suite.expect(recording.reduce(.recognitionFailed(wasCancelled: false)) == [
            .stopNoSpeechTimer, .setEscapeCapture(false), .cancelRecognition,
        ], "a recognition failure mid-session releases the session's holds")
        suite.expect(recording.state == .cancelling, "the failed session is cancelling")

        var cancelled = Machine()
        heldSession(&cancelled)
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
        heldSession(&machine)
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
        heldSession(&machine)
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
        suite.expect(machine.reduce(.beginApproved).contains(.showListening(latched: false)),
                     "the new session opens with a fresh listening state")
        suite.expect(machine.state == .starting(.held(startedAt: at(5_000))),
                     "the new session carries its own gesture, not the old one's")

        // The reset is also what ends a finished session, and it clears the
        // queued gestures: a finish queued for a start that never answered is
        // gone, so a later recognition reply cannot finalize a session that is
        // already over.
        var queued = Machine()
        approvedPress(&queued)
        _ = queued.reduce(.triggerReleased(now: at(600)))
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
