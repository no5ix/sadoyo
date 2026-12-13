# 0027. A closing island keeps its frames

## Status

Accepted

## Context

ADR 0025 made dictation open and close with the island's own springs. Stopping
a dictation was intermittently jittery, with the live transcript translation on
or off, and opening a dictation was jittery in a plainer way: the island
reached a size, moved again, and settled. The island's silhouette is animated
by Core Animation on the render server while the island's material - the glass
behind the island - follows it through a display link on the main thread, and a
dictation's HUD is the widest surface the island ever draws. Four things landed
inside the frames of a dictation's spring:

- The strip's menu-bar room is answered when its accessibility read finishes.
  Pasting the dictated text hands the menu bar to the app that received it, and
  opening a dictation changes which app owns the menu bar, so that read
  finishes in the middle of a dictation's opening or closing spring.
- A shape animation installed without a begin time reports a begin time of 0,
  which the retargeting code reads as a motion that never reached the screen.
  The retarget is refused, and a second spring starts from the size on screen.
- The start of a presentation read the lid state, opened sound files, ran a
  CoreAudio device round trip, and scanned a fixed two-second spring, all on
  the main thread.
- The display-link tick asked for the material a full frame into the future, so
  a dropped tick moved the glass by twice a frame.

An early answer - letting any neutral, unanimated refresh yield to a running
spring - was tried and rejected: it swallowed notices placed while the island
was moving and a file leaving a drag the island was drawing, and the
presentation probe caught it ("immediate presentation retained an animation").

## Decisions

1. **A measured room is left to the spring that owns the shape.** The strip's
   menu-bar room is a measurement, not a request: it reports where the closed
   strip fits once the menu bar has settled, and it arrives when its
   accessibility read finishes. The request that carries it is marked
   `measuring`, and while a shape animation is drawing the shape the host
   records its size and geometry and lets the running spring settle at them. No
   second spring is asked for, so the island moves once.
2. **The deferral belongs to the measurement alone.** A notice placed while the
   island is moving, a file leaving a drag the island was drawing, and a
   surface the strip is not are requests: they land under the island's own
   rules, as asked. The island's state must not be left in a shape nobody asked
   for because a refresh was swallowed.
3. **A shape animation is stamped with the moment it reaches the screen.** A
   motion already on screen keeps that moment, a floating control's withdrawal
   begins once the control has left, and every other motion is stamped with the
   moment it is installed. A retarget arriving inside a running spring can then
   read the motion and carry on at the island's speed.
4. **A retarget extends the motion it interrupts.** The frames the animation
   draws and the timeline the canvas keeps are the same motion, so the next
   retarget reads its speeds from the motion being drawn, not from the one that
   was cut short. A target that reverses a motion still starts again from the
   size on screen, as an interrupted island always has.
5. **A stamped motion keeps its first frame.** Its fill mode is `backwards`,
   so the shape on screen is the one the spring starts from while the stamped
   moment has not arrived.
6. **The closing frames read no files and wait on no driver.** Dictation sounds
   are opened once and kept, and are rewound by `currentTime` for the next
   play; they are warmed when dictation is armed. CoreAudio volume work runs on
   a serial driver queue, and termination drains that queue and restores the
   volume synchronously, refusing a duck that is still queued.
7. **The material leads the shape by one frame at most,** and the display link
   is asked for the frame it is preparing, so a dropped tick does not move the
   glass by twice a frame.
8. **A motion scan stops when the motion has stopped.** The settle scan and the
   frame sampler stop once every leg is past its swing, instead of walking a
   fixed two seconds at 1/240 s.

## Consequences

- A strip that gains a menu bar's worth of room while the island is opening or
  closing takes that room as the spring settles, not as a second move.
- A measured room at rest is a move of its own, as it always was: a strip
  gaining a menu bar's room animates to it, and a strip losing one settles
  into it.
- The stamped begin time makes the carried motion work; the `backwards` fill
  is what keeps a stamped motion's first frame on screen.
- The glass is a per-frame main-thread follower of the shape by design: the
  canvas advances it from a display link while the silhouette moves on the
  render server, because the material cannot be a Core Animation layer of a
  window whose shape is a mask. Reducing what runs on that thread is what these
  rules buy; the architecture is unchanged.
- Verification: `NotchRevealOwnershipTests`, `NotchMotionCollapseTests`,
  `TalkifySoundFeedbackTests`, `TalkifyAudioDuckingTests`, and the
  `--notch-presentation-test` probe checks
  `checkClosingIslandKeepsItsMotion` (a collapse retargeted mid-spring carries
  on, keeps moving, and settles at the new target) and
  `checkOpeningIslandShowsItsShapeAsItStarts` (an animated presentation shows
  the shape it started from, and settles at the one it was asked for).
