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
  substring, paging, and the paste plans.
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

## Not verified live

- Persistence of the X Clipboard store. During the pass no `x-clipboard-history`
  directory and no `*-history.json` file appeared under
  `~/Library/Application Support/`, so the on-disk store, the day folders, the
  pin folder, and the retention sweep are unproven on a real Mac; the panel
  served the session's items. Pinned entries, search on Enter, paste by click,
  the sequential chain, and its cancel path were not exercised.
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
