# Testing the Features Ported from su-x

This covers the six capabilities brought over from the Hammerspoon configuration
in `sux-mac`: unified trackpad gestures, per-application automatic maximization,
the global Vim keyboard, Spotify advertisement muting, X Clipboard History, and
the floating selection toolbar.

## What the automated suite proves

- `./build.sh --test-suite=trackpad-gestures` runs `Tests/TrackpadGestureFeatureTests.swift`
  over `TrackpadGestureSupport`: the one gesture gate, the rotation tolerance, the
  dead zone, the shared middle click, and the F12 editor behaviour. It cannot
  prove that a finger on real glass produces the event; only a hand can.
- `./build.sh --test-suite=window-layout` covers the per-application maximizer:
  the bundle-identifier allowlist, the decision to maximize, and the window
  resolver's fallbacks.
- `./build.sh --test-suite=vim-keyboard` runs `Tests/VimKeyboardFeatureTests.swift`
  over the 41 actions, their default chords, the keycap labels, the rule that
  every section the page draws has rows under it, the storage
  round-trip and the fallback when a stored value is unusable, the conflict rules
  (a binding that needs a modifier, a reserved chord, an action already owned),
  the mapping table's ownership helpers, the refusal of a foreign table, and the
  macro plan.
- The same file covers the Spotify advertisement muter: the Thai rule over each
  of the three metadata fields, the refusal of empty metadata, the rule that a
  paused player is not an advertisement in progress, the exact-field known-ad
  store, the volume rules (a zero reading never becomes the volume restored, a
  write is a whole percent, an answer that is not a percent is no answer), the
  fade plans, and the five answers of a mute episode — including the answer that
  hands the volume back when the advertisement ends.
- `./build.sh --test-suite=x-clipboard` runs `Tests/XClipboardFeatureTests.swift`
  over capture (empty text, a duplicate of the newest entry), image detection by
  base64 magic, the retention cut (inclusive of the cutoff day, a directory that
  is not a date is never swept), the store root's refusal of a path under a
  `.git` ancestor, the grid's clamped focus, search as a plain case-insensitive
  substring, paging, and the paste plans. It now also covers the reported filter
  defect: a page asked for under one scope and answered under another, a `Load
  more` pressed just before a scope change, an append answered after the scope
  changed, a late page landing on a list that is not its scope. The card menu is
  a rule, so the suite asserts the rows of a plain card, a pinned card, a
  promoted card, an image card, and a selected card; that every row a card is
  offered has a word in all fifteen languages; what each row does at the store
  boundary; the pinned list's order under a promotion, and that a promotion never
  moves a card in the history; path copy and path paste, including a card whose
  file is gone; a range paste over the visible list, which is not the store's
  list; a selection pasted in the order it was clicked; and the decode of an
  index written before the promotion keys existed. The scopes are measured over
  an index the store encoded and decoded itself — two text copies and two
  pictures, one of them a promoted pin: Text holds no picture, Images no text,
  All every card once newest-copy first, Pinned leads with the card sent up by
  `Top`, and a search stays inside the scope it was asked for.
- `./build.sh --test-suite=selection-toolbar` covers the pill geometry and
  timings, provider JSON round-trip with its clamps (at most six providers, a
  timeout inside 5-300 s), endpoint building, captured-text sanitising and its
  cap, link detection, web search sources, and the four prompts.
- `--test-suite=features`, `localization`, `harness`, and `app-identity` cover the
  catalog (86 features, the pinned declaration order), presets, release aliases,
  the hub entries, and a non-empty localized field in all fifteen languages.

## Live macOS record, 2026-12-06

- Branch `wt/copy-sux-mac-fn`, commits `2eb3951d`, `f90fc7f7`, `4d5a4feb`.
- Bundle under test: `build/stage.noindex/Sadoyo (Developer).app`, whose
  `CFBundleIdentifier` is `com.sadoyo.app.dev`, running as
  `.../Contents/MacOS/SadoyoDeveloper`. The Release bundle
  `build/stage/Sadoyo.app` (`com.sadoyo.app`) was built separately.
- Machine: MacBook Pro with Apple M4 Max (arm64), macOS 27.2.1, one built-in
  display at 1728x1117 points at 2.0x, one Space, no full-screen application.
