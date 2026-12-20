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
