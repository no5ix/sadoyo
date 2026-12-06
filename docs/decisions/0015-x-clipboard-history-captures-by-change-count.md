# 0015. X Clipboard History captures by change count, and never stops to paste

- Status: accepted
- Date: 2026-12-06
- Context: A clipboard history feature writes the pasteboard itself, because
  pasting a remembered entry means putting it on the pasteboard and sending
  Command+V. The Hammerspoon original this feature replaces solved that by
  stopping its pasteboard watcher for about a second around its own paste. That
  opens a blind window: a copy the user makes in that second is lost, and a
  watcher that is stopped for any length of time cannot tell the feature's own
  write from the user's. A second hazard is storage: the original stored a tree
  keyed by joined text, so a record's identity depended on its content, and a
  history of images and text sitting inside a repository directory is history
  that gets committed, synced, and shipped.
- Decision: Capture is a polling loop that never stops, and identity is opaque.
  - **The watcher never stops.** `XClipboardCapture` polls
    `NSPasteboard.general.changeCount` at 0.1 s and compares a fingerprint of
    the readable types. A change whose fingerprint matches what the feature
    just wrote for a paste is suppressed; every other change is captured. There
    is no window in which the user's copy is missed, and no write-back of an
    unrelated clipboard value.
  - **A record's identity is a UUID, not its content.** `id` is generated once;
    text, image, and file records are keyed by it, so editing, pinning, and
    de-duplicating never depend on a content join.
  - **The store is one directory per day under Application Support, and it
    refuses to sit inside a repository.** `isStoreRootAllowed` walks every
    parent of the store root and rejects a root with a `.git` ancestor.
    Retention deletes day directories at or before the cutoff day, and a
    directory whose name is not a date is never deleted. One day's index file is
    named by one function, `XClipboardStore.dayHistoryURL`, and the writer and
    the reader both go through it: when they named it independently they
    disagreed, the writer nested the index inside the day folder while the
    reader opened `<root>/<dateKey>-history.json` one level above it, so every
    capture reached the disk and the panel listed "No copies stored yet".
  - **Paste is a chain with a cancel token.** A single paste and a
    sequential multi-paste run as timed steps (0.15 s / 0.35 s / 0.6 s, and
    0.15 s / 0.4 s per item in a chain). The chain is cancellable, so Escape,
    a panel close, Cleaning Mode, and a panel re-open stop it. The original had
    no cancel path, and an abandoned chain keeps typing into whatever window is
    frontmost.
  - **The panel does not activate the app.** `XClipboardPanelController` is a
    nonactivating `OverlayPanel`, so the frontmost application stays frontmost
    and the paste lands where the user was working.
  - **Grid focus clamps, it does not vanish.** `movedCardIndex` returns a clamped
    index, so arrow keys at the edge keep focus on a card and the keyboard
    cannot leave the list.
- Consequences: capture survives the feature's own writes; a copy is never
  swallowed by a self-imposed blind window; the history lives outside any
  repository; a runaway paste chain is stoppable. Cost: a 0.1 s poll is a
  standing timer while the feature is on, so the feature ships off and reports
  `.periodic` energy in the catalog.
