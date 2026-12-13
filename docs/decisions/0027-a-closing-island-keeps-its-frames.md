# 0027. A closing island keeps its frames

## Status

Accepted

## Context

ADR 0025 made dictation open and close with the island's own springs. Stopping
a dictation was still intermittently jittery, with the live transcript
translation on or off. The island's silhouette is animated by Core Animation on
the render server while the island's material - the glass behind the island -
follows it through a display link on the main thread, and a dictation's HUD is
the widest surface the island ever draws. Four things landed inside the first
frames of a closing dictation's spring:

- The strip's menu-bar room is answered when its accessibility read finishes.
  Pasting the dictated text hands the menu bar to the app that received it, so
  that read finishes right around the collapse. The reading asked for an
  animated refresh, which starts a second spring from the size on screen and
  restarts the collapse halfway down.
- A shape animation installed without a begin time reports a begin time of 0,
  which the retargeting code reads as a motion that never reached the screen.
  The retarget is refused, and a second spring starts from the size on screen.
- The start of a presentation read the lid state, opened sound files, ran a
  CoreAudio device round trip, and scanned a fixed two-second spring, all on
  the main thread.
- The display-link tick asked for the material a full frame into the future, so
  a dropped tick moved the glass by twice a frame.

## Decisions

1. **A measured room waits for the spring that owns the shape.** The strip's
   menu-bar room is a measurement, not a request: it reports where the closed
   strip fits once the menu bar has settled. While a shape animation is drawing
   the shape, the reading is handed to the host's settle queue and lands when
   the shape has settled into it. Mid-spring the reading stays neutral, so the
   spring already running is the one that moves.
2. **The deferral belongs to the measurement alone.** A notice placed while the
   island is moving, a file leaving a drag the island was drawing, and a
   surface the strip is not are requests. They land under the island's own
   rules, at once; a swallowed request leaves the island in a state nobody
   asked for.
3. **A shape animation is stamped with the moment it reaches the screen.** A
   motion already on screen keeps that moment, a floating control's withdrawal
   begins once the control has left, and every other motion is stamped with the
   moment it is installed. A retarget arriving inside a running spring can then
   read the motion and carry on at the island's speed.
4. **A retarget extends the motion it interrupts.** The frames the animation
   draws and the timeline the canvas stores for them are the same motion, so
   the next retarget reads its speeds from the motion being drawn, not from the
   one that was cut short.
5. **The closing frames read no files and wait on no driver.** Dictation sounds
   are opened once and kept, and are rewound by `currentTime` for the next
   play; they are warmed when dictation is armed. CoreAudio volume work runs on
   a serial driver queue, and termination restores the volume synchronously and
   refuses a duck that is still queued.
6. **The material leads the shape by one frame at most,** and the display link
   is asked for the frame it is drawing, not the one after it, so a dropped
   tick does not move the glass by twice a frame.
7. **A motion scan stops when the motion has stopped.** The settle scan and the
   frame sampler stop once every leg is past its swing, instead of walking a
   fixed two seconds at 1/240 s.

## Consequences

- A strip that gains a menu bar's worth of room while the island is closing
  takes that room as the closing spring settles, not as a second move.
- A retarget that reverses a motion still starts again from the size on screen,
  as an interrupted island always has; the carry is only for a target that
  moves on the way the shape was going.
- The settle queue is a second place a measured size lands. A refresh that
  changes the shape, the content transition, the reveal, or the quick-access
  configuration is never deferred, and keeps its documented "lands immediately"
  behavior.
- The glass is a per-frame main-thread follower of the shape by design: the
  canvas advances it from a display link while the silhouette moves on the
  render server, because the material cannot be a Core Animation layer of a
  window whose shape is a mask. Reducing what runs on that thread is what
  these rules buy; the architecture is unchanged.
- Verification: `NotchRevealOwnershipTests`, `NotchMotionCollapseTests`,
  `TalkifySoundFeedbackTests`, `TalkifyAudioDuckingTests`, and the
  `--notch-presentation-test` probe check
  `checkClosingIslandKeepsItsMotion`, which drives a real host through a
  collapse retargeted mid-spring.
