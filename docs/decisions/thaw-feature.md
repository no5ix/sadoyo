# Thaw feature import (`FeatureCatalog.thaw`)

## Context

The maintainer asked to import the [Thaw](https://github.com/thaw-app/Thaw)
macOS window-manager (window snapping, tiling, keyboard navigation, Space
switching) as a Sadoyo feature with its own page in the Settings panel and an
enable toggle, reusing Thaw's Swift source as far as possible. This is a
private-use, educational import; the maintainer explicitly waived a license
compatibility audit. See `ThirdPartyNotices/Thaw-NOTICE.txt`.

The import follows the existing external-app pattern (Sill → `.vv`,
`docs/decisions/vv-feature.md`): vendored source under `ThirdParty/<Name>/`,
compiled into static modules by `build.sh`, driven by a Sadoyo service and a
Sadoyo-authored settings page.

## Structure vendored

Thaw is a SwiftPM workspace (~193k lines) under `ThirdParty/Thaw/packages/*`,
`targets/*`, and `app-target/*`. `upstream.json` records the exact upstream
commit and the compiled vs. vendored-not-compiled module split.

## Decision

Compile only the dependency-light, system-frameworks-only spine and drive it
behind the `.thaw` enable toggle. Keep the Sadoyo-authored settings page as the
feature's configuration surface, mirroring the `.vv` page.

Compiled (validated with `swiftc`, macOS 14 target, `-package-name sadoyo-thaw`):

- `ThawConcurrency`
- `ThawModuleKit`
- `TriggersCore` (from the `ThawTriggers` package)

Vendored, not compiled into the app in this build, with the reason:

- `MenuBarModel`, `ThawLayout`, `ThawAXCore` — use `Synchronization.Atomic`
  (macOS 15) and Swift regex literals; Sadoyo's app target is macOS 14.
- `ThawCapture` — needs external `LightweightCodeRequirements`.
- `ThawAXProvider`, `ThawAX`/`ThawAXClient` — need the `PlatformRuntimeKit`
  Mach-service helper (`prk-bin`) and an accessibility XPC provider, plus
  swift-algorithms / swift-async-algorithms.
- `PunktoEngine` (the window-management engine) — needs `MenuBarModel`,
  `ThawCapture`, `ThawAXProvider`, swift-collections/algorithms/async-algorithms.
- `Punkto`/`PunktoApp` — adds `Sparkle` and its own SwiftUI app lifecycle
  (`@main`), which Sadoyo's single `main.swift`/`AppDelegate` cannot host.
- `MenuBarCaptureService`, `ThawControls`, `ThawBar`, `ThawWidgets`,
  `ThawAutomation` — need `ThawUI`/`SwiftUI`/subprocess/XPC helpers above.

## Consequences

- Enabling `.thaw` starts the compiled spine and the Sadoyo menu-bar item and
  settings page; it does **not** provide live window snapping/tiling in this
  build. `ThawService` surfaces the engine as unavailable rather than
  fabricating window-management behavior. Do not present the feature as
  functional window management.
- Wiring the real engine is a separate, large task: vendoring the external
  SwiftPM packages, building/`codesign`ing `PlatformRuntimeKit`/`prk-bin` +
  the AX-provider XPC + menu-bar capture bundle, raising the app deployment
  target to macOS 15 (or backporting the macOS-15 uses), enabling Swift regex,
  and hosting Thaw's engine inside Sadoyo's `AppDelegate`.
- Sadoyo's app target and test binary link the compiled modules via
  `build.sh` `build_thaw_modules` (mirroring `build_vv_modules`).

## Validation

- `swiftc -emit-library -static` compiles `ThawConcurrency`, `ThawModuleKit`,
  `TriggersCore` to `.a` at the macOS 14 target (the compile boundary above was
  reproduced, including the `Atomic`/regex/`no such module` failures).
- Feature registration compiles; `Tests/ThawFeatureTests` cover availability,
  the `thawEnabled` defaults key, permissions, catalog metadata, strings, and
  the settings destination. See the task report for exact commands.
- No window-management runtime, Accessibility grant, Space switch, snap, tile,
  menu-bar, or visual behavior was verified — none is wired in this build.

## Deeper engine-integration assessment (follow-up request)

The maintainer asked to finish wiring the live engine (private APIs / external
libraries authorized). Direct import was investigated to the toolchain layer.
Established facts, not speculation:

- `PunktoEngine` (the window engine) imports only `PlatformRuntimeKit`,
  `MenuBarModel`, `AppKit`, `Observation`. Its package floor is `macOS 27.0`
  (`MenuBarModel`, `ThawAX`, `ThawCapture` are all `.macOS(.v27)`); wiring it
  forces raising Sadoyo's whole app deployment target from 14.0 to 27.0 — a
  product-wide minimum-OS change, not a feature-local one.
- `PlatformRuntimeKit` (package `prk-bin`) has **no source**: its
  `Package.swift` is a `.binaryTarget` fetching a checksum-pinned,
  release-hosted `PlatformRuntimeKit.xcframework.zip` (v1.2.26, ~0.8 MB). It is
  Thaw's out-of-process, **code-signed privileged Mach-service** Accessibility
  runtime. Sadoyo is signed by a different identity; loading Thaw's Mach
  service from Sadoyo requires embedding + re-`codesign`ing that artifact and
  satisfying its designated requirement — a signing task, not a compile.
- MenuBarModel/ThawAXCore/PunktoEngine use **Swift regex literals**
  (`/^…/`). In the build toolchain used for this task they do not lex as regex
  (parsed as division), and the Swift 6 flag to enable them
  (`-enable-builtin-regex`) is no longer accepted. So the regex-heavy engine
  modules do not compile in this environment.
- External SwiftPM dependencies remain (swift-collections, swift-algorithms,
  swift-async-algorithms, swift-subprocess, ThawUI, Sparkle). `git clone` is
  unavailable in this environment (nested `.git` creation is denied); codeload
  tarball fetch works.

To finish the live engine a human/environment must supply: a toolchain where
Swift regex literals lex and swiftc reliably loads its standard library/module
cache, a code-signing identity to embed + sign Thaw's privileged
`PlatformRuntimeKit` Mach service, a macOS 27 target raise (product-wide), and
a macOS 27 GUI session with Accessibility + Screen-Recording grants to verify
snapping/tiling. None of that is achievable verifiably in this environment, so
the engine is deliberately left unwired (engineAvailable = false) rather than
simulated.
