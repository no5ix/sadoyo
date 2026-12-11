# Testing the Features Ported from su-x

This covers the three capabilities brought over from the Hammerspoon
configuration in `sux-mac`: unified trackpad gestures, per-application
automatic maximization, and the global Vim keyboard. The spoon's Spotify
advertisement muter, X Clipboard History, and floating selection toolbar are
not part of this port and are not tested here.

## What the automated suite proves

- `./build.sh --test-suite=trackpad-gestures` runs `Tests/TrackpadGestureFeatureTests.swift`
  over `TrackpadGestureSupport` and `AppAutoMaximizeSupport`: the one gesture
  gate, the rotation tolerance, the dead zone, the shared middle click, the F12
  editor behaviour, the three- and four-finger double taps and the shortcut they
  replay, and the maximizer's bundle-identifier allowlist, its launch delay, its
  retry ladder, and the decision to maximize. It cannot prove that a finger on
  real glass produces the event; only a hand can.
- `./build.sh --test-suite=pointer-input` runs the `MiddleClickTrackpad` harness,
  which drives the production trackpad lifecycle - `MultitouchContactRelay`'s
  device list, registration, wake observer, hotplug observers, and the middle
  click's teardown - with IOKit, `MultitouchSupport` and the event tap replaced
  by doubles, so the relay's start-and-stop rules are checked without a device.
- `./build.sh --test-suite=vim-keyboard` runs `Tests/VimKeyboardFeatureTests.swift`
  over the actions, their default chords, the keycap labels, the rule that every
  section the page draws has rows under it, the storage round-trip and the
  fallback when a stored value is unusable, the conflict rules (a binding that
  needs a modifier, a reserved chord, an action already owned), the mapping
  table's ownership helpers, and the refusal of a foreign table.
- `./build.sh --test-suite=sux-clipboard` runs
  `Tests/SuxClipboardHistoryPanelTests.swift` over the clipboard history
  panel's model, keyboard router, view model, and the service's command
  dispatch: the list order and the pinned copy that replaces its original, the
  pinned and dated scopes, the kind filters, search over the body, the file
  name, and the stamped time, the 12-per-page paging, the chip labels and their
  order, the 99-item selection cap with its order and renumbering, the batch's
  resolution and the rejection of a stale card, the paste plans (the newest
  copy, a file path, an image file), how a text batch is joined, the preview's
  4,000-character cut, the keyboard walk (Tab into the chips, Tab into the
  cards, the arrows by column, Space to paste the card under the caret, Return
  left to the search box so it can only confirm a search and never paste, and
  Escape from the cards back to the search field and out), the card's
  middle-click preview and the clicks it leaves alone, the grid's column arithmetic,
  and the view model's open, filter, select, preview, menu, and close paths.
  It cannot prove that the panel opens, that a paste lands in the application
  in front, or that a thumbnail draws.
- `--test-suite=features`, `localization`, `harness`, and `app-identity` cover the
  catalog (83 features, the pinned declaration order), presets, release aliases,
  the hub entries, and a non-empty localized field in all fifteen languages.
- `--test-suite=features`, `localization`, `harness`, and `app-identity` cover the
  catalog (83 features, the pinned declaration order), presets, release aliases,
  the hub entries, and a non-empty localized field in all fifteen languages.

## Live macOS record, 2026-12-06 (the source branch)

Recorded on `wt/copy-sux-mac-fn` while the three features were being ported,
carried over here as the evidence the next reader inherits.

- Bundle under test: `build/stage.noindex/Sadoyo (Developer).app`, whose
  `CFBundleIdentifier` is `com.sadoyo.app.dev`, running as
  `.../Contents/MacOS/SadoyoDeveloper`. The Release bundle
  `build/stage/Sadoyo.app` (`com.sadoyo.app`) was built separately.
- Machine: MacBook Pro with Apple M4 Max (arm64), macOS 27.2.1, one built-in
  display at 1728x1117 points at 2.0x, one Space, no full-screen application.
