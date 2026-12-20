# 0033. TailRemote runs the vendored Tailscale remote-desktop host inside Sadoyo

- Status: accepted
- Date: 2026-12-17
- Context: The user asked to import the TailRemote Mac client (github.com/LewisOrton/
  tailremote, a remote-desktop host that serves the Mac’s screen to browsers over
  Tailscale, the LAN, and share links) as a Sadoyo feature with its own settings
  page and an enable switch, reusing its Swift code directly, for private use and
  learning. TailRemote is a full macOS app (~20k Swift lines): its own NSApplication
  entry, status item, CLI, login item, self-updater, AppKit hub window, media
  engine, Tailscale access layer, privileged input daemon, virtual-display helper,
  and a pure-C WebRTC-style stack (tailrtc) that needs Mbed TLS for DTLS/SRTP.
  Sadoyo owns the process, the menu bar, the app identity, and the permission
  flow, and its build is plain swiftc/clang invocations with no SwiftPM.
- Decision: Vendor the macOS client under `ThirdParty/TailRemote` mirroring the
  upstream repository layout (macos/Sources/TailRemote, CTailRTC, VirtualDisplay,
  tailrtc, shared/transfer_pacer.h) so upstream’s relative-path C wrappers compile
  unchanged, and ship the web viewer from `Resources/TailRemoteWeb`. Compile it in
  `build.sh` (`build_tailremote_modules`) as a `TailRemote` static module (Swift 5
  mode, `-DTAILREMOTE_RELEASE_APP`) over libtailrtc.a + libvirtualdisplay.a, with
  the minimal Mbed TLS built by upstream’s own script (downloaded, SHA-256 pinned,
  cached in the ignored tailrtc/.deps; cmake required). Excluded: App.swift (the
  @main entry, status item, login item), CLI.swift, UITestHarness.swift,
  RTCAudioDeviceSupport (WebRTC test path only), the MiniQr/TailOpus
  implementations (Windows/Linux only), packaging, and the release scripts.
  The vendored sources are verbatim apart from the Sadoyo fixes listed
  in 0035 (`ThirdParty/TailRemote/macos/Sources/TailRemote/Platform/SessionGate.swift`
  is Sadoyo-authored). A Sadoyo-authored composition root,
  `TailRemoteEmbeddedEngine` (`ThirdParty/TailRemote/Bridge`), replaces the app
  delegate: it boots HostController + HostHTTPServer (web root from the bundle,
  loopback port 17581, Tailscale Serve fronts https on 7443), the direct-LAN
  listener, the virtual-display restore, the tailnet recovery observers, and it
  hosts TailRemote’s own hub window and hub view controller.
  `TailRemoteService` (`Sources/Vorssaint/Services/TailRemote`) is the single
  owner bound in `FeatureRuntime.bindings[.tailRemote]`; the hub feature
  `.tailRemote` is opt-in (`.tools` group, beside VV) and
  `DefaultsKey.tailRemoteEnabled` is its one switch. The settings page
  (`UI/Settings/TailRemoteSettings.swift`) shows the switch, Sadoyo permission
  rows, tailnet status, and embeds TailRemote’s own `HubViewController` so the
  tailnet card, direct-share card, peers, language, and toggles all work as in
  the standalone app; the menu bar submenu routes to the page and to the hub
  window like the OpenClip submenu.
- Consequences: Nearly the entire upstream Mac client is reused. The feature is
  a server: booting it starts a localhost HTTP/WebSocket listener on a fixed
  port (17581), and with Tailscale installed and Serve configured the tailnet
  gets https on 7443; the direct path mints its own share token. The host
  streams the screen (Screen Recording) and injects input (Accessibility); the
  privileged lock-screen daemon, Sparkle-free updater checks, and login item of
  the standalone app are not wired (Sadoyo owns updates and launch). Tailscale
  itself is never bundled: the host uses the user’s own Tailscale app/CLI, and
  degrades to “Local only” plus direct LAN sharing without it. TailRemote keeps
  its own configuration store (~/Library/Application Support/TailRemote/
  settings.json) and its own 15-language UI catalog; Sadoyo’s Defaults keys carry
  only the enable switch. The build gains a clang step and a cmake/downloaded
  Mbed TLS dependency (cmake: `brew install cmake`). The AGPL-3.0 upstream is
  vendored under `ThirdPartyNotices/TailRemote-NOTICE.txt`: private, unconveyed
  builds carry no distribution obligations; conveying a build with this feature
  triggers AGPL-3.0 source obligations recorded in that notice.
- Related code: `ThirdParty/TailRemote`, `ThirdParty/TailRemote/Bridge`,
  `Sources/Vorssaint/Services/TailRemote/`,
  `Sources/Vorssaint/UI/Settings/TailRemoteSettings.swift`,
  `Sources/Vorssaint/UI/Settings/TailRemoteMenuBarController.swift`,
  `Sources/Vorssaint/Core/TailRemoteStrings.swift`,
  `Sources/Vorssaint/Core/FeatureCatalog.swift`,
  `Tests/TailRemoteFeatureTests.swift`, `Resources/TailRemoteWeb`,
  `ThirdPartyNotices/TailRemote-AGPL-3.0-LICENSE`,
  `ThirdPartyNotices/TailRemote-NOTICE.txt`, `build.sh`
  (`build_tailremote_modules`).
- Supersedes: none.