- Permissions: Accessibility is granted to the Developer bundle, which is what
  let keystrokes, the clipboard panel, and the toolbar run. Automation consent
  for Apple Events from the driving shell was not granted (every AppleScript
  against TextEdit timed out at `-1712`), so text state was read from
  screenshots rather than from the scripting selection API.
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
- X Clipboard History: `Control+S` opened the panel over TextEdit. Three
  `pbcopy` writes were captured inside the 0.1 s poll and appeared as new cards
  with timestamps, above the older entries, with the day chips, the Text and
  Images chips, the search field, `Clear All`, `Reload`, the footer key hints,
  and the matching-item count all rendered (`/tmp/c1.png/keep-0001.png`,
  `/tmp/c2.png/keep-0001.png`). Escape closed it.
- Panel naming: the header read "Clipboard History", the same words as the
  existing Clipboard History feature, so the two panels were indistinguishable.
  The header, hub, and settings title are now "X Clipboard History" in all
  fifteen locales.
- Spotify advertisement muter, reported live on this machine the same day, after
  that pass: with the feature and the Thai rule switched on and the page reading
  "Watching Spotify now", a Thai-language track was not muted. The page's
  "Remember what is playing" button stayed grey, which is the reader answering
  "no player", so the muter never saw the track and the rules were never
  reached. The same page printed `0 · Remembered ads: %d`: the count field is a
  format string and the page showed it unfilled. Three defects in that path are
  fixed here. The read delivered its answer on its own private queue and drove
  the main-thread state machine from there, racing the poll that follows it and
  the generation check that guards it. Its 0.5 s budget was tighter than the
  0.8 s poll, so a player that answers slowly was answered "no player" on every
  tick. And a mute had no transition out of it: every poll after the mute reads
  the zero the mute wrote, so the silence outlived the advertisement. The page's
  count is now filled in.
- Spotify advertisement muter, reported on the next pass on this machine: with
  the fixes above in the tree, a Thai track was still not muted. The rules were
  no longer the problem — the report that exposed them predates them, and the
  page's unfilled `%d` in the same screenshot is the wording of the build before
  those fixes. What mutes nothing is the volume layer. The port wrote the
  per-application volume the audio HAL was believed to publish, and that path was
  measured here (macOS 27.2.1, arm64) instead of assumed: a process object
  (`kAudioHardwarePropertyProcessObjectList`, class `clnt`) answers
  `kAudioHardwareServiceDeviceProperty_VirtualMainVolume` with `who?`, the
  private `auid` translation of a process id answers `who?` on every output
  device for every running client, addressing the volume at a process object on
  a device answers `who?`, and the only address that answers at all — element 0
  on a device — is the **device's** volume, the one value this feature must
  never write. `volume(forPID:)` therefore returned nothing on every tick, and
  the poll refused to judge a track whose volume it could not read: the feature
  watched, and wrote nothing. The volume is now Spotify's own `sound volume`
  (an integer 0...100) over Apple Events, which is what the original writes; the
  read runs on one queue of the service and the fade's writes on a second, off
  the main thread, so a Spotify that answers slowly cannot hold the poll and a
  read that never answers cannot sit in front of the volume handed back. The page
  now says that the volume is unavailable when Spotify does not answer it, instead
  of reading "Watching Spotify now" over a muter that cannot write.
- Test harness: `./build.sh --test` and `--list-tests` did not compile on this
  branch. `Tests/XClipboardFeatureTests.swift` uses `XClipboardStore` and
  `build.sh`'s test source list did not include `XClipboardStore.swift`, so the
  test build stopped with four "cannot find 'XClipboardStore' in scope" errors
  before any suite ran. The file is now in that list.

## Live macOS record, 2026-12-07 (the X Clipboard filters and the card menu)

- Branch `wt/copy-sux-mac-fn`. The tree carried the X Clipboard filter fix, the
  card-menu model, and the panel model split out of the window's file.
- Bundle built by `./build.sh --dev`:
  `build/stage.noindex/Sadoyo (Developer).app`, `CFBundleIdentifier`
  `com.sadoyo.app.dev`, `CFBundleExecutable` `SadoyoDeveloper`, short version
  3.4.3. `.../Contents/MacOS/SadoyoDeveloper --selftest` printed `SELFTEST OK`
  and exited 0.
