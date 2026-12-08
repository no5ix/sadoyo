# 0017. The trackpad contact stream has one listener

- Status: superseded by [0018](0018-trackpad-taps-are-arbitrated-by-delay.md)
- Date: 2026-12-07
- Context: Finger counts and touch positions on a Mac trackpad exist only in
  the private `MultitouchSupport` framework, and its contact callback is
  registered per device with `MTRegisterContactFrameCallback`, while
  `MTDeviceStart`/`MTDeviceStop` act on the device and not on the registration.
  Three features now read that stream: the middle click's press and tap paths,
  the radial menu's four-finger tap, and the new three- and four-finger double
  taps that send a shortcut the user recorded. If each feature kept its own
  registration and its own device list, the feature that stopped the devices
  would cut the frames off every other one, and a framework build that keeps
  one callback slot per device would hand its frames to whoever registered
  last: a shipped feature would go quiet with its switch reading on, which is
  the failure mode this repository treats as the worst kind.
- Decision: The contact stream has one owner, and gestures negotiate finger
  counts instead of competing for them.
  - **`MultitouchContactRelay` is the app's one listener.** It owns the
    `MultitouchSupport` dlopen bridge (`MultitouchBridge`), the device list,
    the registration, the wake observer, the IOKit `AppleMultitouchDevice`
    hotplug observers, and the "no touch device" answer. A feature subscribes
    for as long as it wants frames; the devices start for the first listener
    and stop when the last one leaves. No feature registers a callback of its
    own.
  - **A wake or hotplug rebuild is not a stop.** Trackpads come and go across
    sleep and Bluetooth, so a wake and an `AppleMultitouchDevice` arrival or
    removal drop every contact registration and rebuild from the current device
    list. That path stops the devices, and it must not also clear the relay's
    `listening` flag: the flag is exactly what the wake and hotplug callbacks
    act on, so a rebuild that cleared it would leave every wake and every
    hotplug after it doing nothing, with the middle click, the radial menu's tap
    and the two double taps deaf at once and their switches reading on. Only the
    last listener leaving stops the relay, and it is that teardown, not the
    rebuild, that releases the notification iterators and the port.
  - **The system's gesture stream stays separate.** The two-finger
    double-tap (`smartMagnify`) and the two-finger circle (`rotate`) are
    reported by macOS on `CGEventType` 29 and are read by
    `TrackpadGestureService`'s one event tap. macOS reports no gesture that
    counts fingers, which is exactly why the double taps are the contact
    stream's.
  - **A double tap arbitrates its finger count.** A double tap is made of two
    single taps. The middle-click single tap is deferred through the double-tap
    gap, and the second tap cancels it before the shortcut is sent. The radial
    menu's four-finger tap is likewise deferred. See [0018](0018-trackpad-taps-are-arbitrated-by-delay.md).
  - **The shortcut is typed, never registered.** The recorded combination is a
    plain preference, not a `GlobalShortcutRole`, so no global hot key is
    installed and a recorded `cmd+w` stays the frontmost application's own
    Close. It is posted at `.cghidEventTap` with `syntheticEventFlags`, the way
    every other feature sends a keystroke.
- Consequences: One registration means one wake/hotplug rebuild for all three
  features, and one place that answers "this Mac has no touch device". Frames
  are delivered synchronously on the framework's callback thread, so each
  listener keeps its own lock and does its own work there; the listener list is
  copied under the relay's lock so no listener is called while that lock is
  held. The yield rule is a product decision the UI has to keep explaining:
  turning a three-finger double tap on delays a three-finger middle-click tap
  until the double-tap gap expires, and a second tap cancels that click. Nothing is verified on hardware here: the recognizer, the pad behaviour
  and the Settings layout need the built app on a real trackpad.
- Related code: `Sources/Vorssaint/Services/Input/MultitouchContactRelay.swift`,
  `Sources/Vorssaint/Services/Trackpad/TrackpadGestureService.swift`,
  `Sources/Vorssaint/Services/Trackpad/TrackpadGestureSupport.swift`,
  `Sources/Vorssaint/Services/MiddleClick/MiddleClickService.swift`,
  `Sources/Vorssaint/Services/MiddleClick/MiddleClickSupport.swift`,
  `Sources/Vorssaint/UI/Settings/TrackpadGesturesSettings.swift`,
  `Tests/TrackpadGestureFeatureTests.swift`.
- Supersedes: none. The middle click owned the stream alone before this record; [0018](0018-trackpad-taps-are-arbitrated-by-delay.md) supersedes the original tap-yield rule.
