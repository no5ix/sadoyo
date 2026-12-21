# 0036. OpenGestures runs the vendored trackpad gesture engine inside Sadoyo

- Status: accepted
- Date: 2026-02-06
- Context: The user asked to import the OpenGestures app
  (github.com/01wil/OpenGestures, a Swift trackpad gesture engine: raw
  MultitouchSupport contacts, per-device gesture recognition, a config-file
  binding table, and an action runner, ~9k lines) as a Sadoyo feature with
  its own settings page and an enable switch, reusing its Swift code
  directly, for private use and learning. OpenGestures is a full menu bar
  app: its own NSApplication entry, status item, settings window, onboarding,
  GitHub self-updater, Accessibility regrant flow, and a fixture recorder.
  Sadoyo owns the process, the menu bar, the app identity, and the permission
  flow. OpenGestures opens its own MultitouchSupport device registrations,
  which Sadoyo forbids for features (ADR 0017: one relay listener fans the
  contact stream out, and a second listener that stops a device cuts the
  other features off).
- Decision: Vendor OpenGestures' whole SwiftPM source tree under
  `ThirdParty/OpenGestures` and compile it as eight static modules
  (`Model`, `Recognizer`, `Config`, `Windows`, `Actions`, `CMultitouch`,
  `MultitouchBridge`, `AppCore`, `OpenGestures`) in `build.sh`, mirroring
  the VV/Sill (ADR 0029) and OpenClip (ADR 0031) pattern. OpenGestures' app
  entry (main, AppDelegate, StatusMenu, Onboarding, WhatsNew, Updater,
  Snapshot, WindowPresence) and `og-record` are excluded; a Sadoyo-authored
  composition root inside the vendored `OpenGestures` module,
  `OpenGesturesEmbeddedEngine` (`ThirdParty/OpenGestures/Bridge`), owns the
  AppModel (config store, watcher, approvals, engine) and exposes
  startup/shutdown/settingsRootView. The vendored `Engine` gains one seam
  (marked `Sadoyo:`): a `TouchFrameSource` protocol. When set, the engine
  takes frames from the host's single `MultitouchContactRelay` (its
  `OpenGesturesTouchSource` converts the relay's raw contact array with the
  vendored bridge's exact rules) and the vendored `MultitouchBridge` never
  opens the devices inside Sadoyo; the relay's listener protocol gained a
  device+timestamp delivery (default-forwarding to the legacy path, so the
  existing listeners are untouched) and a `multitouchDevicesRebuilt` hook
  for wake/hotplug, honouring ADR 0017. The engine's listen-only pressure
  tap for force clicks stays: a listening tap shares the system gesture
  stream and consumes nothing. `OpenGesturesService`
  (`Sources/Vorssaint/Services/OpenGestures`) is the single owner bound in
  `FeatureRuntime.bindings[.openGestures]`; the hub feature `.openGestures`
  is opt-in (`.mouseKeyboard` group) and `DefaultsKey.openGesturesEnabled`
  is its one switch. The settings page
  (`UI/Settings/OpenGesturesSettings.swift`) shows the switch, the
  Accessibility permission row, and embeds OpenGestures' own `SettingsRoot`
  (its sidebar, gesture lists, editor, general/permissions/about panes).
  The engine keeps its own configuration
  (`$XDG_CONFIG_HOME/opengestures/config.json` + `approved.json`): Sadoyo's
  `Defaults` keys carry only the enable switch.
- Consequences: Nearly the entire upstream implementation is reused, and the
  gesture editor, the approval gate for code-running actions, and the config
  file (hand-editable, watched, migrated) behave exactly as in the
  standalone app. OpenGestures' own UI inside the embedded pages stays
  English (upstream ships no catalogs); Sadoyo's own words follow the
  15-locale `FeatureStrings` pattern. The General pane's Launch-at-login
  switch drives Sadoyo's login item (`SMAppService.mainApp`), shared with
  Sadoyo's own login-item setting; the menu-bar-icon toggle, the updater,
  the onboarding, and the regrant flow are removed (the host owns them).
  Gesture actions post CGEvents, run scripts, AppleScripts, Shortcuts, and
  open URLs as the user, gated by OpenGestures' own approval fingerprints,
  under Sadoyo's Accessibility grant: granting Sadoyo Accessibility is what
  arms the feature, exactly like the trackpad features before it. The
  GPL-3.0-or-later upstream is vendored under
  `ThirdPartyNotices/OpenGestures-NOTICE.txt`; distribution of builds
  containing OpenGestures triggers GPL-3.0 source obligations recorded in
  that notice.
- Related code: `ThirdParty/OpenGestures`, `Sources/Vorssaint/Services/OpenGestures/`,
  `Sources/Vorssaint/UI/Settings/OpenGesturesSettings.swift`,
  `Sources/Vorssaint/Core/OpenGesturesStrings.swift`,
  `Sources/Vorssaint/Services/Input/MultitouchContactRelay.swift`,
  `Tests/OpenGesturesFeatureTests.swift`, `ThirdPartyNotices/OpenGestures-NOTICE.txt`,
  `build.sh` (`build_opengestures_modules`).
- Related decisions: 0017 (one MultitouchSupport listener), 0029, 0031, 0033.