- Machine: Mac16,5 with the Apple M4 Max (16 cores, arm64), macOS 27.2.1, one
  built-in display at 1728x1117 points at 2.0x (`displayID` 1, visible area
  1728x1084). The Release bundle of the main checkout (PID seen as
  `.../github/sadoyo/build/stage/Sadoyo.app/Contents/MacOS/Sadoyo`) kept running
  through the pass with X Clipboard History off, which leaves its default
  `Control+S` unregistered, so the Developer bundle's hotkey was not contested.
- The feature was switched on in the Developer domain only
  (`featureAvailable.xClipboardHistory=1`, `xClipboardEnabled=1`), the Developer
  process was seen running from the worktree bundle, and at the end of the pass
  the process was stopped and both keys were deleted. No
  `~/Library/Application Support/com.sadoyo.app.dev` folder was created, so the
  pass stored no copy of the user's clipboard.
- Final commands on the finished tree: `./build.sh --test-suite=x-clipboard`
  printed `x-clipboard: OK (45 checks)`; `./build.sh --dev` printed
  `✓ Bundle ready: build/stage.noindex/Sadoyo (Developer).app`;
  `.../Contents/MacOS/SadoyoDeveloper --selftest` printed `SELFTEST OK` and
  exited 0, with the bundle's binary newer than every source it was built from.
- Blocked, and stated as blocked: the macOS GUI session is locked, and every
  capture is refused — `Screen capture is unavailable while the macOS GUI
  session is locked`. The panel was therefore never seen on screen. The chips
  being clicked, the card menu being opened, pin, `Top`, `Remove from Top`, the
  path rows, the range and selection pastes, and the cancel of a chain are all
  unproven visually on this machine on this pass. Peekaboo 4.5.0 reports Screen
  Recording, Accessibility, and Event Synthesizing granted, so the block is the
  locked session, not the permissions.
- Measured instead: `./build.sh --test-suite=x-clipboard` reproduces and answers
  the report. The panel's paging is driven against a store that answers late — a
  page asked for under one scope and answered under another, a `Load more`
  pressed just before a scope change — which is how a Text list carrying pictures
  is produced, and then prevented. The scopes are measured over an index written
  and read by the store's own encoder: Text holds only the text copies, Images
  only the pictures, All every card once newest-copy first, Pinned leads with the
  card promoted by `Top`, and a search narrows a scope without mixing kinds into
  it.
- One thing the suite does not do on this Mac: drive the live store's own queue.
  A fixture that appended through `XClipboardStore.append` and read it back with
  `load` answered nothing in any shape tried, on a suite log that carries
  `sandbox_extension_consume failed: 1 (Operation not permitted)` on its every
  line — the private-file machinery a command-line test binary reaches is refused
  here, so the store's queue never finishes. The suite therefore tests the
  store's encoding, the path of a day's index, and the three steps its read is
  made of (`matches → orderedForScope → page`) over the store's own bytes, and
  leaves `append`, `setPinned`, `setTopMarked`, `imagePath` and `load` to the app,
  where those same calls have run against a real store of 67 records.

- `./build.sh --test` on the same tree: every suite passes except seven, and none
  of them names X Clipboard code. `repository` fails three checks in files this
  change did not touch (`SelectionToolbarStrings.swift:585,769` typewriter
  apostrophes, `NotchComponents.swift` missing `NotchSectionMark`, French
  punctuation in `SpotifyAdMuterStrings.swift` and `VimKeyboardStrings.swift`) —
  each of those files is unmodified in the working tree, so the checks fail at the
  commit as it was handed over. `localization` fails two checks, both
  `selectionToolbar` em-dashes in `panelFooter`, in Russian and Ukrainian. The
  rest (`notch`, `splash island activity`, `dock-autohide`, `switcher`) are
  geometry and pointer suites of the island, the Dock and the window switcher,
  with no X Clipboard source in their build. This worktree is shared: a second
  session was committing to it during the pass (`b4bf09ed`, `ffdb8f5e` and the
  work in progress), so a suite that is not this feature's can move underneath a
  run.

## Not verified live

