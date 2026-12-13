# 0026. The live draft's words follow the island's width

## Status

Accepted

## Context

Talkify draws its live draft, and its translation line, inside a surface of its
own: a fixed width, 24-point words, and a window of eight words. SADOYO hosts
those rows in the shared island (ADR 0024), whose width grows with the HUD
scale, doubles for the live phase, and doubles again while live translation is
on. Six fixes widened the rows' frames and the gradient that tints them, and
the draft stayed the same width: the island grew, the eight words did not, and
the doubled HUD drew a wide strip of empty black around the same short line.

## Decisions

- The number of words a live row draws is a measured budget, not a fixed count.
  `TalkifyLiveDraftFitting` walks the newest words backwards and keeps every
  word whose width, measured in the font the row draws in, still fits the row.
- The row's width is the island's live width (`TalkifyHUDView`'s
  `surfaceWidth`, less the housing insets) - the same width the doubled HUD
  window is sized with. A row never derives its width from its own text.
- Talkify's eight words remain the window when no width is known: the Settings
  preview draws the HUD with `surfaceWidth == 0` and keeps its intrinsic size.
- The newest word is always drawn, and the budget is capped, so an extreme
  width cannot make one row render a page. The existing line layout clips the
  oldest words at the leading edge, so a surface narrower than the budget
  evicts words rather than compressing them.
- Token identity stays the absolute word index, so a changing budget animates
  words in and out the way an advancing draft already does.
- The fitting and the draft window stay free of SwiftUI so the budget is
  testable against real measured widths (`talkify` suite).

## Consequences

A wider island shows more of the draft, in both the transcript and the
translation row, instead of showing the same words in a wider frame. Word
measurement rides on every draft refresh, bounded by the cap. Visual proof that
a doubled HUD fills its rows needs the built app on a real display; the suite
proves the budget, not the rendered island.
