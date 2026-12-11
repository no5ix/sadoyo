# 0022. A synthetic paste waits for the panel to let go of the keyboard

## Status

Accepted — 2026-12-10. The handoff gate stands. The delivery it gates — a Cmd+V
at the HID event tap, routed by keyboard focus — was the Safari miss's remaining
half, and [0023](0023-a-panel-paste-is-delivered-to-the-application-not-to-the-keyboard-focus.md)
replaced it with a paste addressed to the target application; `settleDelay` is
0.12 s there, not 0.18 s.

## Context

The clipboard history panel is an `NSPanel` with `.nonactivatingPanel` in an
accessory (`LSUIElement`) app, and `showPanel` calls `panel.makeKey()`. The
panel can therefore hold the key window while the application behind it stays
the frontmost application in `NSWorkspace`'s eyes. Every paste out of the panel
is a synthetic Cmd+V posted at the HID event tap
(`postPasteShortcut`), and the window server routes that keystroke to whoever
holds keyboard focus.

The paste path posted the keystroke on a fixed 0.2 s timer started when it
asked the target to activate. `closePanel` orders the window out 0.14 s later,
so the keystroke was scheduled about 60 ms after the panel left the screen: a
race, not a handoff. A Cocoa text field usually absorbs that. Safari's WebKit
content adopts keyboard focus more slowly and needs its window key again
before the keystroke means anything, so the paste did nothing at all. The
payload was already on the pasteboard, so the entry was copied and never
typed, which is what "sometimes it will not paste in Safari" looks like from
the keyboard.

[0021](0021-the-selection-toolbar-panel-never-activates-its-own-app.md) is the
same shape of problem on the copy side: a Sadoyo panel taking focus, and the
WebKit app behind it losing what the person had selected.

## Decision

The keystroke is gated on the handoff, not on a timer.
`SuxClipboardPasteHandoff` states the rule as data, next to the other clipboard
paste rules in `SuxClipboardHistoryModel.swift`:

- the panel must no longer be visible and no longer key;
- the target must be frontmost, by `NSWorkspace.shared.frontmostApplication`
  pid, or `NSRunningApplication.isActive`, which is the test that holds when an
  accessory app's panel holds the key window;
- both true: post after `settleDelay` (0.18 s), the target's own beat;
- not both: re-check every `pollInterval` (0.05 s);
- past `timeout` (1.2 s): post anyway.

`SuxClipboardHistoryService.pasteToTarget(_:generation:_:)` drives that rule,
and every paste path goes through it: the combined text batch, the multi-step
batch (`pasteStep` index 0), and Paste Path. Each is guarded by
`pasteGeneration`, so a superseded paste stops. `showPanel` bumps
`pasteGeneration`: a handoff whose keystroke has not been posted is voided when
the panel opens, so a late Cmd+V cannot type a `v` into the search box.

## Consequences

- A paste can arrive later than before, up to the timeout plus the settle, and
  in the normal path only by the panel's own close animation. Reliability is
  bought from latency, and the panel has no progress affordance for the wait.
- The timeout keeps the failure bounded: the keystroke is always posted, so the
  panel never leaves the pasteboard rewritten with nothing typed.
- The delay numbers live in one rule instead of three inline `asyncAfter`
  literals, so the next change to the handoff is one edit with a name.
- `SuxClipboardPasteHandoff.step` is pure and can be tested without a window.
  The timing and the Safari case cannot: they are a focus handoff in a live
  app, verified with the built app and real Safari per the testing guide. As of
  this record the change has a compile check only; no Release-app Safari run has
  been performed.

## Related code

- `Sources/Vorssaint/Services/Clipboard/SuxClipboardHistoryModel.swift`
  (`SuxClipboardPasteHandoff`, `SuxClipboardHistoryPastePlan`)
- `Sources/Vorssaint/Services/Clipboard/SuxClipboardHistoryService.swift`
  (`pasteToTarget`, `pasteHandoffStep`, `paste`, `pasteStep`, `pastePath`,
  `postPasteShortcut`, `closePanel`, `showPanel`)
- `Sources/Vorssaint/UI/Clipboard/SuxClipboardHistoryCardView.swift`
- [0018](0018-the-legacy-clipboard-history-panel-is-native.md),
  [0021](0021-the-selection-toolbar-panel-never-activates-its-own-app.md)
