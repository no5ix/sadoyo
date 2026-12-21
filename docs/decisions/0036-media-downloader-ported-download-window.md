# 0036. Media Downloader is the standalone app's window and logic, ported into Sadoyo

- Status: accepted
- Date: 2026-12-21
- Context: The user asked to import the MediaDownloader app
  (github.com/pixel-point/media-downloader, a SwiftPM macOS app: a
  Spotlight-style download window that drives the `yt-dlp` and `ffmpeg`
  command line tools, with a local history, thumbnails, and a video trim
  panel) as a Sadoyo feature with its own settings page and an enable
  switch, reusing its Swift code directly, for private use and learning.
  The standalone app is small (~4k lines), has no third-party Swift
  dependencies, owns its `NSApplication` entry, its own settings window,
  its own Sparkle-free GitHub updater, and a process-wide keyboard router
  singleton. Sadoyo owns the process, the menu bar, the app identity, the
  permission flow, and app updates, so none of those may be imported.
- Decision: Port the app's window, views, model and engines into
  `Sources/Vorssaint/Services/MediaDownloader` and
  `Sources/Vorssaint/UI/MediaDownloader`, namespaced `MediaDownloader*`,
  and bind them to one hub feature. `MediaDownloaderService` is the single
  owner, bound in `FeatureRuntime.bindings[.mediaDownloader]` to
  `syncWithPreferences()`: installing the opt-in `.tools` feature and
  turning `DefaultsKey.mediaDownloaderEnabled` on registers the Carbon
  show-window shortcut (signature `MDLR`, on the event dispatcher target
  per Sadoyo's hotkey discipline) and arms the window; off unregisters the
  shortcut, closes the windows, and runs nothing. The download (`yt-dlp`
  actor), the trim exporter (`ffmpeg` actor), the thumbnail generator, the
  history store, the dependency checker, the clipboard write, the URL
  validator, the keyboard history viewport and the timeline control are the
  original implementations with the original argument lists (including the
  accurate libx264 re-encode trim). The standalone app's own app delegate,
  settings window and GitHub `UpdateChecker` are not ported: Sadoyo owns
  the app, the settings page (`UI/Settings/MediaDownloaderSettings.swift`,
  page `.mediaDownloader`), and updates. The app's two in-window shortcuts
  (Return copies, Command-Return opens trim) keep the original
  keyCode/modifier store and the original recorder, ported as
  `MediaDownloaderShortcutRecorder`; the show-window key is a Sadoyo
  `GlobalShortcut` (role `.mediaDownloader`, default ⌘⇧6) recorded with
  Sadoyo's recorder. The window keeps the original spotlight behavior in
  Sadoyo's accessory app: it shows on the shortcut, the settings page's
  Open button, and it orders out when Sadoyo is no longer frontmost, like
  the standalone app hid its window on resign. Every window string follows
  the `FeatureStrings.mediaDownloader(_:)` catalog in all 15 languages, so
  the localization contract covers the ported UI.
- Consequences: Nearly all of the standalone app's user-facing behavior is
  reused verbatim, and the feature is fully governed by Sadoyo's feature
  hub, settings, shortcuts and localization rules. The download window
  needs the Downloads-folder TCC grant, asked at the moment a download
  writes there; `yt-dlp` and `ffmpeg` stay external tools the user
  installs (the feature detects them, shows the ported setup window when
  they are missing, and offers the install-prompt copy), so the feature
  ships no binary dependency. The history, thumbnails and trim exports
  live under `~/Library/Application Support/Sadoyo/MediaDownloader`.
  Because the window answers keys through `NSWindow.sendEvent` routed to
  the service's keyboard router, the ported window never installs a global
  event tap; only the Carbon show-window shortcut is global. See
  [0031](0031-openclip-vendored-selection-engine.md) for the vendored
  precedent this port mirrors at a smaller scale.
