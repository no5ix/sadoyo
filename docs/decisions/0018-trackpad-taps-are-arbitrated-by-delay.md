# 0018. Trackpad single taps are deferred when a double tap is armed

- Status: accepted
- Date: 2026-12-08
- Context: The middle-click tap mode and the three-finger double-tap shortcut
  can use the same three-finger contact stream. Previously, arming the shortcut
  removed the matching middle-click tap entirely. That made the settings
  mutually exclusive even though the recognizer can distinguish a single tap
  from a double tap by waiting through the configured double-tap gap. The
  system's two-finger `smartMagnify` event is macOS Smart Zoom, not Look Up &
  Data Detectors. The latter is a native three-finger tap or Force Click.
- Decision:
  - Keep the shared `MultitouchContactRelay` as the one contact-stream owner.
  - When a middle-click tap and a double tap share a finger count, defer the
    middle click until the double-tap gap expires. If the second tap begins in
    that interval, cancel the pending middle click and let the double-tap
    recognizer send its shortcut. A lone tap still middle-clicks.
  - Treat `smartMagnify` as the native two-finger Smart Zoom event. When the
    Look Up remapping is enabled, consume it and send macOS's Control-Command-D
    shortcut to look up the word under the pointer. When disabled, pass Smart
    Zoom through unchanged. Native Data Detectors remain available through
    macOS's three-finger tap or Force Click setting.
- Consequences: A single three-finger tap still middle-clicks even when macOS
  three-finger drag is enabled, provided its contact stays stationary; moving
  contacts remain drags. A single tap waits briefly only when a same-count
  double-tap shortcut is configured. The second tap wins without producing an
  extra click. Four-finger radial-menu arbitration continues to use its existing
  deferred-open behavior. The two-finger Smart Zoom remapping invokes the
  system's word-lookup shortcut; full Data Detectors remain native macOS behavior.
- Related code:
  `Sources/Vorssaint/Services/MiddleClick/MiddleClickService.swift`,
  `Sources/Vorssaint/Services/MiddleClick/MiddleClickSupport.swift`,
  `Sources/Vorssaint/Services/Trackpad/TrackpadGestureService.swift`,
  `Sources/Vorssaint/Services/Trackpad/TrackpadGestureSupport.swift`,
  `Sources/Vorssaint/Core/TrackpadGestureStrings.swift`,
  `Tests/TrackpadGestureFeatureTests.swift`.
- Supersedes: The single-tap stand-down rule in [0017](0017-the-trackpad-contact-stream-has-one-listener.md).