- Permissions: Accessibility is granted to the Developer bundle, which is what
  let the posted keystrokes run. Automation consent for Apple Events from the
  driving shell was not granted (every AppleScript against TextEdit timed out at
  `-1712`), so text state was read from screenshots rather than from the
  scripting selection API.
- `./build/SadoyoDeveloper --selftest` printed `SELFTEST OK` and exited 0.
- Global Vim keyboard, driven by Peekaboo 4.5.0 keystrokes into TextEdit
  (`/tmp/vimtest.txt`, three lines, first line "alpha beta gamma"):
  1. caret sent to the document start, then `Control+,` (line start) and
     `Control+Shift+.` (select to line end): the whole first line was
     highlighted (`/tmp/v1.png/keep-0001.png`).
  2. caret sent to the document start, then `Control+O` (word right) and
     `Control+Shift+,` (select to line start): exactly `alpha` was highlighted
     (`/tmp/v2.png/keep-0001.png`).
  So a Carbon hotkey, a `CGEvent` posted at the HID tap, and a motion with a
  selection modifier all reached the focused application. Not exercised: the
  `Control+Option+Command+Shift+U` escape chord and the modifier remap, because
  both write a system-wide HID property that outlives the process.

## Live macOS record, 2026-12-07 (merged onto this branch)

- Branch `wt/copy-sux-gpt`, worktree `wt-copy-sux-mac`. The three features were
  cherry-picked from `wt/copy-sux-mac-fn` (`2eb3951d`, `7853bc3c`, `f90fc7f7`,
  `b6447ee9`, `8bfa26a8`, `7230c213`, `969e4c47`, and the localization and
  documentation halves of `4acc1186`, `04e7ad5d`, `8a8d497d`). The source
  branch's Spotify ad muter, X Clipboard History, and selection toolbar stayed
  on that branch: this tree's catalog has 83 features, not 86.
- Machine: Mac16,5 with the Apple M4 Max (arm64), macOS 27.2.1 (26B131), the
  built-in display at 1728x1117 points at 2.0x and two 1920x1080 displays.
- Focused suites on the merged tree: `trackpad-gestures: OK (95 checks)`,
  `vim-keyboard: OK (44 checks)`, `features: OK (1348 checks)`,
  `pointer-input: OK (1197 checks)`, `localization: OK (8970 checks)`,
  `harness: OK (384 checks)`, `app-identity: OK (61 checks)`.
- `./build.sh --test` on the merged tree: `TESTS FAILED (11 of 123942)`. The
  same eleven fail at the pre-merge commit `95439615` - one `repository` check
  at `RepositoryFeatureTests.swift:1686` and ten island checks in
  `NotchHoverTests`, `NotchMusicVisibilityTests`, `NotchTests` and
  `NotchSplashTests` - so none of them names a ported file, and the merged
  tree's suite state equals the tree it was merged into.
- One defect the merge exposed and fixed. `pointer-input`'s trackpad contract
  failed three checks on the tree as it was handed over: the relay's wake and
  hotplug rebuild ran the same function the last listener's stop runs, so it
  cleared the `listening` flag the callbacks act on. The first wake worked and
  every wake after it did nothing, which would leave the middle click, the
  radial menu's tap and the two double taps quiet with their switches reading
  on. The teardown is now split (`releaseDevices` stops the devices, only
  `stopMultitouch` drops a listener) and the harness is stitched the way
  production is; the contract is the regression test, and it fails on the tree
  before the fix.
- App build on the merged tree: `./build.sh` printed
  `✓ Bundle ready: build/stage/Sadoyo.app` (1 min 29 s), signed with the
  repository's self-signed identity `Vorssaint Utils Signing`,
  `CFBundleIdentifier` `com.sadoyo.app`, short version 3.4.3.
  `./build/Sadoyo --selftest` printed `SELFTEST OK` and exited 0.
- The full `./build.sh --test` run takes 4 min 21 s on this machine.

## Live macOS record, 2026-12-08 (the clipboard history panel goes native)

- Branch `wt/migrate-clipboard-history-fn`, worktree `wt-migrate-clipboard-history-fn`,
  from `main` at `ec0eb339`. The panel's HTML document and its `WKWebView` are
  gone: the panel is `SuxClipboardHistoryPanelView` in an `NSHostingController`
  inside the same `NSPanel` ([0018](../decisions/0018-the-legacy-clipboard-history-panel-is-native.md)).
