# 0018. The legacy clipboard history panel is native, and WebKit stays out of it

## Status

Accepted — 2026-12-08

## Context

The ported clipboard history panel was an `NSPanel` holding a `WKWebView` fed
by a generated HTML/CSS/JavaScript document. The page owned the list, the
filters, the search, the paging, the selection, the keyboard, the context
menus, the image preview, the drag, and the click-outside close, and it spoke
to Swift through `webkit.messageHandlers.suxClipboard` with JSON in both
directions. That arrangement had costs the repository feels everywhere else:

- The page is a string inside a Swift file, so none of that behaviour has a
  test, and the shipped product is the string.
- The SwiftUI palette, the `AppFonts` sizes, the accessibility labels, and the
  component conventions the rest of the app uses cannot reach it.
- Every show created three WebKit helper processes, and the store's full
  metadata list was JSON-encoded to the page on each keystroke, each capture,
  and each filter change.

The repository already had a native clipboard surface: `ClipboardHistoryService`
owns the quick panel, which is an `NSHostingController` over
`ClipboardQuickPanelView`. So the entry points had two candidate
implementations. The two panels are **distinct features**: they have different
entry points (the menu bar clipboard preview, the hotkey, and the settings row
drive the legacy grid panel; the copy actions and their toast drive the quick
panel), different layouts, and different on-disk stores. Folding one into the
other would have moved users off a panel they use. The task was to migrate the
legacy panel's implementation, not to merge the features.

## Decision

- The legacy panel keeps its name, its public entry points
  (`showPanel`, `hidePanel`, `togglePanel`, `dismissIfOutside`,
  `isPointInsidePanel`, `suppressSyntheticCapture`, `syncWithPreferences`,
  `flushBeforeTermination`, `itemCount`, `pinnedCount`), its store on disk, and
  its paste behaviour. Its presentation is now
  `SuxClipboardHistoryPanelView` hosted by `NSHostingController` in the same
  borderless `NSPanel`. `WebKit` is not imported.
- The panel is split so its behaviour is testable without a window:
  `SuxClipboardHistoryModel` (list, filter, search, date chips, paging,
  selection, batch resolution, paste plans, preview, formatting),
  `SuxClipboardKeyboardRouter` (which key does what, and which region owns
  keys), `SuxClipboardHistoryViewModel` (presentation state; commands out
  through an action closure, `apply` back in), and two SwiftUI views.
  `SuxClipboardHistoryService` keeps stores, pasteboards, event monitors, and
  windows.
- The CSS rules that carried real behaviour moved into model rules and tests:
  the 99-item selection cap, the selection order and its renumbering, the
  chip order and labels, the 12-per-page paging, the preview truncation at
  4,000 characters, the 8-line card excerpt, and the grid column arithmetic.
- The panel window and its hosting controller are retained across close and
  ordered out, as the WebView panel was, so reopening is cheap. The local and
  global click monitors and the key monitor are installed on show and removed
  on close, and closing resets the model: the next open presents a fresh
  unscrolled panel, the opening filter, no caret, no selection, and no preview.
- Card thumbnails load through `ClipboardThumbnailImage`, which decodes off
  the main actor, so an open panel does not decode every stored image on the
  main thread.
- Clear All confirms inside the panel before it asks the service, as the
  document's `confirm()` did.
- The quick panel and `ClipboardHistoryService` are unchanged.

## Consequences

- The panel's rules are unit-testable, and `sux-clipboard` in the selftest
  suite now covers them (ordering, pinned copies, chips, search, paging,
  selection cap and order, batch resolution, paste ranges, preview
  truncation, the keyboard walk, the grid column count, the view model's
  open/filter/select/preview/close paths, and the service's command dispatch).
- Opening the panel starts no WebKit helper processes, the full metadata list
  is not re-serialised per keystroke, and thumbnail decode is off the main
  thread.
- Visual and interaction parity is close, not exact. Native controls replace
  HTML controls, so the search field is an `NSTextField`, the menus are
  AppKit menus, and scrolling, focus rings, and text selection look native.
  The panel follows the app's theme palette, which the WebView page could not.
- The panel's behaviour lives in the same layering as the rest of the app, so
  the next change to it is reviewable as Swift.
- Two native clipboard panels remain side by side by design. Their headers
  state that they are separate features with separate stores, so the next
  reader does not collapse them.
- The parity above is argued from the code and the document, not photographed:
  the pass that was to photograph the native panel lost its GUI session to a
  lock, and Peekaboo refuses capture and synthetic input while a session is
  locked. [The live record](../testing/sux-port-features.md) says what is
  measured, what is inferred, and what is still unproven on a running app. The
  panel needs a real opening, a keyboard walk, a paste into the application in
  front, and a drag before anyone calls this verified.
