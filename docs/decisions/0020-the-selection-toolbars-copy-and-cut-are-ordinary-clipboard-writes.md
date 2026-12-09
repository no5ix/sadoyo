# 0020. The selection toolbar's Copy and Cut are ordinary clipboard writes

## Status

Accepted — 2026-12-09

## Context

The floating text-selection toolbar reads a selection by borrowing the
pasteboard: it posts Cmd+C at the application the selection belongs to, reads
what came back, and for most actions puts the person's previous clipboard back
(`captureSelection`, `readCapturedSelection`, `restorePasteboard`). Because
`ClipboardHistoryService` polls `NSPasteboard.general.changeCount`, that
detour used to be suppressed wholesale with
`SuxClipboardHistoryService.suppressSyntheticCapture`, and the Cut path added
an `ignoreNextChange` of its own.

So the two toolbar buttons whose whole job is the clipboard — **Copy** and
**Cut** — were thrown away with the detour. A copy made with the toolbar left
the pasteboard changed and the history panel empty, which reads as a broken
feature, and the copy the person made moments later looked like the only
entry.

## Decision

The suppression belongs to the detour, not to the toolbar:

- **Copy** and **Cut** suppress nothing, restore nothing, and are captured by
  the history exactly like a Cmd+C the person makes by hand. The cut's own
  Cmd+X write is recorded too; the grid panel's `captureText` deduplicates by
  its last text, so the probe copy and the cut land as one entry.
- Every other action (`web-*`, `custom-*`, `open-link`, the AI replacement
  session) keeps the suppression and the pasteboard restore: its pasteboard
  write is an implementation detail and must not churn the history.

`SelectionToolbarService.captureSelection` is the branch point, and the
condition is written there, next to the reason.

## Consequences

- A toolbar copy is a history entry, so it is searchable, pinnable, and
  pasteable from the grid panel and the quick panel like any other copy.
- The toolbar's copy obeys the rules that govern every captured copy:
  `ClipboardIgnoredApps` can keep an application's copies out, and the
  length and image/file gates in the history services still apply. A person
  who ignores an application sees no entry from its toolbar, which is the
  privacy setting working, not the toolbar failing.
- The Cut no longer leaves the previous clipboard on the pasteboard: it leaves
  what it cut, which is what a cut does.
- No automated test covers this: the capture path is a pasteboard poll and
  posted keystrokes, which `Tests/SuxClipboardHistoryPanelTests.swift` does
  not reach. It needs a live app in a real text view.

## Related code

- `Sources/Vorssaint/Services/SelectionToolbar/SelectionToolbarService.swift`
  (`captureSelection`, `readCapturedSelection`, `dispatchCapturedAction`,
  `restorePasteboard`)
- `Sources/Vorssaint/Services/Clipboard/ClipboardHistoryService.swift`
  (`ignoreNextChange`, `capturedEntry`)
- `Sources/Vorssaint/Services/Clipboard/SuxClipboardHistoryService.swift`
  (`suppressSyntheticCapture`, `capture`, `captureText`)
- [0018](0018-the-legacy-clipboard-history-panel-is-native.md)
