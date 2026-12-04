# 0015. A drag that begins on the island's capture controls belongs to the region under them

- Status: accepted
- Date: 2026-12-05
- Context: Decision 0010 keeps the island in the picture while it offers capture
  controls, and its window is raised above the selection surface so the controls
  answer the pointer. The click-through rule (`updateCaptureControlsClickThrough`)
  lets a click fall through to the surface everywhere except over the visible
  controls, so a region can be dragged beside and under the island. The controls
  sit over the screen's edge — the compact camera at the notch, the lowered
  capsule on a display with no notch — and the area a person wants to capture is
  often under them. A press that begins on the controls is caught by the island's
  window, so AppKit sends the rest of that gesture to the island too: the surface
  never sees the press, the region never begins, and the controls never collapse,
  because the collapse rides on the surface's own selection-progress callback
  (decision 0011's row and the controls' compact form both depend on it). A press
  on the controls is also how a control is chosen, so the two cannot both own the
  press.
- Decision: A press on the capture controls that travels is the region under
  them, and the island hands that gesture to the surface.
  - The distance that separates the two is the one the surface already calls a
    click (`ScreenshotSupport.clickDragThreshold`), so a press means the same
    thing on the controls and on the surface beneath them. A press that stays
    inside it is the control's own: tool tiles, the collapse chevron, the close
    button, the recording toggles and the repeat key all keep working, including
    under a pointer that wobbles.
  - The island reads the presses of its own window (`installCaptureControlsClickThrough`,
    `forwardCaptureControlsDrag`) and asks the surface for the region **from the
    press**, not from the pointer's present position, so the rectangle is the one
    the person began. The steps are one pure state machine
    (`ScreenshotSupport.CaptureControlsDrag`) the island reads.
  - The surface owns the region. Its pointer handlers and a handed-over drag share
    one state machine (`ScreenshotOverlayView.beginDrag`, `drag`, `endDrag`), so
    the guide, the loupe, the square and from-centre modifiers, the clamping and
    the confirmations of a drag cannot drift apart between the window that caught
    the press and the surface that draws the region.
  - The bridge is the options object the island and the surface already share
    (`ScreenCaptureSelectionOptions.onCaptureControlsDragStart`,
    `...DragMove`, `...DragEnd`). The start answers whether a surface took the
    region: with none, the press stays the controls' own and the island keeps
    reading no events. Once the surface has it, the island gives the events up
    (its monitor returns nil) so the controls do not act on a gesture that has
    become a region, and both sides let go of the bridge when the controls close
    and when the capture session finishes.
  - The controls collapse through the surface's existing selection-progress
    callback (`setCaptureSelectionInProgress`), the same path a drag begun on the
    surface takes. No second collapse rule is added.
  - The handed-over region belongs to the display the press is on
    (`panel(containing:)`), never to whichever panel is first, and a release off
    that display ends the region where the drag last reached it.
- Consequences: A region can be drawn under the island's controls on every
  display, on a notch and on a lowered capsule, and the controls get out of the
  way by themselves. The island's pointer monitors now read button presses as
  well as moves, bounded to the session whose controls are up. A drag started on
  a control is deliberately not the control's gesture; a control is reached by a
  click. The forwarding cannot be exercised by a unit test alone — the island's
  own monitor, window and gesture need the built app — so what is contracted here
  is the shared decision, the shared drag state machine and the wiring
  (`Tests/ScreenshotCaptureControlsDragTests.swift`, the capture-controls block of
  `Tests/NotchCaptureControlsTests.swift`), and a real drag on a real display is
  verified with the Release app.
- Related code: `Sources/Vorssaint/Services/QuickTools/ScreenshotSupport.swift`,
  `Sources/Vorssaint/Services/Notch/NotchService.swift`,
  `Sources/Vorssaint/Services/QuickTools/ScreenshotSelectionController.swift`,
  `Sources/Vorssaint/Services/QuickTools/ScreenCaptureService.swift`.
- Related decisions: 0010 (the island that shows capture controls is in the
  picture), 0011 (the capture preview's row and the controls' compact form).
