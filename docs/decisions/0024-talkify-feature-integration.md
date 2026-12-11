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
  cancellation, finalized and volatile text, no-speech timeout, finalization
  before insertion, focused-target validation, secure-field refusal, and
  clipboard snapshot/restore fallback.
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
owners. The default action shortcuts are Control+Shift chords; the dictation
trigger defaults to Fn. Sound feedback uses macOS system sounds rather than
bundling Talkify audio assets with separate asset licenses.

## Compatibility and verification

SADOYO's deployment target remains macOS 14. Talkify activation is rejected
unless the running system is macOS 26 or later on Apple Silicon **and** the
binary was built with an SDK that includes the macOS 26 speech APIs. Older-SDK
builds compile compatibility stubs but cannot activate Talkify. The Settings
page remains visible, shows the exact requirement, and disables activation and
feature controls on unsupported builds; runtime entry points repeat the guard.

The CI workflow currently runs on pushes to `main` and pull requests, not on
arbitrary feature-branch pushes. A branch push alone therefore does not
produce a build result. The migration includes reducer, drop-zone,
transcript-destination, and shortcut contract tests in the feature test suite;
the macOS 15 compatibility build and macOS 26 live-runtime build still need
to run in CI before this branch can be considered build-verified.
