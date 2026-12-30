# 0036. Direct Dictation never stops on its own

## Status

Accepted

## Date

2026-12-30

## Context

The integrated Talkify Direct Dictation carried a no-speech policy from the
upstream application: when recognition started, the controller armed a
15-second timer, and if no visible transcript had arrived when it fired, the
reducer cancelled the session - the island closed and the session was lost.
A user who starts dictation and pauses to think - the ordinary shape of
dictating a long sentence - was reported as dictation that "stops by
itself" without any stop shortcut. The maintainer's rule is that dictation
must never end on its own.

## Decisions

- Remove the no-speech timer and the `.noSpeechTimedOut` action from the
  session machine, and the timer task from the controller. The reducer now
  ends a session only on:
  - an explicit gesture: releasing a held trigger, toggling the menu trigger,
    or the quick-tap latch (`finish`);
  - Escape: the session runs the stop gesture's finalize-and-close path
    (`finish` with `deliversText: false`), and the transcript is discarded -
    no shaping, translation, history, insertion, or metrics;
  - feature disablement and app termination, which cancel recognition
    directly on the controller's shutdown paths;
  - a begin rejection at startup (`beginRejected`);
  - a hard recognition or microphone failure that leaves the session with no
    capturable audio (`recognitionFailed`).
- Silence keeps the session open indefinitely. Transcript updates no longer
  feed speech detection into the reducer: `.updateReceived` lost its
  `hasVisibleText` parameter and only drives the live draft.
- A recording session consumes its microphone and analyzer for as long as
  the user leaves it open; that cost is the user's explicit choice.

## Consequences

Dictation no longer disappears mid-thought, and the reducer gained no new
state: one action, two effects, and one tracked flag left the codebase.
An abandoned session now stays open (and keeps capture running) until the
user stops it - the accepted cost of the rule. The failure paths keep
ending sessions with a logged reason, because a session whose microphone
died cannot record.

## Related code

- `Sources/Vorssaint/Services/Talkify/DictationSessionMachine.swift`:
  `recognitionStarted`, `updateReceived`, `escapePressed`, `finish`, `reset`.
- `Sources/Vorssaint/Services/Talkify/TalkifyDirectDictationController.swift`:
  `execute`, `receive`, `finishRecognition(speakingDuration:deliversText:)`.
- Tests: `Tests/TalkifyDictationSessionMachineTests.swift`
  (`testNeverAutoStops`: silence and transcript updates keep the session
  recording; only the release ends it).

## Supersedes

The "no-speech timeout" scope item of ADR 0024.
