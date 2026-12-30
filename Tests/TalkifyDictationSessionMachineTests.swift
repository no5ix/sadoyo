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
        testEscapeFinishesWithoutDelivering(suite)
        testNeverAutoStops(suite)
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
            .beginRecognition,
        ], "an approved hold begins one listening session")

        let recordingStart = start.advanced(by: .milliseconds(20))
        suite.expect(machine.reduce(.recognitionStarted(now: recordingStart)).isEmpty,
                     "recognition startup enters recording without arming any timeout")
        suite.expect(machine.state == .recording(.held(startedAt: start)),
                     "recognition startup lands in the recording state")

        let release = machine.reduce(.triggerReleased(now: start.advanced(by: .milliseconds(520))))
        suite.expect(release.count == 3, "releasing a held trigger starts finalization")
        suite.expect(release.contains(.setEscapeCapture(false)), "finishing stops Escape capture")
        suite.expect(release.contains(.showFinalizing), "the HUD shows finalization")
        if case let .finishRecognition(duration, deliversText)? = release.last {
            suite.expectClose(duration, 0.5, "speaking duration excludes recognition startup")
            suite.expect(deliversText, "a released trigger delivers its transcript")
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
                         .isEmpty,
                     "recognition starts in the latched state with no timeout armed")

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
        suite.expect(started.isEmpty,
                     "a quick release during startup remains latched when recognition becomes ready")
        suite.expect(machine.state == .recording(.latched),
                     "the startup race does not lose the latch")
    }

    /// Escape ends the session like the stop gesture: the same finalize-and-
    /// close path, with the transcript discarded and nothing delivered.
    private static func testEscapeFinishesWithoutDelivering(_ suite: TestSuite) {
        let start = ContinuousClock().now
        var machine = TalkifyDictationSessionMachine()
        _ = machine.reduce(.triggerPressed(now: start))
        _ = machine.reduce(.beginApproved)
        _ = machine.reduce(.recognitionStarted(now: start.advanced(by: .milliseconds(300))))

        let effects = machine.reduce(.escapePressed(now: start.advanced(by: .seconds(4))))
        suite.expect(effects.contains(.showFinalizing),
                     "Escape finalizes through the stop gesture's path")
        if case let .finishRecognition(duration, deliversText)? = effects.last {
            suite.expect(!deliversText, "the Escape finish discards the transcript")
            suite.expectClose(duration, 3.7, "the Escape finish carries the speaking duration")
        } else {
            suite.expect(false, "Escape runs the finish recognition effect")
        }
        suite.expect(machine.state == .finishing, "Escape enters finalization")
        suite.expect(machine.reduce(.sessionEnded).contains(.notifyRecording(false)),
                     "the finished Escape session clears the recording state")
        suite.expect(machine.state == .idle, "the Escape session ends in idle")

        // Escape while recognition is starting queues the same finish.
        var starting = TalkifyDictationSessionMachine()
        _ = starting.reduce(.triggerPressed(now: start))
        _ = starting.reduce(.beginApproved)
        suite.expect(starting.reduce(.escapePressed(now: start.advanced(by: .milliseconds(10)))).isEmpty,
                     "Escape while starting queues the finish")
        let queued = starting.reduce(.recognitionStarted(now: start.advanced(by: .milliseconds(300))))
        suite.expect(queued.contains(.showFinalizing),
                     "the queued finish runs when recognition lands")
        if case let .finishRecognition(_, deliversText)? = queued.last {
            suite.expect(!deliversText, "the queued Escape finish discards the transcript")
        } else {
            suite.expect(false, "the queued finish carries the finish effect")
        }
        suite.expect(starting.state == .finishing, "the queued Escape lands in finalization")
    }

    /// The session must never end on its own: silence, transcript updates,
    /// and elapsed time keep a recording session alive. Only an explicit
    /// gesture, Escape, a rejection, or a hard failure ends it.
    private static func testNeverAutoStops(_ suite: TestSuite) {
        let start = ContinuousClock().now
        var machine = TalkifyDictationSessionMachine()
        _ = machine.reduce(.triggerPressed(now: start))
        _ = machine.reduce(.beginApproved)
        _ = machine.reduce(.recognitionStarted(now: start.advanced(by: .milliseconds(300))))

        suite.expect(machine.reduce(.updateReceived).contains(.showLiveText),
                     "a transcript update shows the live draft")
        suite.expect(machine.state == .recording(.held(startedAt: start)),
                     "a transcript update keeps the session recording")

        // Minutes of silence: the reducer keeps the session open.
        suite.expect(machine.reduce(.updateReceived).contains(.showLiveText),
                     "a further transcript keeps the live draft updating")
        suite.expect(machine.state == .recording(.held(startedAt: start)),
                     "a silent session stays recording for minutes")

        let release = machine.reduce(.triggerReleased(now: start.advanced(by: .seconds(300))))
        suite.expect(release.contains(.showFinalizing),
                     "the release after minutes of silence finalizes the session")
        suite.expect(machine.state == .finishing,
                     "the session ends only on the explicit release")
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
