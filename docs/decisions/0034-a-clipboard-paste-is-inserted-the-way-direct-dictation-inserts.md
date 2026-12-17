# 0034. A clipboard paste is inserted the way Direct Dictation inserts

## Status

Accepted — 2026-12-17. Supersedes the activation rule of
[0023](0023-a-panel-paste-is-delivered-to-the-application-not-to-the-keyboard-focus.md);
its addressed delivery and its handoff gate stay.

## Context

With two Safari windows open, picking one card or a batch in the clipboard
history panel pasted the payload and raised both Safari windows. The island and
menu-bar clipboard panels did the same. Direct Dictation's "Insert into the app"
does not: the dictated text lands in the window holding the insertion point and
the target's other windows stay where they were.

The paste paths activated the application they were pasting into.
`SuxClipboardHistoryService.activatePasteTarget` asked the target forward three
ways (`activate(from:)`, `activate(options:)`, and the Accessibility
`kAXFrontmostAttribute` write) and `ClipboardHistoryService.pasteIntoPreviousApp`
called `app.activate(options:)`. Bringing an application forward is a
window-level operation: AppKit and Accessibility order that application's windows
forward, so a two-window Safari was raised as a side effect of a paste. The quick
panel also posted its Cmd+V at the unaddressed `.cghidEventTap`.

The panel never needed the activation. Sadoyo is an accessory app (`LSUIElement`,
`NSApp.setActivationPolicy(.accessory)`) and the history panel is a
`.nonactivatingPanel` at `.floating` level, so the target stays the frontmost
application while the panel is open. 0023 had already made the delivery addressed
— the target's own Paste command, then a Cmd+V posted to its pid — so the
activation was a leftover of the keystroke-at-the-event-tap design that 0022 and
0023 replaced, and it cost window stability.

## Decision

One insertion route, the one Direct Dictation already ran.
`ClipboardPasteCommand.deliver(to:)` (main actor,
`Sources/Vorssaint/Services/Clipboard/ClipboardPasteCommand.swift`) presses the
target's own enabled plain-Cmd+V menu item over Accessibility and, when there is
nothing to press, posts Cmd+V to the target's pid. It never activates the target,
so no window of the target is ordered forward by a paste.

- `TalkifyTextInsertionService.postPasteShortcut` delegates to it. It already
  pressed the menu item and fell back to the pid keystroke; the body moved so
  both surfaces run the same code and the dictation insert is unchanged.
- `SuxClipboardHistoryService.deliverPaste` calls it. `activatePasteTarget` and
  the service's own `postPasteShortcut(to:)`, with its unaddressed event-tap
  branch, are gone, and the three sites that activated the target — the card and
  batch paste, the batch text paste, and the file-path paste — no longer do.
- `ClipboardHistoryService.pasteIntoPreviousApp` (the island and menu-bar quick
  panel) no longer calls `app.activate(options:)`, and its
  `postPasteShortcut(to:)` delivers through the shared route instead of posting
  at the event tap.

What stays is the clipboard's own behavior, not the dictation's: the payload
writes, the batch pacing in `pasteStep`, the `SuxClipboardPasteHandoff` gate that
keeps the panel off the screen before a delivery, the Accessibility permission
flow, and the rule that a pasted payload stays on the pasteboard and a batch ends
on the newest entry. Direct Dictation's snapshot-and-restore of the user's
clipboard is deliberately not adopted: a history entry is meant to stay available
for a second paste.

## Consequences

- A clipboard paste no longer raises the target's windows. With two Safari
  windows open, the payload lands in the window holding the insertion point and
  the other window is untouched.
- A paste aimed at an application the person has left is no longer answered by
  dragging that application forward: the gate's target-frontmost condition is
  false, the gate waits out its 1.2 s, and the addressed delivery runs anyway,
  so the remembered target receives the payload through its own event queue
  without anything on screen being raised.
- The route is shared, so a clipboard paste and a dictation insert can no longer
  drift apart, and the unaddressed event-tap keystroke is out of the clipboard
  paths.
- The quick-panel paste tests now expect `["paste"]` and `["prompt", "beep"]`
  where they used to expect the `activate` steps, and
  `SuxClipboardHistoryPanelTests.pasteHandoff` records the gate with no
  activation in front of it.
- Not verified here: no Release-app Safari run with two windows, no multi-monitor,
  Spaces, or full-screen Safari check, and no Chrome, Electron, terminal, or
  Finder target. Those need the built app on a real desktop; the gate rule is
  pure and now tested.

## Related code

- `Sources/Vorssaint/Services/Clipboard/ClipboardPasteCommand.swift` (`deliver`,
  `postAddressedPaste`, `press`)
- `Sources/Vorssaint/Services/Clipboard/SuxClipboardHistoryService.swift`
  (`deliverPaste`, `paste`, `pasteStep`, `pastePath`, `pasteToTarget`)
- `Sources/Vorssaint/Services/Clipboard/SuxClipboardHistoryModel.swift`
  (`SuxClipboardPasteHandoff`)
- `Sources/Vorssaint/Services/Clipboard/ClipboardHistoryService.swift`
  (`pasteIntoPreviousApp`, `postPasteShortcut(to:)`)
- `Sources/Vorssaint/Services/Talkify/TalkifyTextInsertionService.swift`
  (`postPasteShortcut`, `pasteAndRestoreClipboard`)
- `Tests/SuxClipboardHistoryPanelTests.swift` (`pasteHandoff`),
  `Tests/ClipboardFeatureTests.swift` (quick paste host)
- [0021](0021-the-selection-toolbar-panel-never-activates-its-own-app.md),
  [0022](0022-a-synthetic-paste-waits-for-the-panel-to-let-go-of-the-keyboard.md),
  [0023](0023-a-panel-paste-is-delivered-to-the-application-not-to-the-keyboard-focus.md)
