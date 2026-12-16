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
  stays un-sandboxed on hardened runtime, so the login keychain holds the
  pairing identity for a self-signed build.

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
