# 0023. A panel paste is delivered to the application, not to the keyboard focus

## Status

Accepted — 2026-12-11. Supersedes the delivery half of
[0022](0022-a-synthetic-paste-waits-for-the-panel-to-let-go-of-the-keyboard.md);
its handoff gate stays. Its "Activation asks three ways" rule is superseded by
[0034](0034-a-clipboard-paste-is-inserted-the-way-direct-dictation-inserts.md):
a paste no longer activates its target, because raising an application raises
its windows.

## Context

The clipboard history panel's paste wrote the payload to the pasteboard,
activated the target, and posted a synthetic Cmd+V at the HID event tap.
[0022](0022-a-synthetic-paste-waits-for-the-panel-to-let-go-of-the-keyboard.md)
made that keystroke wait for a handoff — panel off screen and no longer key,
target frontmost, then a 0.18 s settle, 1.2 s timeout — and that fixed the Safari
miss for a while. It came back.

The gate is a timing bet on a condition the panel cannot observe. The HID tap
hands the keystroke to the window server, and the window server routes it by
keyboard focus, which lives in the target: Safari's WebKit content adopts it
through a window-key change, a tab-view first responder, and an out-of-process
web content view, none of which reports to `NSWorkspace`, `NSRunningApplication`,
or the panel's own window state. Polling three proxies for that state every
50 ms cannot prove the focus is back, only that nothing says it is not, and the
posted-anyway timeout makes the bet explicit: when the guess is wrong the
keystroke goes to a window that ignores it, the payload stays on the pasteboard,
and the card reads as "copied, did not paste". That is the reported symptom, and
a timing change only moves the odds.

The panel owns no state that has to be waited for. What it needs is a delivery
that is addressed to the target, so the window server's routing is not in the
path.

## Decision

Delivery is addressed, and it is tried in one order, once per click.

1. **The target's own Paste command.** `ClipboardPasteCommand`
   (`Sources/Vorssaint/Services/Clipboard/ClipboardPasteCommand.swift`) walks the
   target's Accessibility menu bar to depth 3, finds the item whose key
   equivalent is a plain Cmd+V (`kAXMenuItemCmdCharAttribute` "V" with
   `kAXMenuItemCmdModifiersAttribute` 0) that is enabled, and `AXPress`es it. The
   item is found by key equivalent and never by its localized title, the rule
   `PastePlainService` already uses for a matching-style ⌥⇧⌘V item. The press is
   addressed to the target's pid and AppKit dispatches it to that application's
   current first responder: no focus routing exists to lose. A menu-bar read of
   a busy target is bounded (0.25 s per element, 240 elements) and the walk runs
   off the main thread.
2. **A Cmd+V posted to the target's pid** (`postToPid`), the same addressed
   posting the selection toolbar uses for its Copy and Cut
   ([0021](0021-the-selection-toolbar-panel-never-activates-its-own-app.md)). It
   enters the target's own event queue, so the panel cannot receive it.
3. The unaddressed `.cghidEventTap` post survives only for a target with no pid.

Exactly one route runs per paste, so one click never pastes twice. The gate from
0022 stays in front of it — panel off screen, target frontmost, 0.05 s poll,
1.2 s timeout — with `settleDelay` cut from 0.18 s to 0.12 s, because the settle
now covers the target's activation and the panel's own close, not the target's
focus handling.

Two supporting rules come with it:

- **Activation asks three ways.** `activatePasteTarget` uses the cooperative
  `activate(from:)`, the plain `activate(options:)`, and the Accessibility
  `kAXFrontmostAttribute` write. The panel is an accessory app, and an accessory
  app asking for another app to come forward is refused by the first two more
  often than by the last. Superseded by
  [0034](0034-a-clipboard-paste-is-inserted-the-way-direct-dictation-inserts.md):
  raising an application raises its windows, so a two-window Safari was raised by
  a paste, and the addressed routes need no frontmost target.
- **A batch delivers before it advances.** `pasteStep` hands one item over, and
  the target's own Paste command reads the payload at press time, so the next
  item's pasteboard write is scheduled by the delivery's completion instead of a
  fixed 0.2 s timer. A slow target can no longer be handed item three's payload
  while it is still reading item two.

`SuxClipboardPasteHandoff.step` stays pure, and the menu-bar walk is not: it
needs a target application, Accessibility, and a real menu bar.

## Consequences

- The failure mode changes shape. A paste can no longer be lost to a window that
  had the keystroke and not the payload, because no window is chosen. What is
  left is the honest case: the target has no Paste command, has disabled it
  because its first responder takes no paste, or is unresponsive — and there the
  keystroke fallback reproduces the old behavior rather than a new failure.
- Pressing the target's Paste is the target's own paste, so the destination's
  semantics are kept (rich text, images, a text editor's own paste, a terminal's
  paste) instead of a keystroke that the target may map elsewhere.
- The menu walk costs a bounded Accessibility round trip per paste, and a pid
  walked to its end with no Cmd+V item is cached so a batch does not walk it per
  item. A pid is re-walked after a relaunch, which is a new pid.
- Latency is not bought any more: with the panel's 0.14 s close animation the
  paste lands about 0.27 s after the click, against 0.33 s before.
- Accessibility is now load-bearing for the panel's paste in a new way: a target
  that refuses Accessibility gives no menu item, and the paste falls back to the
  addressed keystroke.
- Not verified: no Release-app Safari run, no multi-monitor, Spaces, or
  full-screen Safari window, no localized (non-English) Safari menu bar, no
  Chrome, Electron, terminal, or Finder target. The menu-bar walk and the press
  need a target application, Accessibility, and a real menu bar; the Safari case
  needs the built app in Safari. `SuxClipboardPasteHandoff.step` is pure and
  testable, and the suite does not test it.

## Related code

- `Sources/Vorssaint/Services/Clipboard/ClipboardPasteCommand.swift`
- `Sources/Vorssaint/Services/Clipboard/SuxClipboardHistoryService.swift`
  (`deliverPaste`, `pasteToTarget`, `pasteHandoffStep`, `paste`, `pasteStep`,
  `pastePath`, `showPanel`; its `activatePasteTarget` and its own
  `postPasteShortcut` are gone, see 0034)
- `Sources/Vorssaint/Services/Clipboard/SuxClipboardHistoryModel.swift`
  (`SuxClipboardPasteHandoff`)
- `Sources/Vorssaint/Services/QuickTools/PastePlainService.swift`
  (`pressNativeMatchStyleItem`, the menu-equivalent precedent)
- `Sources/Vorssaint/Services/SelectionToolbar/SelectionToolbarService.swift`
  (`postKey(_:modifiers:to:)`, the `postToPid` precedent)
- [0018](0018-the-legacy-clipboard-history-panel-is-native.md),
  [0021](0021-the-selection-toolbar-panel-never-activates-its-own-app.md),
  [0022](0022-a-synthetic-paste-waits-for-the-panel-to-let-go-of-the-keyboard.md)
