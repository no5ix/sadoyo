# 0031. OpenClip runs the vendored selection-action engine inside Sadoyo

- Status: accepted
- Date: 2026-12-17
- Context: The user asked to import the OpenClip app (github.com/ganeshmshetty/openclip,
  a Swift clipboard/selection action bar) as a Sadoyo feature with its own settings
  page and an enable switch, reusing its Swift code directly, for private use and
  learning. OpenClip is a full menu bar app (~69k lines): its own NSApplication
  entry, status item, main menu, updater, permission windows, onboarding, and seven
  external package dependencies (OpenSelection, KeyboardShortcuts, SDWebImage,
  SDWebImageSVGCoder, SDWebImageSwiftUI, Sparkle, plus MarkdownUI). Sadoyo owns the
  process, the menu bar, the app identity, and the permission flow, and its build
  is a single `swiftc` invocation with no SwiftPM.
- Decision: Vendor OpenClip's whole source tree (plus OpenSelection 2.16.10 and
  KeyboardShortcuts 3.1.0) under `ThirdParty/OpenClip` and compile it as five
  static modules (`OpenSelection`, `KeyboardShortcuts`, `Core`, SDWebImage shims,
  `OpenClip`) in `build.sh`, mirroring the VV/Sill pattern (ADR 0029). OpenClip's
  app entry (OpenClipApp, AppDelegate, StatusBarController) and Sparkle's
  AppUpdateManager are excluded; a Sadoyo-authored composition root inside the
  vendored `OpenClip` module, `OpenClipEmbeddedEngine`
  (`ThirdParty/OpenClip/Bridge`), boots the same runtime (popup, selection
  monitor, capture, hotkeys, action coordinator, extensions) and exposes
  startup/shutdown/triggerPopup/preferencesRootView. `OpenClipService`
  (`Sources/Vorssaint/Services/OpenClip`) is the single owner bound in
  `FeatureRuntime.bindings[.openClip]`; the hub feature `.openClip` is
  opt-in (`.clipboardFiles` group) and `DefaultsKey.openClipEnabled` is its one
  switch. The settings page (`UI/Settings/OpenClipSettings.swift`) shows the
  switch, Sadoyo permission rows, and embeds OpenClip's own `PreferencesView`.
  SDWebImage* is replaced by tiny Sadoyo shims (only `SDImageSVGCoder`/
  `SDImageCodersManager` are called), MarkdownUI by a plain-text patch of
  `ResultMarkdownBody.swift`, and Sparkle by a stub `AppUpdateManager`.
  `AppFilter.swift` gains Sadoyo's bundle identifiers in its self-exclusion list
  so the popup never targets the host app. Core/OpenClip/OpenSelection compile in
  Swift 6 language mode (as upstream); KeyboardShortcuts in mode 5 with small
  isolation patches. The engine keeps its own configuration (the `~/.openclip`
  tree, its settings-store keys in the app's defaults domain, its `com.openclip.app`
  keychain service): Sadoyo's `Defaults` keys carry only the enable switch.
- Consequences: Nearly the entire upstream implementation is reused; upstream UI
  strings fall back to their English catalog keys in-process (OpenClip's
  `.xcstrings` are not compiled into the Sadoyo bundle), Sadoyo strings follow
  the 15-locale `FeatureStrings` pattern, and the embedded preferences show
  English text. OpenClip's own update, login-item, deep-link, and onboarding
  flows are not wired: the host app owns those, and the About tab reports
  updates as unavailable. The engine's Accessibility observer, hotkey
  registration, and popup windows run inside Sadoyo, so granting Sadoyo
  Accessibility is what arms the feature. The AGPL-3.0 upstream is vendored
  under `ThirdPartyNotices/OpenClip-NOTICE.txt`; the repo (GPL-3.0-or-later) is
  now only fit to run under the same private-use terms the user chose for it,
  and distribution of builds containing OpenClip triggers AGPL-3.0 source
  obligations recorded in that notice.
- Related code: `ThirdParty/OpenClip`, `Sources/Vorssaint/Services/OpenClip/`,
  `Sources/Vorssaint/UI/Settings/OpenClipSettings.swift`,
  `Sources/Vorssaint/UI/Settings/OpenClipMenuBarController.swift`,
  `Sources/Vorssaint/Core/OpenClipStrings.swift`, `Tests/OpenClipFeatureTests.swift`,
  `ThirdPartyNotices/OpenClip-NOTICE.txt`, `build.sh` (`build_openclip_modules`).
- Supersedes: none.
