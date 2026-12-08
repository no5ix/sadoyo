# 0018. Trackpad single taps are deferred when a double tap is armed

- Status: accepted
- Date: 2026-12-08
- Context: The middle-click tap mode and the three-finger double-tap shortcut
  can use the same three-finger contact stream. Previously, arming the shortcut
  removed the matching middle-click tap entirely. That made the settings
  mutually exclusive even though the recognizer can distinguish a single tap
  from a double tap by waiting through the configured double-tap gap. The
  system's two-finger `smartMagnify` event is also macOS's native Look Up &
  Data Detectors gesture, not a middle-click gesture.
- Decision:
  - Keep the shared `MultitouchContactRelay` as the one contact-stream owner.
  - When a middle-click tap and a double tap share a finger count, defer the
    middle click until the double-tap gap expires. If the second tap begins in
    that interval, cancel the pending middle click and let the double-tap
    recognizer send its shortcut. A lone tap still middle-clicks.
  - Keep the native two-finger `smartMagnify` event for Look Up & Data
    Detectors. The Trackpad Gestures switch controls whether the event is
    passed through while that feature's event tap is active; Vorssaint never
    synthesizes a middle click from it.
- Consequences: A single three-finger tap still middle-clicks, with a short
  delay only when a three-finger double-tap shortcut is configured. The second
  tap wins without producing an extra click. Four-finger radial-menu arbitration
  continues to use its existing deferred-open behavior. Hardware timing and
  macOS's native Look Up presentation still require live verification.
- Related code:
  `Sources/Vorssaint/Services/MiddleClick/MiddleClickService.swift`,
  `Sources/Vorssaint/Services/MiddleClick/MiddleClickSupport.swift`,
  `Sources/Vorssaint/Services/Trackpad/TrackpadGestureService.swift`,
  `Sources/Vorssaint/Services/Trackpad/TrackpadGestureSupport.swift`,
  `Sources/Vorssaint/Core/TrackpadGestureStrings.swift`,
  `Tests/TrackpadGestureFeatureTests.swift`.
- Supersedes: The single-tap stand-down rule in [0017](0017-the-trackpad-contact-stream-has-one-listener.md).
