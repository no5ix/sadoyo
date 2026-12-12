# Talkify: provenance, adaptations and assets

Sadoyo's dictation feature is Talkify, ported. This file is the record of what was
taken, what was changed and what was deliberately left behind.

## Source and license

- Project: Talkify — https://github.com/tornikegomareli/Talkify
- Copyright (c) 2026 Tornike Gomareli
- License: MIT. The full text is reproduced at the end of this file.
- Sadoyo is GPL-3.0-or-later. MIT-licensed code may be combined into a GPL-3 work;
  the copyright notice and the permission notice are kept, in every ported file's
  header and here.

Every ported file carries a header naming Talkify, its copyright and the MIT
license, and pointing here. The ported layer is `Sources/Vorssaint/Talkify`.

## Naming

Talkify's top-level types are prefixed with `Talkify` in Sadoyo: `AppSettings` is
`TalkifySettings`, `AppLog` is `TalkifyLog`, `HUDStage` is `TalkifyHUDStage`,
`PermissionAlert` is `TalkifyPermissionAlert`, and so on. Two names would have
collided with Sadoyo's own infrastructure outright (`AppDelegate`, `SettingsView`);
the prefix is applied to the whole layer so the ported types are recognisable in a
stack trace, a build log, and `grep`, and so a name in Sadoyo's own vocabulary
never shadows one from the port.

## What Sadoyo owns, and what the port keeps

Sadoyo is the sole owner of:

- the Dynamic Island: its windows, pages, focus, notices, capture previews and height
  policy. Talkify's window layer — `HUDPanel`, `HUDStage`'s window, `HUDRootView` —
  is not ported. The controllers talk to a `TalkifyHUDStage` seam whose Sadoyo
  adapter holds a Notch lease; see ADR-0024.
- the application lifecycle: `TalkifyCoordinator` decides once, from
  `TalkifySupport`, whether the feature exists at all, and starts and stops the
  runtime. No service in the port starts itself.
- global input: the island's key tap, the hot keys, the shortcuts and the shortcut
  recorder are Sadoyo's. A session lets go of the clipboard history's global hot key
  while it runs, suspends its own key tap while one of the island's text pages holds
  the keyboard, and stands down entirely in Cleaning Mode.
- the clipboard: the session's synthetic paste is declared to the clipboard
  history's suppression window, so a dictated paste is not recorded as a copy the
  user never made. No second clipboard history exists.
- settings: the feature's page is a page of Sadoyo's Settings window. The
  preferences keep Talkify's own key strings, so a setup built in Talkify is the
  user's setup here, and they are listed in `SettingsBackupSupport` so Sadoyo's
  export and import cover them.
- The trigger's gesture: a press starts a latched session and the next press ends it. Talkify shipped push-to-talk with a quick-tap latch; the held gesture is gone, because a held key cuts a session short when its modifier is released. The dictation key defaults to right command and Read Aloud ships with no key at all until one is recorded.
- the platform gate: `TalkifySupport` states the rule (macOS 26, Apple Silicon, the
  island enabled, the switch enabled), and every activation path asks it. Sadoyo
  itself remains a macOS 14 app: the macOS 26 APIs live behind one gated runtime type
  and availability checks, never in Sadoyo's own code paths.

## Identifiers

The feature's preference keys keep Talkify's names, so a setup built upstream is
the setup Sadoyo reads. Its process-wide identifiers are Sadoyo's, because those
are visible in the running system and belong to the app that owns it:

- OS Log: the subsystem is the bundle the app is running as
  (`Bundle.main.bundleIdentifier`), with the feature's own categories.
- Dispatch queue labels: `com.vorssaint.utils.talkify.*`, the prefix every other
  Sadoyo queue uses.
- On-disk folders: `~/Documents/Sadoyo/Dictation` for the history, and `Sadoyo/
  Dictation` under the temporary directory for staged transcripts. No folder named
  for the upstream app is created in the user's home.

## Behaviour deliberately not ported

- Talkify's status item and menu bar extra: Sadoyo has one menu bar presence.
- Talkify's updater (Sparkle) and its `SUHasLaunchedBefore` preference: Sadoyo owns
  its own update path.
- Talkify's login-item registration: Sadoyo owns launch-at-login.
- Talkify's HUD window, panel, and the placement code that sized it.
- The Siri-style prototype artwork and the `Pop` sound set (see below).

## Assets

- Sounds: `Resources/Talkify/Sounds`, copied into the bundle under
  `Contents/Resources/Talkify/Sounds`, with `LICENSE-SOUNDS.txt` beside them. The
  shipped sets are the synthesized in-repo sets (Chime, Synth3, Synth7, Synth8 and
  their Paste variants, Talkify's own work) and the CC0 `Click` set. The `Pop` set is
  CC-BY-NC and is a placeholder that forbids shipping; its files are not in this
  repository, not in the bundle, and not selectable.
- Shaders: `Resources/Talkify/Shaders/*.metal`, Talkify's, compiled by `build.sh`
  into the Metal library SwiftUI reads as `ShaderLibrary.default`. The Metal
  toolchain is a separate component on some Command Line Tools installs; where it is
  missing the build says so and continues, and the session draws the quiet level
  meter the visuals already define for Reduce Motion, which needs no shader.
- No image assets were taken: the prototype artwork in Talkify's repository is
  unlicensed concept art and is not shipped.

## Where to look

- Ported feature layer: `Sources/Vorssaint/Talkify`
- Sadoyo adapters and gate: `Sources/Vorssaint/Services/Talkify`
- Island pages: `Sources/Vorssaint/UI/Notch/TalkifyDictationIslandView.swift`,
  `TalkifyDropIslandView.swift`
- The lease rule: `docs/decisions/0024-a-dictation-session-holds-the-island-by-lease.md`
- Tests: `Tests/Talkify*.swift`, and the lease check in `--selftest`

## MIT license text

```

MIT License

Copyright (c) 2026 Tornike Gomareli

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

```
