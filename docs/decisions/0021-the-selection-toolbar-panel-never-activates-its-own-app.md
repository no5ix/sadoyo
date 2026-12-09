# 0021. The selection toolbar's panel never activates its own app

## Status

Accepted — 2026-12-09

## Context

The floating text-selection toolbar opens over a selection the person made in
another application. Its first panel was an ordinary key-capable borderless
`NSPanel`, so clicking a button activated Sadoyo. WebKit-class views (Safari,
Electron/Chromium builds, in-app web views) drop their selection when their
app deactivates: by the time the toolbar's read ran, the selection the person
pointed at was gone. Both readers showed the same failure: `AXSelectedText`
came back empty, and the synthetic Cmd+C probe copied nothing, because there
was nothing selected any more. The toolbar appeared to "sometimes not copy",
and it did so exactly in the apps that clear selection on deactivation.

The Radial Menu already solved this shape of problem in this codebase: its
wheel is an `OverlayPanel` with `.nonactivatingPanel`, key-capable for its own
controls, and its items act while the app under the wheel keeps focus.

## Decision

`FloatingActionPanel` is an `OverlayPanel` with
`styleMask: [.borderless, .nonactivatingPanel]`, `acceptsMouseMovedEvents`,
and `.transient` collection behavior, mirroring the Radial Menu's
`KeyableWheelPanel`. Clicking any toolbar button must not activate Sadoyo;
the frontmost app stays the app that owns the selection.

Consequences for the capture path in the same file:

- The AX-first read (`capturedTextViaAccessibility`) sees a selection that
  still exists.
- The synthetic Cmd+C probe normally lands on an app that is still frontmost;
  it is posted to the owning pid (`postToPid`) so the remaining cases (a click
  elsewhere, cooperative activation) cannot route the keystroke to the wrong
  app.
- `captureSelection`'s activation of a non-frontmost origin app is a recovery
  path, not the normal path.

## Consequences

- Cut also keeps working in selection-clearing apps: the selection survives
  the button click, so the Cmd+X lands on live text.
- The panel cannot host keyboard-first UI in the way an activated window can;
  hover, expansion, and clicks are the interaction, as today.
- No automated test covers this: selection survival is a WebKit behavior in a
  live app. Verifying it means the built app in Safari, per the testing guide.

## Related code

- `Sources/Vorssaint/Services/SelectionToolbar/SelectionToolbarService.swift`
  (`FloatingActionPanel`, `showToolbar`, `captureSelection`,
  `capturedTextViaAccessibility`)
- `Sources/Vorssaint/UI/OverlayPanel.swift`
- `Sources/Vorssaint/Services/RadialMenu/RadialMenuService.swift`
  (`KeyableWheelPanel`, `ensurePanel`)
- [0020](0020-the-selection-toolbars-copy-and-cut-are-ordinary-clipboard-writes.md)