- Persistence of the X Clipboard store. During the pass no `x-clipboard-history`
  directory and no `*-history.json` file appeared under
  `~/Library/Application Support/`, so the on-disk store, the day folders, the
  pin folder, and the retention sweep are unproven on a real Mac; the panel
  served the session's items. Pinned entries, search on Enter, paste by click,
  the sequential chain, and its cancel path were not exercised.
- The card menu added on 2026-12-07 was never opened on screen, because the
  session was locked: `Preview`, `Paste from Current to First`, `Top`,
  `Remove from Top`, `Select`, `Paste All Selected` in the two orders, `Paste
  Path`, `Copy Path`, the path variants of the range and the selection, and the
  header's `Select All` are all suite-verified and unverified live. So is the
  visible effect of the filter fix — that the Text list holds no picture and the
  Images list no sentence — and the writing of a promoted pin into
  `pinned/pinned-history.json` on a real launch.
- The selection toolbar: the drag that reveals the pill, Copy, Open Link, the web
  search sources, replace mode, and any AI provider call. A provider call needs a
  reachable OpenAI-compatible endpoint supplied by the user.
- Spotify advertisement muting against a real advertisement: the fade shape, the
  restore, the "learn this track" path, and above all the volume write to
  Spotify's own `sound volume`, the mechanism that has never been exercised on
  this machine. Detection of a playing track was not observed on screen, and no
  Spotify advertisement was played after any of the fixes, so the Thai rule
  end-to-end, the volume read and write over Apple Events, the Automation
  prompt, and the page's "volume unavailable" line are all unproven on a real
  player.
- Per-application automatic maximization on a real window, Cleaning Mode
  suppression, the Settings pages reached by clicking (the app's panels are
  borderless floating windows that the Accessibility and window APIs used by
  Peekaboo refuse: `reason=layer != 0`, `accessibilityIncomplete`), and physical
  trackpad gestures, which no API can inject.
- The pass was cut short: the macOS GUI session was locked partway through, after
  which screen capture and synthetic input were refused ("Screen capture is
  unavailable while the macOS GUI session is locked").

## Environment notes found while testing

- Running the Release app and the Developer app at the same time means one of them
  loses a global hotkey registration, because a Carbon chord is registered
  system-wide once. A live pass needs a single instance: the Release app was quit
  for the pass and relaunched afterwards.
- The existing Clipboard History feature defaults its hotkey to
  `Control+Option+Command+V` and was off on this machine
  (`featureAvailable.clipboardHistory = 0`, `clipboardHistoryEnabled = 0`), so the
  new feature's default `Control+S` does not collide with it.

## Known limitations, stated plainly

- Only the dead-zone gate of the original trackpad configuration is ported: the
  edge-swipe and hot-corner actions are not implemented.
- The automatic maximizer's seed list contains only bundle identifiers verified on
  this machine, so an unlisted application must be added by the user.
- The selection toolbar does not port the original's browser/Doubao workflow, the
  webview translation and follow-up chat, per-message pin and copy, the synthetic
  copy deadline, the replacement hotkeys, the eight-card cap, the WeChat probe, or
  the `local_ai_settings.lua` import.
- Spotify now-playing metadata comes from private MediaRemote symbols. A macOS
  update can stop answering, and the service then sees "no now playing" and mutes
  nothing: it never invents a track, and never mutes a track with empty metadata.
  One read is in flight at a time and its budget (1.5 s) is wider than the poll
  (0.8 s), so a slow answer is used a tick later instead of being thrown away and
  instead of piling up behind the reads that follow it.
- Spotify advertisement muting needs Automation permission for Spotify, because
  the only volume a client can write for one application is that application's
  own. Denied consent, an unscriptable Spotify build, and a player that does not
  reply all mean no write: the player is heard, the page says the volume is
  unavailable, and no volume is guessed. A macOS update can remove Spotify's
  `sound volume` property, and the feature then writes nothing.
- The X Clipboard test file is compiled against `XClipboardStore` through the
  test source list in `build.sh`; a store type that is not listed there is
  invisible to the suites and `./build.sh --test` does not build at all.
- The Vim keyboard's keystrokes are suppressed while secure input is held (a
  password field), which is the intended boundary and is why a keystroke can look
  dead inside a login dialog.
