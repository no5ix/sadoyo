# 0025. Dictation opens and closes the island like every other presentation

## Status

Accepted

## Context

Talkify's dictation HUD is one presentation of the shared Notch surface
(ADR 0024), but its expand and collapse grew their own choreography. When
dictation began after the island had moved to another display, the expansion
was replayed as a forced reveal - a spring from the screen edge that excluded
the carried-motion path - and the new display's menu-bar room, measured a beat
after the move, landed mid-spring: the first dictation on that display jittered
while the second was clean. Collapse initially used the coordinated `.depart` interval:
the Metal-backed glow stayed mounted and was torn down exactly at the frame the
shape animation settled, hitching the collapse.

## Decisions

- Dictation's expansion after a display move is the island's standard opening:
  an animated presentation from the strip the relocated window settled at,
  carried by a mid-spring animated refresh and never restarted. No forced
  reveal remains on this path.
- Dictation's collapse uses the island's standard shape spring and retains
  the Talkify HUD subtree while the shape retracts. It does not run a separate
  content fade or arrival-blur animation during that spring. The Edge Glow
  timeline and shader passes pause while the subtree remains mounted; the
  surface resolves to its resting dimensions, and the last Talkify snapshot and
  Metal-backed visuals remain mounted until the host settles and a short
  post-settle compositing grace period passes. Only then is the subtree removed
  without another animated resize. The coordinated `.depart` interval belongs
  to the music strip alone.
- The shape animation running on the island owns the shape for its length. A
  neutral, unanimated refresh keeps its size and geometry and lets the
  spring's own settle apply them; a request that animates, a request that asks
  the island to leave, and a content transition are never swallowed.
- The island gives up the dictation display only after the closing spring has
  settled, and returns to its display of record through the ordinary
  ordered-out relocation.

## Consequences

Dictation animation quality is now the shared island animation quality: one
spring, one carried-motion path, and one yield rule for every presentation.
The glow HUD remains alive through the retract spring, avoiding Metal resource
teardown during animation; its final removal happens after the host settles.
The yield rule protects every expansion, not only reveals.

## Related code

- `Sources/Vorssaint/Services/Notch/NotchService.swift`:
  `acquireTalkifyPresentation`, `releaseTalkifyPresentation`,
  `finishTalkifyRelocationRevealIfNeeded`.
- `Sources/Vorssaint/Services/Notch/NotchRevealOwnership.swift` and
  `NotchWindowHost.present`.
- `Tests/NotchRevealOwnershipTests.swift`.
