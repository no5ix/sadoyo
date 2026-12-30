# Talkify is a feature inside SADOYO, not a second application

## Status

Accepted

## Context

Talkify is a native macOS dictation application requiring macOS 26 or later on
Apple Silicon. SADOYO supports macOS 14 and already owns its application
lifecycle, global input coordination, clipboard services, Settings navigation,
and multi-display Notch windows.

Copying Talkify's application shell or HUD window into SADOYO would create
competing owners for those shared resources. Raising SADOYO's deployment
target would also unnecessarily remove support from users who do not enable
Talkify.

## Decisions

- Keep SADOYO's macOS 14 deployment target.
- Gate the complete Talkify feature on macOS 26+ and Apple Silicon.
- Keep the Talkify Settings page visible on unsupported systems and explain
  the requirement. The enable switch is disabled unless the platform and the
  integrated runtime both report readiness.
- Enforce availability in runtime service entry points, not only in SwiftUI.
- Keep NotchService as the sole owner of Notch windows, geometry, display
  selection, and presentation lifecycle.
- Present Talkify through a session-scoped snapshot and lease on the existing
  Notch surface. A stale session may not update or release a newer session.
- Do not create a second clipboard history, input event tap, or Notch panel.
- Migrate Talkify's domain logic behind explicit SADOYO adapters and preserve
  the upstream MIT license notice.

## Consequences

The first integration layer provides the platform policy, discoverable
Settings entry, and Notch presentation boundary. The dictation controller and
its services must be connected before TalkifyRuntime.isReady can become true.
This intentionally prevents the UI from advertising an operational feature
before the runtime exists.


## Integrated feature scope

The migration is hosted by SADOYO's existing app target under
`Sources/Vorssaint/Services/Talkify`; it does not bring over Talkify's app
delegate, Settings window, HUD panel, or a second clipboard/event-tap owner.
The SADOYO adapters own persistence, lifecycle, text insertion, permission
requests, and Notch presentation.

The integrated user-facing scope now includes:

- **Direct Dictation:** hold/release and quick-tap latch behavior, Escape
  cancellation, finalized and volatile text, finalization before insertion,
  focused-target validation, secure-field refusal, and clipboard
  snapshot/restore fallback. The upstream no-speech timeout is not carried
  over; ADR 0036 keeps dictation open until an explicit stop.
- **Notch presentation:** session-ID leases and immutable snapshots rendered
  by the existing Notch surface. The drag-to-transcribe watcher only targets
  displays that currently have a SADOYO island window.
- **Language and text features:** language selection, selected-text
  translation with model installation state, Read Aloud with enhanced/premium
  and Personal Voice support, and opt-in Prompt Shaping with editable prompts
  and a live sample preview. A failed or timed-out shaping request inserts the
  original transcript.
- **History and Insights:** opt-in local transcript history, preservation of
  both spoken and shaped text, configurable history folder, and local usage
  totals that count the original spoken words rather than rewritten output.
- **Drop Transcription:** audio/video file selection and Notch drag-to-drop,
  progress/status reporting, locale selection, destination fallback, and
  collision-safe transcript filenames.
- **Settings:** a discoverable Talkify page with trigger/action shortcuts,
  appearance, sound feedback, language, insertion, translation, history,
  Prompt Shaping, Read Aloud, Drop Transcription, and Insights controls.

The shortcut monitor uses AppKit event monitors rather than another
`CGEventTap`, so it does not compete with SADOYO's mouse and trackpad tap
owners. Keyboard triggers include side-specific modifiers and function keys;
mouse triggers cover auxiliary buttons 2 through 31 and are routed through
SADOYO's existing mouse event-tap owner. The default action shortcuts are
Control+Shift chords; the dictation trigger defaults to Fn. Read Aloud and
Translate action shortcuts can be recorded as custom key-plus-modifier chords;
Option+Escape remains an available preset and is not treated as dictation
cancellation when its Option modifier is held. Sound feedback includes the original synthesized Chime, Synth3, Synth7, and
Synth8 begin/end/paste sets. Their WAV files are bundled under
`Resources/TalkifySounds`; the non-commercial Pop recordings and third-party
Click recording are excluded, and the upstream sound-asset notice is retained.

Dictation captures the translation target, insertion destination, history
choice and folder, Prompt Shaping choice, appearance, sound settings, and audio
ducking preference at session start. Later Settings edits apply to the next
session rather than changing an in-flight session. Read Aloud uses an
operation generation and utterance identity so an old selection/translation
cannot restart playback after Stop or overlap a later dictation. Language
reloads are lifecycle-generation guarded so a stale reload cannot re-enable a
feature the user has since disabled.

System audio ducking is opt-in because macOS exposes the default output
device's volume, not per-application ducking. The original output device and
volume are captured; restore occurs only if the current volume still equals
the value SADOYO applied. A device change or a user volume adjustment is never
overwritten. Tests cover device changes, user adjustments, silence, and
outputs without writable volume. History can be cleared without deleting
unrelated files, and Insights includes daily word/session charts and an
activity heatmap. The appearance migration is intentionally limited to the
selected **Edge Glow + Draft** voice visual and **Intelligence** glow palette.
The live draft is placed in a dedicated stage below the measured hardware
housing, while the Edge Glow traces the open Notch silhouette. The Edge Glow
path does not mount the unused particle-cloud renderer or other visual styles.
Microphone levels are published through a small HUD-only observable so audio
buffers do not invalidate the full Notch view hierarchy; the visible draft is
bounded to the latest eight words while the full transcript remains available
for insertion and history.

## Compatibility and verification

SADOYO's deployment target remains macOS 14. Talkify activation is rejected
unless the running system is macOS 26 or later on Apple Silicon **and** the
binary was built with an SDK that includes the macOS 26 speech APIs. Older-SDK
builds compile compatibility stubs but cannot activate Talkify. The Settings
page remains visible, shows the exact requirement, and disables activation and
feature controls on unsupported builds; runtime entry points repeat the guard.

The CI workflow runs on pushes to `main` and `wt/talkify-migrate-gpt`, and
pull requests. Its macOS 15 job verifies the older-SDK compatibility build;
its macOS 26 job builds, self-tests, packages, and runs the unit tests. The
migration includes reducer, drop-zone, transcript-destination, shortcut, and
audio-ducking contract tests. The CI run for the latest branch commit must
complete successfully before this branch can be considered build-verified. The
`build.sh` file retains its executable Git mode; both direct local invocation
and the CI's explicit `bash ./build.sh` invocation are supported.
