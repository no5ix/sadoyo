# 0027. Dictation runs its services on the island's animation completion

## Status

Accepted, with its closing paragraph superseded by ADR 0028.

The opening rules, the completion-not-duration rule, and the session keying
stand. Dictation's main-thread restoration - the ducked output volume's
restoration and its end sound - now rides the closing spring's completion
under ADR 0028, as the microphone's start rides the opening's.

## Context

ADR 0025 made dictation's expansion and collapse the island's standard
presentation, and ADR 0024 made NotchService the sole owner of the surface.
The animation stayed smooth for a hover and intermittent for dictation, and
the reason is what the animation shares with the feature.

The island's shape animation is a `CAKeyframeAnimation` on the silhouette
path, installed by `NotchWindowHost.present` and run by the render server
(`NotchMotion` supplies its frames). Anything that takes main-thread layout
or GPU work in those same frames shows against it. Dictation put all of that
work inside its own opening:

- the microphone engine, the SpeechAnalyzer, and the level taps started in
  the same turn as the reveal request;
- every phase and transcript update asked for an *animated* refresh, which
  retargets a spring already running (the yield rule of ADR 0025 protects an
  unanimated refresh, not an animated one);
- the Edge Glow runs a Metal `layerEffect` and two blurs on a 30 fps
  `TimelineView` inside the animating surface;
- on the close, the HUD left the view tree at the collapse's start, so the
  strip's content was laid in and the glow's shader layer was destroyed on
  frames of the closing spring.

The hover path costs none of this: a hover opens a page whose layout was
measured before the request, publishes nothing during the spring, and closes
with the content arriving as the shape settles.

## Decisions

- One lifecycle, asked for and completed by the presentation system.
  `TalkifyPresentationLifecycle` records `expanding / expanded / collapsing`
  for the session that holds the surface; the island animates, Talkify asks.
- **Opening.** `acquireTalkifyPresentation` asks for the island's standard
  reveal - the request a hover makes - and starts nothing else. No
  microphone, no analyzer, no level tap, no transcript layout, no shader.
- **Completion, not a duration.** Dictation starts from
  `whenTalkifyPresentationSettled`, which rides `NotchWindowHost.whenSettled`:
  the completion of the shape animation that is already installed. There is
  no `asyncAfter`, no assumed spring length, and no polling. A presentation
  that is already open runs the completion at once; a reveal deferred behind
  a display move is armed by `finishTalkifyRelocationRevealIfNeeded`, once
  that spring is installed - the window server's own frame commit is the one
  documented framework wait, and it carries no duration.
- **Closing.** Dictation stops its own work first (capture, level taps, live
  translation, and the ducked output volume's restoration), then asks for the
  island's collapse. The content transition is `.depart`: the HUD stays
  mounted, the shape closes to the resting strip's size, and the glass closes
  with the strip. The glow keeps the Metal layer it compiled and its timeline
  pauses, so the closing spring runs alone. The HUD leaves, and the strip's
  content arrives with the standard `.dismiss`, when that spring settles.
- **A running spring is never retargeted by content.** `updateTalkifyPresentation`
  refreshes unanimated while a shape animation runs, applying ADR 0025's
  ownership rule from the requester's side. A departing session's HUD is not
  updated at all.
- **Sessions are keyed everywhere.** The island, the lifecycle, and the
  controller compare the session identifier at every completion. A stop
  during an opening starts no microphone; a completion of a departing session
  removes no newer HUD; a new session may take the surface from one already
  leaving.
- Teardown paths (feature disabled, application terminating) leave the
  surface at once, with no completion owed.

## Consequences

Talkify's smoothness is the island's smoothness, with one implementation of
the shape, one completion mechanism, and one yield rule. The microphone and
the analyzer begin a spring's length after the gesture; that delay is bought
deliberately with frames that no longer compete with them. The glow's pixels
end with the HUD, at the settle, and not on a frame of the animation.

The dictation HUD's surface is measured when its snapshot is set; a first
transcript line that grows the surface mid-opening keeps its measured size and
lands on the spring's settle, as ADR 0025 requires.

Reduce Motion and a missing window take the same calls: the host settles them
immediately, so the completion runs in that turn and no state is left behind.

## Related code

- `Sources/Vorssaint/Services/Notch/NotchService.swift`:
  `acquireTalkifyPresentation`, `whenTalkifyPresentationSettled`,
  `beginTalkifyDeparture`, `finishTalkifyDeparture`,
  `retireTalkifyPresentation`, `releaseTalkifyPresentation`,
  `updateTalkifyPresentation`, `finishTalkifyRelocationRevealIfNeeded`,
  `surfaceSize`, `usesGlassSurface`.
- `Sources/Vorssaint/Services/Notch/NotchWindowHost.swift`: `present`,
  `whenSettled`, `isAnimatingShape`, and the `.depart` content transition.
- `Sources/Vorssaint/Services/Notch/NotchRevealOwnership.swift`.
- `Sources/Vorssaint/Services/Talkify/TalkifyPresentationLifecycle.swift`,
  `TalkifyDirectDictationController.swift` (`beginRecognitionWhenExpanded`,
  `releasePresentation`, `stopDictationProcessing`),
  `TalkifySpeechRecognitionService.swift` (`stopCapture`),
  `TalkifyNotchEdgeGlowOverlay.swift` (`isDeparting`),
  `TalkifyNotchPresentation.swift`, `UI/Notch/NotchView.swift`.
- Tests: `Tests/TalkifyPresentationLifecycleTests.swift`,
  `Tests/TalkifyNotchPresentationContractTests.swift`,
  `Tests/NotchRevealOwnershipTests.swift`, `Tests/NotchHoverTests.swift`.

## Supersedes

Part of ADR 0025: dictation's collapse is a coordinated departure that keeps
the HUD mounted (its opening rule, the relocation rule, and the shape
ownership rule stand). The coordinated `.depart` interval is no longer the
music strip's alone.