- Machine: Mac16,5 with the Apple M4 Max (arm64), macOS 27.2.1 (26B131). Only the
  built-in display was up for this pass, 1728x1117 points at 2.0x.
- Clean Release build: `./build.sh --clean` printed
  `✓ Bundle ready: build/stage/Sadoyo.app` and exited 0, and
  `build/stage/Sadoyo.app/Contents/MacOS/Sadoyo --selftest` printed `SELFTEST OK`.
- `sux-clipboard` passes 149 checks (`sux-clipboard: OK (149 checks, 0.01s)`,
  `TESTS OK (149 checks)`). It is compiled and run standalone - every
  `Sources/Vorssaint` file except the app's entry, `Tests/TestSuite.swift`,
  `Tests/SuxClipboardHistoryPanelTests.swift`, the harness's `TestFormat`
  helper, and a shim entry - for the reason in the next bullet. The compile
  took 608 s on this machine.
- The app's own test binary does not build on this tree, and did not before this
  change. `TEST_SOURCES` is `Tests/*.swift`, so every `--test-suite=<name>` run
  compiles `Tests/WindowEdgeSnapRuntimeTests.swift:155`, which passes
  `stripFrames:` to `WindowStageManagerSupport.adjustedFrame`; the function on
  `origin/main` declares no such parameter. The test comes from `8f33b1e7`, an
  ancestor of `main`. Moving that file aside is not a way through -
  `Tests/WindowLayoutFeatureTests.swift:19` and the generated glue name it - so
  the clipboard group cannot be run through `build.sh` here at all. It is a
  window-layout fix, and it was left to its owner.
- The panel photographed during this pass belongs to the **pre-migration**
  instance. Two Release builds of the same bundle identifier were live, and the
  one that owned the `Control-Option-Command-V` registration answered it: the
  main checkout's app at
  `/Users/lynx/Documents/github/sadoyo/build/stage/Sadoyo.app`. Its panel is the
  document, and it is the reference the native panel has to reproduce: the title
  row with `⚠️ Clear All` and `↻ Restart`, the search field, the `📍`, `All`,
  `Today`, `Text`, `Images` chips, cards with the selection box, the order slot,
  the centred stamp, the `📍` pin marker, the clipped text excerpt, a card's image
  thumbnail, and the footer's hint line over `20 matching items`. These
  photographs say nothing about the migrated build.
- What the pre-migration instance cost is visible in the log: opening its panel
  started `com.apple.WebKit.GPU`, `com.apple.WebKit.WebContent`, and
  `com.apple.WebKit.Networking` bound to the `com.apple.Sadoyo.app` container
  (pids 33785, 33787, 33789 on this pass). A `WKWebView` is not free, and that
  is one of the costs the migration takes away.
- The migrated panel has not been photographed. The GUI session locked during
  the pass, and Peekaboo then refuses screen capture and synthetic input, so the
  native panel has not been opened on a running instance in this environment.

## Not verified live (the clipboard history panel, 2026-12-08)

The GUI session locked part-way through the pass and Peekaboo then refused both
capture and synthetic input (`Screen capture is unavailable while the macOS GUI
session is locked`), so the panel's own window was not photographed on the
migrated build and these stay unproven on a running app: the `Tab`, arrow,`Space`,
`Return` and `Escape` walk; a card's middle-click preview; a card's context
menu; the manual image and text preview; the header drag; the click-outside close and the floating selection
toolbar's click-through (`dismissIfOutside`, `isPointInsidePanel`,
`suppressSyntheticCapture`); a batch paste into the application in front; the pin
and Top-mark changes; Clear All; Restart; Load more; the panel on a second
display; and the WebKit-process and resident-size comparison against the
pre-migration build. That build is `git worktree add <tmp> ec0eb339` and
`./build.sh` inside it; it carries the same bundle identifier, so it is bound by
the same single-instance rule. Measured on the pre-migration instance in this
pass: opening its panel started `com.apple.WebKit.GPU`,
`com.apple.WebKit.WebContent` and `com.apple.WebKit.Networking` bound to the
`com.apple.Sadoyo.app` container.

