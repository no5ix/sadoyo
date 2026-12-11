// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Exercises the migrated Talkify reducer without a microphone, AppKit event
/// monitor, or SpeechAnalyzer runtime.
enum TalkifyDictationSessionMachineTests {
    static func run(_ suite: TestSuite) {
        testHoldToDictate(suite)
        testQuickTapLatches(suite)
        testReleaseBeforeRecognitionStarts(suite)
        testEscapeCancellation(suite)
        testNoSpeechTimeout(suite)
        testRejectedBegin(suite)
    }

    private static func testHoldToDictate(_ suite: TestSuite) {
        let clock = ContinuousClock()
        let start = clock.now
        var machine = TalkifyDictationSessionMachine()

        suite.expect(machine.reduce(.triggerPressed(now: start)) == [.checkAndBegin],
                     "a trigger press asks the controller to run begin guards")
        let approved = machine.reduce(.beginApproved)
        suite.expect(approved == [
            .setEscapeCapture(true),
            .showListening(latched: false),
            .notifyRecording(true),
            .beginRecognition,
        ], "an approved hold begins one listening session")

        let recordingStart = start.advanced(by: .milliseconds(20))
        suite.expect(machine.reduce(.recognitionStarted(now: recordingStart)) == [.startNoSpeechTimer],
                     "recognition startup enters recording and starts the no-speech timer")

        let release = machine.reduce(.triggerReleased(now: start.advanced(by: .milliseconds(520))))
        suite.expect(release.count == 4, "releasing a held trigger starts finalization")
        suite.expect(release.contains(.stopNoSpeechTimer), "finishing stops the no-speech timer")
        suite.expect(release.contains(.setEscapeCapture(false)), "finishing stops Escape capture")
        suite.expect(release.contains(.showFinalizing), "the HUD shows finalization")
        if case let .finishRecognition(duration)? = release.last {
            suite.expectClose(duration, 0.5, "speaking duration excludes recognition startup")
        } else {
            suite.expect(false, "finishing emits a final recognition effect")
        }
        suite.expect(machine.state == .finishing, "the reducer remains finishing until delivery ends")
        suite.expect(machine.reduce(.sessionEnded).contains(.notifyRecording(false)),
                     "ending a session clears the recording state")
        suite.expect(machine.state == .idle, "a completed session returns to idle")
    }

    private static func testQuickTapLatches(_ suite: TestSuite) {
        let start = ContinuousClock().now
        var machine = TalkifyDictationSessionMachine()
        _ = machine.reduce(.triggerPressed(now: start))
        _ = machine.reduce(.beginApproved)

        suite.expect(machine.reduce(.triggerReleased(now: start.advanced(by: .milliseconds(100))))
                         == [.showLatched],
                     "a quick release latches instead of finishing")
        suite.expect(machine.state == .starting(.latched),
                     "the latch survives while recognition is still starting")
        suite.expect(machine.reduce(.recognitionStarted(now: start.advanced(by: .milliseconds(300))))
                         == [.startNoSpeechTimer],
                     "recognition starts in the latched state")

        let finish = machine.reduce(.triggerPressed(now: start.advanced(by: .milliseconds(400))))
        suite.expect(finish.contains(.showFinalizing),
                     "the next trigger press finishes a latched dictation")
        suite.expect(machine.state == .finishing, "latched dictation enters finalization")
    }

    private static func testReleaseBeforeRecognitionStarts(_ suite: TestSuite) {
        let start = ContinuousClock().now
        var machine = TalkifyDictationSessionMachine()
        _ = machine.reduce(.triggerPressed(now: start))
        _ = machine.reduce(.beginApproved)

        _ = machine.reduce(.triggerReleased(now: start.advanced(by: .milliseconds(80))))
        let started = machine.reduce(.recognitionStarted(now: start.advanced(by: .milliseconds(500))))
        suite.expect(started == [.startNoSpeechTimer],
                     "a quick release during startup remains latched when recognition becomes ready")
        suite.expect(machine.state == .recording(.latched),
                     "the startup race does not lose the latch")
    }

    private static func testEscapeCancellation(_ suite: TestSuite) {
        let start = ContinuousClock().now
        var machine = TalkifyDictationSessionMachine()
        _ = machine.reduce(.triggerPressed(now: start))
        _ = machine.reduce(.beginApproved)
        _ = machine.reduce(.recognitionStarted(now: start.advanced(by: .milliseconds(300))))

        let effects = machine.reduce(.escapePressed)
        suite.expect(effects.contains(.hideHUD), "Escape hides the dictation HUD")
        suite.expect(effects.contains(.cancelRecognition), "Escape cancels active recognition")
        suite.expect(machine.state == .cancelling, "Escape enters the cancelling state")
        _ = machine.reduce(.recognitionFailed(wasCancelled: true))
        suite.expect(machine.state == .idle, "a cancelled start or session returns to idle")
    }

    private static func testNoSpeechTimeout(_ suite: TestSuite) {
        let start = ContinuousClock().now
        var machine = TalkifyDictationSessionMachine()
        _ = machine.reduce(.triggerPressed(now: start))
        _ = machine.reduce(.beginApproved)
        _ = machine.reduce(.recognitionStarted(now: start.advanced(by: .milliseconds(300))))

        let timeout = machine.reduce(.noSpeechTimedOut)
        suite.expect(timeout.contains(.hideHUD), "a silent session hides its HUD")
        suite.expect(timeout.contains(.cancelRecognition), "a silent session is cancelled")

        var spoken = TalkifyDictationSessionMachine()
        _ = spoken.reduce(.triggerPressed(now: start))
        _ = spoken.reduce(.beginApproved)
        _ = spoken.reduce(.recognitionStarted(now: start.advanced(by: .milliseconds(300))))
        suite.expect(spoken.reduce(.updateReceived(hasVisibleText: true)).contains(.stopNoSpeechTimer),
                     "visible speech stops the no-speech timer")
        suite.expect(spoken.reduce(.noSpeechTimedOut).isEmpty,
                     "a session with recognized speech is not timed out")
    }

    private static func testRejectedBegin(_ suite: TestSuite) {
        let start = ContinuousClock().now
        var machine = TalkifyDictationSessionMachine()
        _ = machine.reduce(.triggerPressed(now: start))
        suite.expect(machine.reduce(.beginRejected).isEmpty,
                     "a rejected begin produces no service side effects")
        suite.expect(machine.state == .idle, "a rejected begin leaves the reducer idle")
        suite.expect(machine.reduce(.beginApproved).isEmpty,
                     "a late approval cannot revive a rejected gesture")
    }
}
