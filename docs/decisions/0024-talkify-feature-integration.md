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
