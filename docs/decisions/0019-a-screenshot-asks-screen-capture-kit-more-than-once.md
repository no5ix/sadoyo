# 0019. A screenshot asks ScreenCaptureKit more than once, and a desktop that
cannot be frozen is captured live

## Status

Accepted — 2026-12-09

## Context

The screenshot tool reads the desktop through ScreenCaptureKit. Every capture
starts from `SCShareableContent.excludingDesktopWindows(false,
onScreenWindowsOnly: true)` and ends in `SCScreenshotManager.captureImage`, and
both are answered by the window server. On a machine with the permission
granted, both refuse at times for reasons the app cannot influence: a display
being reconfigured, a display sleeping or waking, a Spaces animation, a capture
session winding down, a busy server. The engine used `try?` on every call, so
one refusal was a `nil`, and a `nil` was the
`The screen could not be captured` notice (`ScreenshotStrings.captureFailed`).
The person had no way to know that pressing the shortcut again would have
worked, and restarting the app looked like the fix because it cleared the state
the refusal came from.

The frozen-selection path made that worse. Opening the selection surface with
the freeze preference on took one frame per display, and:

- when no frame came back, the session ended as `.failed`;
- when a tool switch in the system capture chooser left any display without a
  frame, `applySource` ended the session as `.failed`.

So one display in an odd state, a second display that is offline in
`NSScreen.screens`, or one busy window server refused the whole screenshot,
including the selection that needs no frozen pixels at all.

## Decision

- `ScreenshotCaptureEngine.shareableContent()` is the single way the engine
  asks for shareable content. It retries, and its last attempt asks for
  displays only (`onScreenWindowsOnly: false`), which needs no window list:
  a display capture excludes the tool's own windows by id, and the shorter
  request is the one that gets through when the server is busy.
- `ScreenshotCaptureEngine.captureImage(filter:configuration:)` is the single
  way a one-shot image is asked for, and it retries once.
- A freeze frame is a convenience, not a precondition. When the frames for
  opening a selection session are incomplete, the session goes live
  (`freeze = false`) and every display gets a selection surface.
- The mid-session refresh keeps its stricter rule (see
  `ScreenshotSelectionController.applySource`): a display with no frame ends
  the session, because the surface that is already on screen cannot be
  rebuilt from the previous tool's pixels. This record does not soften that
  contract, which `Tests/ScreenshotSelectionRefreshTests.swift` states.

## Consequences

- Transient window-server refusals stop reaching the person as a failed
  screenshot. The cost is up to a few hundred milliseconds on a request that
  was going to fail, which is smaller than the retry a person performs by hand.
- A capture that genuinely cannot be taken still reports `captureFailed`, after
  the attempts. A permission that is absent is not retried into existence, and
  this record does not change the Screen Recording permission flow
  ([PERMISSIONS](../PERMISSIONS.md)).
- A freeze that cannot be taken silently becomes a live selection. The desktop
  can move under the person, which is what the live mode has always allowed;
  the alternative was no screenshot.
- Not verified on a desktop: the refusals this defends against cannot be
  provoked on demand, so the retry ladder is argued from the API's behavior,
  not from a captured reproduction.

## Related code

- `Sources/Vorssaint/Services/QuickTools/ScreenshotCaptureEngine.swift`
- `Sources/Vorssaint/Services/QuickTools/ScreenshotSelectionController.swift`
  (`begin`, `applySource`)
- `Sources/Vorssaint/Services/QuickTools/ScreenshotService.swift`
  (`beginFullScreenCapture`, `captureScrolling`)
- `Tests/ScreenshotSelectionRefreshTests.swift` (the refresh contract kept)
