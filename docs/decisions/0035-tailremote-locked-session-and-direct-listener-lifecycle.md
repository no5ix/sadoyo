# 0035. The vendored TailRemote host carries Sadoyo's locked-session and LAN-lifecycle fixes

- Status: accepted
- Date: 2026-12-20
- Context: The TailRemote feature (0033) shipped with three behaviors that
  broke exactly at the "Mac is locked, an iPhone connects" moment, and one
  of them is a hard crash:
  1. Crash: a remote-desktop offer calls `PlatformPower.wakeDisplay()`
     unconditionally (`HostController.parseOffer`). Connecting from the
     phone while the Mac is locked wakes the display into the
     lock/login-window transition. In Sadoyo — a background-role,
     menu-bar app with many always-on AppKit panels and ScreenCaptureKit
     observers — that wake drives a window display-cycle/layout pass in
     the middle of the transition, and Sadoyo was observed crashing with
     `-[BSKeyedSettings countByEnumeratingWithState:objects:count:]:
     unrecognized selector` (BackBoardServices is the lock-screen
     framework; the report shows the fault in AppKit's
     `_findAnySubviewNeedingAutoLayoutEngine` view-tree walk, the
     signature of a view slot freed and reused during the transition).
  2. Dead LAN link after sleep: the Direct Network (LAN) listener binds
     `0.0.0.0`; interface teardown around sleep/wake ends its accept
     loop, and nothing restarts it — while Tailscale Serve fronts the
     loopback listener, which the interface teardown does not touch.
     Users see the exact split "Tailscale connects, the saved LAN link
     is dead"; a failed LAN connection in the iPhone app surfaces as an
     access-token prompt.
  3. Token prompt for a valid link: upstream's direct-auth flow consulted
     the 60 s / 5-failure rate windows (per peer **and a global bucket**
     fed by every device on the network) *before* validating the token,
     on all four entry points (`/T/<token>`, `?token=`, the cookie, and
     the passcode POST). Stale cookies from other devices — after a
     token rotation, a browser left open, a scanner, retries — lock
     honest peers out of a link they already hold, forcing them to
     re-enter the access token.
- Decision: The vendored TailRemote tree, upstream-verbatim at import
  (0033), now carries Sadoyo patches, each marked with a `Sadoyo:` comment
  at the site and collected here:
  - `Platform/SessionGate.swift` (new, Sadoyo-authored): pure probe of
    `CGSSessionScreenIsLocked`, read the way Sadoyo's own lock-aware
    services read it; a probe failure means unlocked (the gate never
    blocks a legitimate wake).
  - `HostController.parseOffer`: `PlatformPower.wakeDisplay()` runs only
    when the console is not locked. Remote viewing of a locked Mac
    starts when the user unlocks (the capture path runs against display
    objects without needing this wake); Wake-on-LAN and the power button
    wake the real machine.
  - `HostHTTPServer.ensureDirectListening()`: restarts the direct
    listener exactly when Direct Network is wanted and not listening;
    Sadoyo's Bridge calls it on `NSWorkspace.didWakeNotification` and on
    a satisfied `NWPathMonitor` path, beside the existing tailnet
    recovery.
  - `DirectAuthFlow` (pure, tested): at every direct-auth entry point a
    correct token authenticates first, and the failure windows gate
    mismatches only. The anti-brute-force limit for wrong tokens is
    unchanged in size (60 s / 5).
  Rules that come with this:
  - Patches to vendored TailRemote Swift are allowed, must be marked
    `Sadoyo:` at the site, and must be listed in
    `ThirdPartyNotices/TailRemote-NOTICE.txt`; "verbatim" claims must
    say "verbatim apart from the listed patches".
  - Cross-cutting vendored-host behavior (auth order, listener
    lifecycle, power behavior in a locked session) is testable through
    pure decision functions (`DirectAuthFlow`, `SessionGate`) in the
    `tailremote` selftest suite, not through the live host.
  - The host's power behavior in a locked session stays conservative:
    it never wakes a display the user locked, and it never presents
    windows from a connection.
- Consequences: The iPhone's saved LAN link survives sleep/wake and
  other devices' failed attempts; the lock-time crash trigger the user
  reported (phone connect → display wake → AppKit layout on a
  background-role app) is removed; the vendored tree is a tracked fork
  at three files plus one new file, so upstream merges must re-apply
  those `Sadoyo:` sites. Tests:
  `Tests/TailRemoteDirectAuthTests.swift` (suite `utilities`).
