# 0036. Defi runs the vendored scrolling tiling window manager as a helper app

- Status: accepted
- Date: 2026-12-25
- Context: The user asked to import Defi (github.com/qeude/Defi, a scrolling
  tiling window manager for macOS inspired by Niri) as a Sadoyo feature with
  its own settings page and an enable switch, reusing its code directly, for
  private use and learning. Defi is a full menu-bar app (~230 Swift files): a
  daemon (`@main` SwiftUI app with a Settings scene and menu bar item), a CLI,
  and eight library modules. Its `DefiMacOS`/`DefiIPC` modules use the
  `Synchronization` framework (`Atomic`/`Mutex`), which requires macOS 15,
  while Sadoyo ships for macOS 14.0 and its static modules cannot have a
  higher deployment target than the app linking them.
- Decision: Vendor Defi verbatim under `ThirdParty/Defi/Sources` (all eight
  modules plus the daemon and CLI) together with its only dependency,
  dduan/TOMLDecoder 0.4.5, under `ThirdParty/Defi/TOMLDecoder`. `build.sh`
  compiles the macOS 14-compatible subset (TOMLDecoder, DefiModel, DefiCore,
  DefiConfig) as static modules linked into Sadoyo, and builds the complete
  Defi set at macOS 15.4 into a signed helper app bundle staged at
  `Contents/Helpers/DefiDaemon.app` (plus the `defi` CLI beside it), using
  upstream's `Support/Defi-Info.plist` with the bundle identifier rewritten
  to `$APP_BUNDLE_ID.defi` so the helper's Accessibility/Input Monitoring
  grants are its own. The helper is a real LSUIElement app, so the daemon,
  its menu bar item, its Settings scene and its TCC prompts behave exactly
  as upstream.
- Sadoyo glue: `AppFeature.defi` (opt-in, off by default) with one binding,
  `DefiService.syncWithPreferences()`, which starts or stops the helper app
  and seeds `~/.config/defi/config.toml` from the bundled upstream example
  on first start. The settings page (`SettingsPage.defi`) edits the shared
  config through the vendored DefiConfig model for validation and a
  line-based editor (`DefiConfigEditor`) that preserves comments, `[[rules]]`
  tables and hand-written keybindings; the helper watches the file and
  reloads. The helper's own menu bar item opens Defi's full settings UI.
  Defi's settings strings are translated for English and Simplified Chinese;
  other locales fall back to English.
- Consequences: Enabling Defi gives the full upstream window manager, not a
  reimplementation. The helper needs its own Accessibility and Screen
  Recording grants. Upstream updates are a re-vendor of `ThirdParty/Defi`
  plus a rebuild; the vendored sources are otherwise untouched.

Vendored-code patches (Swift 6.4 / Xcode SDK 27 toolchain, marked
"Sadoyo patch" in the source): explicit `self.` captures in
`AXFrameCoordinatorWrites`, `MacOSPlatform+WindowOpening`,
`DaemonConfiguration`, `DaemonDesktopReconciliation` and `DaemonOverview`;
`@MainActor` hops in `OnboardingState` default closures; and a `Regex`
construction in `SupportPrompt` (Swift forbids `<!--` in regex literals).
The daemon builds with `-module-name DefiDaemon -swift-version 5` to match
its SwiftPM target identity.
