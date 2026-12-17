# 0029. VV runs the vendored Sill macOS host inside Sadoyo, as package-scoped static modules

- Status: accepted
- Date: 2026-12-16
- Context: the problem and constraints.
  VV lets the original Sill iOS client pair with Sadoyo and control this Mac
  remotely. Sill's host (capture, encode, the network doors, input injection,
  the virtual display) is a large Swift codebase, and Sadoyo is a large
  single-module app (`Vorssaint`) built directly with `swiftc`, not SwiftPM.
  The two must coexist without one flat namespace swallowing the other, and the
  host must start on its own when the user turns VV on and keep running on
  every later launch. Sill's host entry points (`StreamCoordinator`,
  `RemoteAccess`, `HostConfig`) are `package`-scoped, and the host's modules
  import each other as modules. Only the macOS host is wanted; the iOS client,
  the probes, and the standalone menu bar app and CLI are out of scope.

## Decision

- Vendor the three macOS host modules verbatim under `ThirdParty/VV/`
  (`StreamProtocol`, `SillAudio`, `SillHost` → module `SillHostCore`). Do not
  merge them into the `Vorssaint` source tree: that flat namespace defines
  generic top-level names (`Input`, `Status`, `Coordinator`, `Notifier`,
  `BrightnessSupport`, …) that the host's files reuse, and merging collides and
  breaks the host's own `import StreamProtocol` / `import SillAudio`.
- `build.sh` compiles the three as static libraries plus module interfaces
  under one shared Swift package name, `-package-name sadoyo-vv`, and links
  them into the `Vorssaint` executable and the test binary. The shared package
  name is what lets the app reach Sill's `package`-scoped API while the modules
  stay separate; the sources are otherwise unmodified.
- A single owner, `VVService` (`Sources/Vorssaint/Services/VV/`), builds the
  `StreamCoordinator` the same way Sill's own menu bar app does (AppKit loop,
  persistent keychain identity store, `testHooks: false`, `displayGuard: true`)
  and starts/stops it. It is bound in `FeatureRuntime.bindings[.vv]` to
  `syncWithPreferences()`, the repository's one-binding-per-feature rule, so
  `syncAtLaunch()` starts the host on launch whenever the feature is installed
  and its switch is on, and nothing about the host runs before the feature is
  installed.
- VV is a `.tools` feature in the hub, opt-in (`installedByDefault` false). Its
  one enable key (`vvEnabled`) is the switch that starts the server; the other
  switches map onto the host's `HostConfig` (audio, clipboard, files, virtual
  display, remote access, internet, require pairing). The settings page opens
  directly from the sidebar, search, and the hub tile via
  `FeatureSettingsDestination(.vv)`.
- Permissions are the host's own: Screen Recording, Accessibility, Microphone,
  plus local-network/Bonjour advertising (`NSBonjourServices` `_sill._tcp` and
  `NSLocalNetworkUsageDescription`). No new entitlements are added; the app
  stays un-sandboxed on hardened runtime. Since
  docs/decisions/0032-ai-and-sill-secrets-in-plain-storage.md the pairing
  identity lives in plain 0600 files the app owns, so rebuilt builds read
  their own identity without a keychain password; that trade is recorded
  there, with the require-pairing record it also moves out of the keychain.

## Consequences

- Sill is Apache-2.0; the license and an import notice are retained in
  `ThirdPartyNotices/`. Apache-2.0 is compatible with Sadoyo's GPL-3.0.
- Adding a knob to Sill's `HostConfig` will not surface in Sadoyo on its own;
  VV maps a chosen set of knobs, mirroring Sill.app's defaults, and a future
  import of a new Sill version must re-check the `HostConfig` initializer's
  required parameters.
- The vendored tree is large and compiled as static archives: a clean build is
  slower, and `build.sh` now always builds the three host modules before the
  app and tests.
- Runtime restart is Sadoyo's, not Sill's: the door-moving switches call
  `shutdownForExit()` and build a fresh coordinator, because Sill's own app
  only ever starts the host once per process.

## Update (2026-12-16): full host settings and Direct Wireless

Manual testing confirmed local-network pairing and remote control work from the
Sill iOS app, and it surfaced the settings gap: the first VV page exposed only
a few switches, and an iPhone on a different network (near the Mac, no shared
Wi-Fi) could not connect.

- `VVSettings` now mirrors Sill's own settings window: a master switch, the
  pairing notice, and tabs for General, Devices, Streaming, Displays,
  Permissions, and Remote Access. `VVService.makeConfig` maps the whole
  `HostConfig` surface (frame-rate limit, quality and resolution home and away,
  prioritize-encoding-speed, clipboard and images, files folder, the
  darken-screen policy and its sub-knobs, the lock-on-leave policy, off-console
  view, virtual display, the headless-display safety net, the Virtual Desktop
  and its size/refresh, Direct Wireless, and the remote door's port). Stored
  defaults mirror `HostConfig.app` exactly, which `VVFeatureTests` pins by
  asserting a fresh install maps to `HostConfig.app`.
- Direct Wireless is the fix for the cross-network case. It is Sill's
  `HostConfig.directWireless`: `StreamServer.setPeerToPeer` turns it into an
  `NWListener` with `includePeerToPeer`, whose Bonjour registration enables the
  Mac's AWDL radio, so a paired iPhone reaches this Mac nearby with no shared
  network, the way AirDrop does. It needs no entitlement the app does not
  already have (local-network/Bonjour advertising, un-sandboxed); it is the
  home door's listener only, never the remote door.
- The live apply path is a single `StreamCoordinator.setTarget`: its adopt step
  rebinds the Direct-Wireless listener (`setPeerToPeer`, stream untouched) and
  the remote door (`RemoteAccess.apply`) in place, and restarts only the encode
  pipeline where quality changed. So `VVService.applyConfigChange()` no longer
  tears the whole server down for a door switch; only the master switch starts
  and stops the host. The `HostStatus` snapshot is published so the Remote
  Access tab shows the addresses, port-in-use state, and paired-device count.
- The darken policy is one stored `HostConfig.Darken` (off / away / any) shown
  as a "Darken this Mac's screen" switch and an "Only while a device is away
  from home" switch; the pair resolves to the stored value and back.