The sequence needs one instance, because the two bundles share a bundle
identifier and the second loses the global hotkey: quit every running Sadoyo,
launch the build under test, press the history chord, photograph, then walk the
keys. Record for each implementation, before the chord, with the panel open, and
after the close: the app's resident size, the machine's WebKit helper processes
and their total resident size, and the app's window list. Quit what the pass
launched, and relaunch the instance that was running before it.

## Verifying an addressed panel paste (2026-12-11)

`sux-clipboard` covers the panel's rules and its paste plans. The handoff gate
is a pure rule the suite does not test, and the delivery cannot be tested at
all: it needs a target application, Accessibility, and a real menu bar. The
delivery is the Safari fix, so a live pass is the evidence, per the testing
guide:

1. Build the Release app (`./build.sh`), launch it as a single instance, and
   grant Accessibility: the menu press and the addressed keystroke both need it.
2. Put the insertion point in a Safari text field — a reply box, a search box,
   the address bar — and open the history panel with the chord.
3. Click a card's paste zone, not its select zone. Expect the panel to close and
   the card's text to land in the Safari field, with no trailing newline and
   nothing typed into the panel's search box.
4. Repeat with the same card twice in a row, and as a batch (two text cards,
   then a text card beside an image card), so each delivery is seen to be exactly
   one paste and the batch's items land in order, one per line.
5. Name the route. With Accessibility granted Safari exposes an enabled
   Edit ▸ Paste, so `ClipboardPasteCommand` presses it. Revoke Accessibility and
   repeat step 3: the Cmd+V addressed to Safari's pid must carry the paste.
6. Repeat step 3 in TextEdit, a terminal, Chrome, VS Code, and Finder, and on a
   second display and in a full-screen Safari window.

Record the app bundle, macOS version and Mac model, the Safari window and Space,
and whether the paste landed on the first click. A green suite is not evidence
for any of this.

## Not verified live

- The Settings pages of the three features on this build, photographed. A
  Release instance of the app was already running on this Mac
  (`/Users/lynx/Documents/github/sadoyo/build/stage/Sadoyo.app`, the main
  checkout), and this file's own environment note says a live pass needs a
  single instance: a second Release instance shares the preferences domain and
  loses the global hotkey registration to the first. The running instance was
  left alone, so the pages, their switches, the shortcut recorder and the app
  list are unphotographed on this tree. Peekaboo 4.5.0 answers on this machine
  (three displays, unlocked session), so the pass needs only a maintainer to
  quit their instance and rerun it.
- Per-application automatic maximization on a real window, Cleaning Mode
  suppression, the Settings pages reached by clicking (the app's panels are
  borderless floating windows that the Accessibility and window APIs used by
  Peekaboo refuse: `reason=layer != 0`, `accessibilityIncomplete`), and physical
  trackpad gestures, which no API can inject.
- The three- and four-finger double taps on real glass: the finger count, the
  two-tap window, and the shortcut replayed into the application in front. The
  relay's device registration and its hotplug observers are exercised only by
  the suite's rules, not by a hand.
- The Vim keyboard's modifier remap and its escape chord, both of which write a
  system-wide `UserKeyMapping` table that outlives the process, and the refusal
  shown when another tool already owns that table.

## Environment notes found while testing

- Running the Release app and the Developer app at the same time means one of
  them loses a global hotkey registration, because a Carbon chord is registered
  system-wide once. A live pass needs a single instance: the Release app was quit
  for the pass and relaunched afterwards.

## Known limitations, stated plainly

- Only the dead-zone gate of the original trackpad configuration is ported: the
  edge-swipe and hot-corner actions are not implemented.
- The automatic maximizer's seed list contains only bundle identifiers verified on
  this machine, so an unlisted application must be added by the user.
- The Vim keyboard's keystrokes are suppressed while secure input is held (a
  password field), which is the intended boundary and is why a keystroke can look
  dead inside a login dialog.
