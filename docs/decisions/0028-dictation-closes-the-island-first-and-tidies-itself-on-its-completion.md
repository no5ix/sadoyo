# 0028. Dictation closes the island first and tidies itself on its completion

## Status

Accepted

## Context

ADR 0027 moved dictation's opening work onto the reveal's completion, and the
opening has been smooth since: the spring's frames are the island's own, and
the content is inert, measured, and quiet. The close kept the reverse order.
Ending a session restored the ducked output volume - a synchronous CoreAudio
write - and loaded and played its end sound on the main thread, in the same
turn that asked the island to collapse. That turn already republished the
departing HUD, forced its layout at the strip's resting width (measuring the
whole live draft word by word and re-laying the glow at a size it never
shows), resized the window, and flushed the transaction - all immediately
before the first frames of the closing spring, which is shorter and
bounce-free (`NotchMotion.shrinkingWidth` 0.30 s, `shrinkingHeight` 0.26 s)
while the opening it is compared to runs 0.44 s with a swing.

The shape animation itself is a `CAKeyframeAnimation` on the render server,
so the damage concentrates at the spring's start, and the work is
conditional: the ducker only runs when other audio was ducked, the sound
only when sounds are enabled, the draft's cost scales with the transcript,
and the focused-target's accessibility query is as slow as the target app
lets it be. That is why the collapse hitched "sometimes" and the opening was
always smooth.

## Decisions

- **The close is asked for first.** Stopping what feeds the surface -
  capture, the analyzer, the levels, live translation - keeps ADR 0027's
  order, off the main actor where it is expensive. Everything that was
  restored inline is not part of the request.
- **The session's main-thread tidying rides the closing spring's
  completion.** The ducked volume's restoration and the session's end sound
  are asked of `whenTalkifyPresentationClosed`, the close's twin of
  `whenTalkifyPresentationSettled`: the island's own report, not a timer.
  The text's insertion keeps its timing - the payload lands before the
  collapse is asked for - because a deferred paste would land its text a
  third of a second late; that product boundary stands.
- **No path keeps a session's work.** A release with no spring to settle -
  the feature disabled, the application terminating, a missing window, a
  surface that never opened - pays the work in that turn, and so does a new
  session taking the surface from a departing one, before it can duck the
  output again. Teardown pays everything owed. The volume is never left
  ducked, and nothing is deferred past its island.
- **The departing HUD keeps the width it was measured at.** The shape
  springs to the strip; the content lays out at the size it opened with,
  fading, its layout already measured. The closing spring runs no draft
  re-fit and no glow re-layout. This is ADR 0025's measured-opening rule
  read from the close: measure before the spring, not during it.
- **The departing publish rides the animation-disabling transaction**, as
  the opening's mutation does: the install turn is one SwiftUI pass, and no
  publish retargets the spring it installs.
- **The insertion's synchronous focus query carries the paste path's
  messaging timeout** (0.35 s), so an unresponsive accessibility client
  cannot stall the app in the turn that asks for the close.

## Consequences

The collapse is as quiet as the opening: the request turn installs the
spring over content that is mounted, measured, and fading, and the session's
restoration - the volume write, the sound load - lands on the settle, the
same turn the strip's content arrives. The end sound now plays as the island
settles rather than at the gesture, an audible change made deliberately and
shared with every deferred service. Sessions that stop during the opening
still reverse the spring by ADR 0027's lifecycle; that reversal is motion
design, not main-thread contention, and is untouched.

## Related code

- `Sources/Vorssaint/Services/Notch/NotchService.swift`:
  `beginTalkifyDeparture`, `finishTalkifyDeparture`,
  `releaseTalkifyPresentation`, `acquireTalkifyPresentation`,
  `whenTalkifyPresentationClosed`, `talkifyHUDLayoutWidth`,
  `talkifyDepartureActions`, `talkifyDepartureSurfaceWidth`,
  `tearDownPresentation`.
- `Sources/Vorssaint/Services/Talkify/TalkifyDirectDictationController.swift`:
  `endSession`, `releasePresentation`, `clearSession`,
  `stopDictationProcessing`.
- `Sources/Vorssaint/UI/Notch/NotchView.swift`: the HUD's
  `surfaceWidth:` argument.
- `Sources/Vorssaint/Services/Talkify/TalkifyTextInsertionService.swift`:
  `isStillFocused`.
- Tests: `Tests/TalkifyNotchPresentationContractTests.swift`
  (post-close services at the settle, at once for a springless release,
  paid at a takeover; the departing HUD's frozen width),
  `Tests/TalkifyPresentationLifecycleTests.swift`.

## Supersedes

Part of ADR 0027: its closing paragraph ordered the session to restore its
ducked volume and play its end sound before asking for the collapse. The
capture stop keeps that order; the main-thread restoration moves to the
closing spring's completion. ADR 0027's opening rules, its completion-not-
duration rule, and its session keying stand.
