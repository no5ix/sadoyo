// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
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
        testDropZone(suite)
        testTranscriptDestination(suite)
        testShortcutBindings(suite)
        testSoundSets(suite)
        testStagedTranscript(suite)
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
        ], "an approved hold presents the HUD before starting recognition")
        suite.expect(machine.reduce(.presentationReady) == [.beginRecognition],
                     "recognition starts only after the Notch expansion settles")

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
        _ = machine.reduce(.presentationReady)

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
        suite.expect(machine.reduce(.presentationReady) == [.beginRecognition],
                     "the microphone waits until the expansion settles even after an early release")
        let started = machine.reduce(.recognitionStarted(now: start.advanced(by: .milliseconds(500))))
        suite.expect(started == [.startNoSpeechTimer],
                     "a quick release during startup remains latched when recognition becomes ready")
        suite.expect(machine.state == .recording(.latched),
                     "the startup race does not lose the latch")
    }

    private static func testEscapeCancellation(_ suite: TestSuite) {
        let pendingStart = ContinuousClock().now
        var pending = TalkifyDictationSessionMachine()
        _ = pending.reduce(.triggerPressed(now: pendingStart))
        _ = pending.reduce(.beginApproved)
        let pendingCancel = pending.reduce(.escapePressed)
        suite.expect(pendingCancel.contains(.cancelStartTask) && pendingCancel.contains(.hideHUD),
                     "Escape cancels a session while the shared Notch expansion is still running")
        suite.expect(pending.reduce(.presentationReady).isEmpty,
                     "a cancelled expansion cannot start microphone recognition")

        let start = ContinuousClock().now
        var machine = TalkifyDictationSessionMachine()
        _ = machine.reduce(.triggerPressed(now: start))
        _ = machine.reduce(.beginApproved)
        _ = machine.reduce(.presentationReady)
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
        _ = machine.reduce(.presentationReady)
        _ = machine.reduce(.recognitionStarted(now: start.advanced(by: .milliseconds(300))))

        let timeout = machine.reduce(.noSpeechTimedOut)
        suite.expect(timeout.contains(.hideHUD), "a silent session hides its HUD")
        suite.expect(timeout.contains(.cancelRecognition), "a silent session is cancelled")

        var spoken = TalkifyDictationSessionMachine()
        _ = spoken.reduce(.triggerPressed(now: start))
        _ = spoken.reduce(.beginApproved)
        _ = spoken.reduce(.presentationReady)
        _ = spoken.reduce(.recognitionStarted(now: start.advanced(by: .milliseconds(300))))
        suite.expect(spoken.reduce(.updateReceived(hasVisibleText: true)).contains(.stopNoSpeechTimer),
                     "visible speech stops the no-speech timer")
        suite.expect(spoken.reduce(.noSpeechTimedOut).isEmpty,
                     "a session with recognized speech is not timed out")
    }

    private static func testDropZone(_ suite: TestSuite) {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let peek = TalkifyDropZone.next(
            after: .outside,
            at: CGPoint(x: 500, y: 700),
            in: screen
        )
        suite.expect(peek == .peek, "a drag entering the broad top band reveals the Notch target")
        let open = TalkifyDropZone.next(
            after: peek,
            at: CGPoint(x: 500, y: 750),
            in: screen
        )
        suite.expect(open == .open, "moving into the Notch catch area opens the drop target")
        suite.expect(
            TalkifyDropZone.next(after: .open, at: CGPoint(x: 800, y: 650), in: screen) == .open,
            "an open target remains sticky while the pointer stays over its expanded surface"
        )
        suite.expect(
            TalkifyDropZone.next(after: .open, at: CGPoint(x: 850, y: 600), in: screen) == .outside,
            "the open target closes after the pointer leaves its hold boundary"
        )
        suite.expect(
            !TalkifyDropZone.usesSecondaryLanguage(
                at: CGPoint(x: 450, y: 750), in: screen, hasSecondaryLanguage: true
            ) && TalkifyDropZone.usesSecondaryLanguage(
                at: CGPoint(x: 550, y: 750), in: screen, hasSecondaryLanguage: true
            ),
            "the left and right halves of the Notch select primary and second-language transcription"
        )
        suite.expect(
            !TalkifyDropZone.usesSecondaryLanguage(
                at: CGPoint(x: 550, y: 750), in: screen, hasSecondaryLanguage: false
            ),
            "the right half falls back to the primary language when no second language is configured"
        )
    }

    private static func testTranscriptDestination(_ suite: TestSuite) {
        let source = URL(fileURLWithPath: "/readonly/meeting.m4a")
        let chosen = URL(fileURLWithPath: "/chosen", isDirectory: true)
        let desktop = URL(fileURLWithPath: "/desktop", isDirectory: true)
        let probe = TalkifyTranscriptDestination.Probe(
            isDirectoryWritable: { url in url.path == chosen.path || url.path == desktop.path },
            fileExists: { url in
                ["meeting.txt", "meeting-2.txt"].contains(url.lastPathComponent)
            }
        )
        let folder = TalkifyTranscriptDestination.directory(
            for: source,
            preference: .besideSource,
            chosenFolder: chosen,
            desktop: desktop,
            probe: probe
        )
        suite.expect(folder == chosen, "an unwritable source folder falls back to the chosen folder")
        let output = TalkifyTranscriptDestination.uniqueURL(
            in: chosen,
            basename: "meeting",
            probe: probe
        )
        suite.expect(output.lastPathComponent == "meeting-3.txt",
                     "a second transcription never overwrites an existing transcript")
        let chosenPreference = TalkifyTranscriptDestination.directory(
            for: source,
            preference: .chosenFolder,
            chosenFolder: nil,
            desktop: desktop,
            probe: probe
        )
        suite.expect(chosenPreference == desktop,
                     "a missing chosen folder falls back to the source and then Desktop")
    }

    private static func testShortcutBindings(_ suite: TestSuite) {
        suite.expect(TalkifyTriggerKey.fn.keyCode == 63
                     && TalkifyTriggerKey.fn.modifier == .function,
                     "Fn remains the default hold-to-dictate trigger")
        suite.expect(TalkifyMouseTrigger.middleClick.buttonNumber == 2
                     && TalkifyMouseTrigger.button4.buttonNumber == 3
                     && TalkifyMouseTrigger.button5.buttonNumber == 4,
                     "Talkify mouse triggers use the same button numbering as SADOYO's mouse event service")
        suite.expect(TalkifyActionShortcut.readAloudR.requiredModifiers.contains(.control)
                     && TalkifyActionShortcut.readAloudR.requiredModifiers.contains(.shift),
                     "Read Aloud uses a non-system Control+Shift shortcut chord")
        suite.expect(TalkifyActionShortcut.translateT.keyCode != TalkifyActionShortcut.readAloudR.keyCode,
                     "Read Aloud and Translate have distinct default keys")
        suite.expect(TalkifyActionShortcut.readAloudOptionEscape.requiredModifiers == .option
                     && TalkifyActionShortcut.readAloudOptionEscape.keyCode == 53,
                     "Option-Escape remains available as a Read Aloud shortcut")
        let recorded = TalkifyActionShortcut(keyCode: 42, modifierFlags: [.command, .option], keyLabel: "L")
        suite.expect(TalkifyActionShortcut(rawValue: recorded.rawValue) == recorded,
                     "a custom recorded shortcut round-trips through preferences")
        suite.expect(Set(TalkifyTriggerKey.allCases.map(\.keyCode)).count == TalkifyTriggerKey.allCases.count,
                     "every offered keyboard trigger has a unique key code")
        suite.expect(TalkifyMouseTrigger.allCases.compactMap(\.buttonNumber).sorted() == Array(2...31),
                     "all auxiliary mouse buttons from Middle Click through Mouse 32 are available")
    }

    private static func testSoundSets(_ suite: TestSuite) {
        suite.expect(TalkifySoundSet.allCases.map(\.rawValue) == ["Chime", "Synth3", "Synth7", "Synth8"],
                     "all original synthesized Talkify sound sets are selectable")
    }

    private static func testStagedTranscript(_ suite: TestSuite) {
        let root = URL.temporaryDirectory.appending(path: "Talkify-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        do {
            let staged = try TalkifyStagedTranscript.stage(
                text: "A private transcript",
                source: URL(fileURLWithPath: "/source/meeting.m4a"),
                root: root
            )
            suite.expect(FileManager.default.fileExists(atPath: staged.url.path),
                         "a completed file transcript is staged as a real file for drag-out")
            suite.expect(
                (try? FileManager.default.attributesOfItem(atPath: staged.url.path)[.posixPermissions] as? NSNumber)?.intValue == 0o600,
                "a staged transcript is readable only by the current user"
            )
            staged.discard()
            suite.expect(!FileManager.default.fileExists(atPath: staged.url.path),
                         "discarding a transcript removes its private staging directory")
        } catch {
            suite.expect(false, "a transcript can be staged securely: \(error.localizedDescription)")
        }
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
