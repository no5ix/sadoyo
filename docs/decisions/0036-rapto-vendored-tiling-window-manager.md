# 0036. Rapto runs the vendored tiling window manager inside Sadoyo

- Status: accepted
- Date: 2026-12-21
- Context: The user asked to import Rapto (github.com/LevkaDev/Rapto, a tiling
  window manager: layouts, automatic tiling, drag-to-snap, window groups, the
  Desktops Bar, Window Flow, workspaces, and global keyboard shortcuts) as a
  Sadoyo feature with its own settings page and an enable switch, reusing its
  Swift code directly, for private use and learning. Rapto is a full SwiftUI
  menu-bar app (~129 Swift files): its own @main, MenuBarExtra scene, menu,
  onboarding windows, Sparkle self-updater, bundled `rapto` CLI over a Unix
  socket, `rapto://` deep links, AppleScript sdef, and login item. Its Xcode
  project targets macOS 26 with SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor;
  Sadoyo's build is plain swiftc invocations targeting macOS 14. Sadoyo owns
  the process, the menu bar, the app identity, and the permission flow, and
  already ships its own window-layout features (Window Layout, Maximize,
  Switcher) that the user explicitly asked to leave untouched: Rapto's runtime
  is imported beside them, not merged into them.
- Decision: Vendor Rapto's app target under `ThirdParty/Rapto/Rapto` verbatim
  except the documented exclusions: RaptoApp.swift (the @main entry,
  MenuBarExtra, MenuBarView, OverlayCoordinator, RaptoAppDelegate),
  CLI/main.swift, Services/UpdaterManager.swift (its class lives entirely
  behind `#if canImport(Sparkle)`; Sparkle is not vendored), Info.plist, the
  entitlements, the sdef, and the asset catalog (the named images it holds
  are referenced only by the excluded menu-bar label). A Sadoyo-authored
  composition root, `RaptoEmbeddedEngine` (`ThirdParty/Rapto/Bridge`),
  replaces the app entry: Rapto has no start API (constructing `AppState` IS
  the start) and its own Pause is the quiesce path, so the engine maps
  enable onto "create AppState once, resume" and disable onto "pause", and
  the Bridge supplies the two symbols the excluded entry owns: a no-update
  `UpdaterManager` stub (same shape as OpenClip's AppUpdateManagerStub) and a
  minimal `RaptoAppDelegate` so AppState's init compiles. `RaptoService`
  (`Sources/Vorssaint/Services/Rapto`) is the single owner bound in
  `FeatureRuntime.bindings[.rapto]`; the hub feature `.rapto` is opt-in
  (`.tools` group, beside VV and TailRemote) and `DefaultsKey.raptoEnabled`
  is its one switch. The settings page
  (`UI/Settings/RaptoSettings.swift`) shows the switch, Sadoyo permission
  rows, Rapto's own pause/resume, and embeds Rapto's own `SettingsView` (all
  nine tabs) via the engine, the same embedding shape as OpenClip and
  TailRemote. Sadoyo's menu nests a Rapto submenu (status, open settings,
  pause/resume) like the OpenClip submenu. Compile flags match the upstream
  project: `build.sh` compiles the module (`build_rapto_modules`) with
  `-swift-version 5 -default-isolation MainActor`. Because upstream targets
  macOS 26, every macOS-26-only API is guarded with a `Sadoyo:` patch at
  each site: NSGlassEffectView (DragSnapPreviewWindow, DragSnapLayoutPicker,
  WindowSwitcher) and the `.glass`/`.glassProminent` button styles and
  `.glassEffect` (OverlayView, ZoneCreatorView, GridTemplatePicker,
  VisualEffectView) fall back to Rapto's own neumorphic/fallback surfaces
  through shims in `Bridge/MacOSCompat.swift`. The onboarding clips and the
  flat-name bundle files Rapto's About/What's New tabs read
  (`RELEASE_NOTES.md`, `THIRD_PARTY_NOTICES.md`, `LICENSE`) ship in
  `Resources/Rapto` and are copied into Contents/Resources. Rapto keeps its
  configuration in its own stores (the host's defaults domain under Rapto's
  own key names, and `~/Library/Application Support/Rapto`), not in Sadoyo's
  `DefaultsKey` set, exactly like the other vendored engines.
- Consequences: The tiling runtime, Desktops Bar, Window Flow, and Rapto's
  hotkeys coexist with Sadoyo's own window features; nothing is merged, and
  Sadoyo's permission portal reports Accessibility + Screen Recording for
  `.rapto`. The runtime shares this app's defaults domain, so Rapto's plain
  key names (`windowGap`, `showsSpaceBar`, …) live beside Sadoyo's. The
  Desktops Bar and Window Flow draw as Rapto's native macOS 26 surfaces only
  on macOS 26; on the app's macOS 14 floor Rapto's neumorphic/fallback
  chrome draws them. Rapto's own onboarding window opens on first enable.
  The Sparkle updater, the bundled CLI, `rapto://`, and AppleScript stay
  excluded: Sadoyo owns updates and its menu routes the page.
  See ThirdPartyNotices/Rapto-NOTICE.txt.
- Verified: `./build.sh` (module + app + bundle), `./build.sh --test`
  (RaptoFeatureTests in the feature suite), and `build/stage/Sadoyo.app`
  launch with the feature enabled on the test Mac. Window-arranging
  behavior, the Desktops Bar, and Window Flow previews were checked in the
  running Release app; Spaces and display arrangements beyond the test Mac
  were not.
