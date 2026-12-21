# Architecture Guide

This document is a navigation map of the current repository, not a substitute for reading the implementation. Confirm paths and ownership against the branch being changed.

## Product and platform

Vorssaint is a native macOS application written primarily in Swift and SwiftUI/AppKit. The project targets macOS 14+ and Apple Silicon. It is organized as a source tree assembled by the repository's shell build system; it does not rely on an Xcode project for the authoritative build.

The installed application is **Sadoyo**, a fork that ships its own macOS
identity (`com.sadoyo.app`, Developer `com.sadoyo.app.dev`, display name and
executable `Sadoyo`) and is meant to be installed beside the original Vorssaint
(`com.vorssaint.utils`). The source tree, target and module names keep the
upstream naming; only the installed identity is Sadoyo's. See
[app identity](docs/app-identity.md) and
[ADR 0005](docs/decisions/0005-sadoyo-owns-its-bundle-identifier.md).

## Build and composition boundary

- `build.sh` is authoritative for source discovery, compiler flags, generated resources, helper/adapter compilation, app-bundle assembly, signing, staging, installation, and test execution.
- `Package.swift` provides Swift Package Manager/editor indexing support. It does not assemble or sign the production app bundle.
- `Sources/Vorssaint` contains the main app source.
- `ThirdParty/VV` vendors the macOS host of the open-source Sill project (its
  `StreamProtocol`, `SillAudio`, and `SillHost`/`SillHostCore` modules) for the
  VV remote-control feature. `build.sh` compiles the three as static libraries
  under one shared Swift package name (`sadoyo-vv`) and links them into the app
  and test binaries, so the flat `Vorssaint` namespace never merges with the
  host's and the app can reach the host's `package`-scoped API. The sources are
  kept verbatim; see `docs/decisions/0029-vv-vendored-sill-macos-host.md` and
  `ThirdPartyNotices/Sill-NOTICE.txt`.
- `NowPlayingAdapter` contains the separately compiled Now Playing adapter loaded by the app.
- `FanControlHelper` contains the privileged/helper-side fan-control executable.
- `Resources` contains app resources, metadata, signing entitlements, and bundled assets.
- `Tests` contains the project's custom test harness and behavior tests. The test executable compiles a selected source set; passing tests alone does not prove the complete app bundle builds.
- `Tools` contains development, generation, signing, and maintenance scripts. Inspect each tool before invoking it.

## Main source layers

The principal source folders are:

| Path | Responsibility |
|---|---|
| `Sources/Vorssaint/App` | Application lifecycle, AppDelegate, status-item orchestration, runtime wiring, and app-level coordination |
| `Sources/Vorssaint/Core` | Shared types, feature catalogs, preferences/defaults, localization, common extensions, and cross-feature value models |
| `Sources/Vorssaint/Services` | Stateful services, OS integrations, data acquisition, command execution, adapters, and feature behavior |
| `Sources/Vorssaint/UI` | SwiftUI/AppKit presentation, panels, settings, menus, and reusable UI |
| `Sources/Vorssaint/Support` | Diagnostics and supporting infrastructure; inspect the concrete subtree before assigning ownership |
| `Sources/HIDEventSystem`, `Sources/VMStatisticsCompat` | System-library compatibility/module boundaries used by the Swift target |
| `ThirdParty/VV` | Vendored Sill macOS host (screen capture, encode, network doors, input injection, virtual display), compiled as separate `-package-name` modules for the VV feature; owned in-app by `Services/VV/VVService` |

Feature-specific code may span Core, Services, UI, App, and Tests. A directory name alone does not establish ownership. Trace call sites and lifecycle wiring before changing a subsystem.

## Runtime and state flow

A common feature flow is:

1. A feature catalog or preference determines whether a capability is enabled and available.
2. App/runtime coordination wires the service and its lifecycle.
3. A service obtains system or application data and owns ongoing state or commands.
4. Support/model code expresses decisions that can be tested independently.
5. UI observes that state and sends user intent back through the owning service.
6. Permission and availability checks guard every relevant entry point, not just the visible button.

Not every feature follows exactly this sequence. Inspect the actual feature before imposing this pattern.

## Important cross-cutting boundaries

### Feature catalog and lifecycle
Feature availability, installation/enablement, preferences, and optional background work are coordinated through the feature catalog/runtime. New optional work should stop when its feature is disabled. Follow existing backup and migration patterns for preferences.

### Preferences and localization
Shared defaults and migrations live in Core. User-facing strings use the repository's localization conventions and locale collection. Update every required locale and its tests; do not hardcode visible copy in views.

### Application identity and coexistence

`Sources/Vorssaint/Core/AppIdentity.swift` owns the installed identity: this
build's bundle identifier, both Sadoyo variants, the neighbour identifiers of
the original Vorssaint, the protected domains, the notification namespace, and
the fan daemon identifier derivation. macOS scopes a notification's click
target, TCC grants, the preferences domain, the login item, a LaunchDaemon label
and the Launch Services registration to the bundle identifier, so the identity
is a cross-cutting boundary, not a resource: `Info.plist` and `build.sh` must
agree with it, and `Tests/AppIdentityTests.swift` fails when they drift. A
bundle identifier change orphans existing TCC grants.

Every feature that enumerates running apps, cleans Library data, or installs a
new bundle checks the identity before acting: Dock click taps, Quit all, the
junk cleaner, the uninstaller, App Updates, the self-updater (which refuses a
bundle whose `CFBundleIdentifier` is not the running app's) and
`build.sh --install`.
The Uninstaller's Settings page is a two-pane page (`UI/Uninstall/UninstallerView.swift`):
`UninstallerAppList` owns the installed-app list on the left, and `AppUninstaller`
still owns the scan, the selection, the results and the removal. The scan and the
roster read the Spotlight index for what it can answer and run independent steps
in parallel, keeping the direct reads as fallbacks; see
[0029](docs/decisions/0029-the-app-roster-and-uninstaller-scan-read-the-spotlight-index-first.md).

### macOS permissions and signing
Permissions are tied to bundle identity and signing state. Release and Developer variants have different bundle identifiers and separate TCC grants. Consult `docs/PERMISSIONS.md`, `CONTRIBUTING.md`, and `docs/TROUBLESHOOTING.md` before changing entitlements, prompts, signing, or permission detection.

### VV remote-control host
VV runs the vendored Sill macOS host (screen capture, HEVC encode, network doors, input injection, virtual display) inside Sadoyo so the Sill iOS client can pair and drive this Mac. `VVService` (`Services/VV`) is the single owner: it builds the host's `StreamCoordinator` the way Sill's own app does and starts/stops it, and it is bound in `FeatureRuntime.bindings[.vv]` to `syncWithPreferences()`, the one-binding-per-feature rule, so `syncAtLaunch()` starts the server on launch when the `.vv` feature is installed and its `vvEnabled` switch is on, and nothing about the host runs before the feature is installed. The host is a `.tools` hub feature, opt-in, and needs Screen Recording, Accessibility, Microphone, and local-network/Bonjour advertising (`_sill._tcp`). The vendored modules stay a separate namespace compiled under a shared `-package-name`; do not move their files into `Sources/Vorssaint`. See [0029](docs/decisions/0029-vv-vendored-sill-macos-host.md).

### OpenClip selection engine

OpenClip runs the vendored OpenClip engine (global selection monitor, floating action popup, copy/paste/cut actions, search palette, custom actions, extensions, OCR capture, AI actions) inside Sadoyo. `OpenClipService` (`Services/OpenClip`) is the single owner: it boots the engine through `OpenClipEmbeddedEngine` (`ThirdParty/OpenClip/Bridge`), the vendored-side composition root that replaces OpenClip's own app delegate, and it is bound in `FeatureRuntime.bindings[.openClip]` to `syncWithPreferences()`, the one-binding-per-feature rule, so `syncAtLaunch()` boots the monitors on launch when the `.openClip` feature is installed and its `openClipEnabled` switch is on, and nothing about the engine runs before the feature is installed. The engine is a `.clipboardFiles` hub feature, opt-in, and needs Accessibility (reading selections, simulating paste) and Screen Recording (text capture/OCR). The vendored modules (`ThirdParty/OpenClip`: Core, OpenClip, OpenSelection, KeyboardShortcuts, Sadoyo shims) stay a separate namespace compiled as static libraries by `build.sh` in Swift 6 mode; do not move their files into `Sources/Vorssaint`. OpenClip's own preferences view is embedded on the OpenClip settings page, and the engine keeps its configuration in its own store (the `~/.openclip` tree and the defaults domain), not in Sadoyo's `DefaultsKey` set. See [0031](docs/decisions/0031-openclip-vendored-selection-engine.md).

### TailRemote remote-desktop host

TailRemote runs the vendored TailRemote Mac client (a remote-desktop host that serves the Mac\u2019s screen to browsers over Tailscale, the LAN, and share links: the HTTP/WebSocket host, the pure-C TailRTC media transport, the peer/tailnet discovery, wake-on-LAN, and the AppKit hub UI) inside Sadoyo. `TailRemoteService` (`Services/TailRemote`) is the single owner: it boots the host through `TailRemoteEmbeddedEngine` (`ThirdParty/TailRemote/Bridge`), the vendored-side composition root that replaces TailRemote\u2019s own app delegate (the @main entry, status item, CLI, login item, and updater checks stay excluded), and it is bound in `FeatureRuntime.bindings[.tailRemote]` to `syncWithPreferences()`, the one-binding-per-feature rule, so `syncAtLaunch()` boots the listener on launch when the `.tailRemote` feature is installed and its `tailRemoteEnabled` switch is on, and nothing about the host runs before the feature is installed. The host is a `.tools` hub feature, opt-in, and needs Screen Recording (streaming the screen) and Accessibility (applying remote input); booting it starts a localhost listener on TailRemote\u2019s fixed port, and with Tailscale installed the tailnet is fronted over HTTPS via Tailscale Serve. The vendored tree (`ThirdParty/TailRemote`: the Swift host, CTailRTC + tailrtc C, the VirtualDisplay helper, shared header, and Sadoyo\u2019s Bridge) keeps the upstream repository layout so upstream\u2019s relative-path C wrappers compile unchanged, and stays a separate namespace compiled as static libraries by `build.sh` (plus the Mbed TLS download step, cmake required); do not move its files into `Sources/Vorssaint`. TailRemote\u2019s own hub view controller is embedded on the TailRemote settings page, and the host keeps its configuration in its own store (`~/Library/Application Support/TailRemote/settings.json`), not in Sadoyo\u2019s `DefaultsKey` set. The vendored tree carries a small set of Sadoyo fixes for the locked-session and LAN-lifecycle boundaries (no display wake into a locked console, a self-healing direct/LAN listener after sleep, and a valid-token-first direct auth order), marked `Sadoyo:` at each site and recorded in [0035](docs/decisions/0035-tailremote-locked-session-and-direct-listener-lifecycle.md). See [0033](docs/decisions/0033-tailremote-vendored-remote-desktop-host.md).

### OpenGestures trackpad engine

OpenGestures runs the vendored OpenGestures trackpad gesture engine (raw MultitouchSupport contacts, per-device recognition, the config-file binding table, and the action runner) inside Sadoyo. `OpenGesturesService` (`Services/OpenGestures`) is the single owner: it boots the engine through `OpenGesturesEmbeddedEngine` (`ThirdParty/OpenGestures/Bridge`), the vendored-side composition root that replaces OpenGestures’ own app delegate (the @main entry, status item, onboarding, and updater stay excluded), and it is bound in `FeatureRuntime.bindings[.openGestures]` to `syncWithPreferences()`, the one-binding-per-feature rule, so `syncAtLaunch()` boots recognition on launch when the `.openGestures` feature is installed and its `openGesturesEnabled` switch is on, and nothing about the engine runs before the feature is installed. The engine is a `.mouseKeyboard` hub feature, opt-in, and needs Accessibility (controlling windows, posting the keys and clicks gestures run). Its frames come from the app’s one MultitouchSupport listener, not from the vendored bridge opening devices: the engine’s one `Sadoyo:` seam, `TouchFrameSource`, is fed by `OpenGesturesTouchSource`, a `MultitouchContactRelay` subscriber that converts the relay’s raw contact array with upstream’s own rules, and the relay’s listener protocol carries the device address and frame time (default-forwarding keeps the legacy listeners untouched) and announces wake/hotplug rebuilds so the engine drops per-device state (ADR 0017). The engine’s own force-click pressure tap stays listen-only, which shares the system gesture stream without consuming it. The vendored modules (`ThirdParty/OpenGestures`: Model, Recognizer, Config, Windows, Actions, CMultitouch, MultitouchBridge, AppCore, OpenGestures, and Sadoyo’s Bridge) stay a separate namespace compiled as static libraries by `build.sh` in Swift 6 mode; do not move their files into `Sources/Vorssaint`. OpenGestures’ own settings content is embedded on the OpenGestures settings page, and the engine keeps its configuration in its own store (`$XDG_CONFIG_HOME/opengestures/config.json` plus `approved.json`), not in Sadoyo’s `DefaultsKey` set. See [0036](docs/decisions/0036-opengestures-vendored-trackpad-gestures.md).

### System and hardware integrations
Services wrap macOS APIs, IOKit/CoreAudio/Accessibility/Apple Events and other low-level interfaces as needed. Keep unsafe or privileged operations behind the existing service/helper boundaries. Include model and environment evidence for sensor/hardware changes.

The keyboard's input source is owned by the Text Input Source Service, wrapped once in `InputSourceSelection` (reading the current source, listing the selectable ones, selecting one by its stable id) and shared by every feature that moves it. Remember Input Source Per App is the one feature that moves it on the user's behalf, and it is split in two: `InputSourceMemoryService` owns the watching (`NSWorkspace.didActivateApplicationNotification`, `kTISNotifySelectedKeyboardInputSourceChanged`), the selection, and the stored map, while `InputSourceMemoryMachine` owns every decision and touches nothing outside itself. Applications are identified by bundle identifier (or bundle path when there is none) and sources by their TIS ids, never by display names, window titles, or document names. The system's change notification says only *that* the source changed, so attribution is the machine's one request in flight plus a grace period for a request the user abandoned; a change that cannot be matched to an application is never written to one. No permission is asked for this feature. See [0007](docs/decisions/0007-per-app-input-source-memory.md).

The `UserKeyMapping` HID property is one system-wide table, not a per-process setting, and two features write it: Super Key's Command remap and the global Vim keyboard's four left-hand remaps. `SuperKeySupport` owns the vocabulary (`mappingProperty`, `mappingArgument`, `parseMappings`, `mappingsMatch`, the HID usage ids) and both features go through it; a feature adds its own rows to the parsed table and removes only its own rows, and a table it does not recognize is refused rather than overwritten. The mapping write is serialized on its own queue with a generation guard and read back before it is reported as applied, and the escape chord that clears the table is fixed and reserved so no binding can take the way out. The table outlives the process, so its switch is presented as a system-wide change, not as an app-local toggle. See [0016](docs/decisions/0016-the-vim-keyboard-shares-one-global-key-mapping-table.md).

Synthetic input has two boundaries. A keystroke a feature sends is posted as a `CGEvent` at `.cghidEventTap` with the modifier flags of the binding, and a character is sent with a Unicode payload only when the action *is* a character; a feature never forces a character string onto a motion event, because that changes what the receiving application sees. Reading another application's selection means copying on the user's behalf, so the pasteboard is snapshotted as items plus `changeCount`, the change is treated as the feature's only when the count moved, and the snapshot is restored on every path. A feature panel that must not steal focus is an `OverlayPanel` (nonactivating), which is what keeps a synthetic keystroke landing in the application the user was using. A paste aimed at a specific application is not left to that routing: the clipboard history panel presses the target's own Paste command over Accessibility (found by key equivalent, never by localized title) and falls back to a Cmd+V posted to the target's pid, because a nonactivating panel can hold the key window while the target's content has not taken keyboard focus back, and a keystroke posted at the HID tap then lands on the panel. Exactly one route runs per paste, and a batch delivers an item before it writes the next. That route is one shared insertion, `ClipboardPasteCommand.deliver`, used by Direct Dictation's "Insert into the app" and by every clipboard panel paste, and it never activates the target application: activation is a window-level request, so it ordered the target's other windows forward (a two-window Safari was raised by a paste). See [0023](docs/decisions/0023-a-panel-paste-is-delivered-to-the-application-not-to-the-keyboard-focus.md) and [0034](docs/decisions/0034-a-clipboard-paste-is-inserted-the-way-direct-dictation-inserts.md).

The trackpad's contact stream has one owner too. Finger counts and touch positions exist only in the private `MultitouchSupport` framework, and its callback registration is per device, so `MultitouchContactRelay` is the app's single listener: it owns the device list, the registration, the wake observer and the IOKit hotplug observers, and it fans every contact frame out to its listeners (the middle click's press and tap paths, the radial menu's four-finger tap, the three- and four-finger double taps). A feature subscribes while it wants frames and unsubscribes when it does not; no feature may register a callback of its own, because the listener that stops the devices stops the others with it. The system's own gesture stream (`CGEventType` 29, the `smartMagnify` and `rotate` events) is a separate source and belongs to `TrackpadGestureService`'s one event tap. A double tap is built out of two single taps, so a single-tap mode of the middle click or the radial menu stands down while a trackpad double tap owns the same finger count, and Settings says so on the rows that give way. See [0017](docs/decisions/0017-the-trackpad-contact-stream-has-one-listener.md).

### Now Playing and external applications
The Now Playing adapter and app-side services form a distinct boundary. Player identity, metadata, playback state, and command routing are separate concerns. Do not assume the system-wide Now Playing session represents every active player. Keep player identity stable and route commands to the specific source. Check the adapter and its tests before changing player discovery or control.

### Dynamic Island / Notch
The Dynamic Island spans service state, geometry, compact activity selection, dashboard composition, menu-bar entry points, and individual detail pages. Treat these as one navigation and sizing system: trace the request from its entry point through service routing to the rendered destination. Dynamic content must be measured consistently with the containing window. Preserve independent activity state and metric-detail routing.

A display-specific interaction must carry its originating display through action handling, navigation, and expansion: the page belongs to the display whose island or menu bar was used, and the primary display is never an automatic destination. An island window names its display to everything it draws (`\.notchPageDisplay` from `NotchMirrorModel.displayID`); a control standing in no island window — a reading's menu bar indicator such as RAM or DISK, drawn in every display's bar — names the display its click landed on (`MenuBarDisplayRouting`, accepted by `NotchService.pageDisplay(forMenuBar:)` where that display has an island to draw on). One page is open in the whole system: a page opened on another display closes the one that carried it, and no window moves. See [0004](docs/decisions/0004-a-page-opens-on-the-display-whose-island-was-used.md).

With the island on every display, each display owns a persistent island window and answers the pointer on its own display, and the open dashboard is one page in the whole system, drawn by the window of the display whose island was opened. Deliberate hover and click open the page on that display and close it where it was; passive pointer-following keeps its own restrictive gate and belongs to the pointer display choice alone. Every expanded page on that display closes when its pointer leaves the complete interactive region, at the configured close delay, whether it was opened by hover, by clicking the closed island, or by navigating inside another page. Only the explicit Keep Open pin (and an active modal/interaction already protecting the surface) holds it open. A page another display carries is not this display's to close. Each island answers the same hover preference: the whole dashboard, or the peek of the page's name, drawn at that display's own measure. Never move an island window between displays to change the page, and treat a page whose display has no window as closed. See [0002](docs/decisions/0002-one-island-per-display-one-page.md).

The hover lifecycle is one rule for every island window, stated once in `NotchIslandHover` and asked by `NotchService.syncHoverExitMonitoring` (the island's own window) and `NotchService.mirrorFollowsPointer` (each copy) alike. The rule answers when an island follows the pointer's moves, and it starts at the island's own *entry* - while a hover's deadline is waiting, while a press's suppression is held, while the island carries the open page, and while it shows the page's name. The following may never start from an exit report: an opening grows the island's surface under a pointer that has not moved, and a tracking area replaced under a stationary pointer reports no leaving at all, which is exactly the exit that closes a page. Alongside it, one deadline rule governs every island and it is the island's own: **a deadline an island started is kept until the pointer crosses the boundary** (`hover(_:)` and `mirrorHover(_:entered:)` both answer a report with the pointer's place, and keep the work item already waiting). A leaving is told more than once - the window's tracking area, then the moves that carry the pointer away, and a page that grew under a resting pointer replaces the area under it - so an island that cancelled its waiting work on every report cancelled the close its own leaving had asked for, and a page it opened never closed. Leaving is measured against the whole interactive surface - `NotchWindowHost.containsHover` asks the window's *destination* bounds, so the expanded panel and a peek are part of the region the pointer is inside, and a pointer that moves from the compact strip into the open page is not leaving. A display that goes away takes its deadline, its pointer state and its page with it.

The pointer's moves are read of every island at once: `NotchService.syncPointerWatching` arms **one pair of monitors for all the copies** - as the island's own window has its own pair - while a copy has something for the pointer to settle (`NotchService.watchesMirrors`, by the same `followsPointer` rule), and `NotchService.sweepPointer` asks each window where the pointer is, so a pointer reaching an island is that island's entry and leaving its whole region is its exit, answered only when it changes so no move restarts a deadline. One pair, not one per copy: AppKit hands a move to every monitor registered for moves, so a per-copy pair made the same move answer the same island twice, and the second answer took the first one's close back. The pointer is asked because a window's report is the thing that goes missing - the moves a window receives stop when the pointer crosses the transparent margin, passes into another display, or is handed to a tracking area replaced under it. A copy's window does report its entering and its leaving (measured on the built-in display and on two external ones); the island's own window is already read from the pointer in the states where its reports are known to fail, so the entry a copy cannot hear is never the door to its island, and a copy's own entering is what arms the watching.

Whether a page closes when the pointer leaves is answered by *why the island is open*, and that is answered once, at the opening: `NotchSupport.openedByHover(opening:wasOpenedByHover:takeFocus:)`, recorded by `NotchService.open` and nowhere else. The act that opened the island - a hover, or a click on the strip - owns the page, and a step inside the open page (a System Monitoring card's reading, a gallery tile, Explorer, the app panel, the whole dashboard, the pad, the clipboard, the shelf, the quick panel) keeps that answer while taking the keyboard for itself: `takeFocus` says who gets the keyboard, never who opened the island. So the page the pointer opened closes when the pointer leaves the whole interactive region, on every display, at the close delay the person chose, and a return over the delay takes the close back; a page a click opened stays, as the strip it was opened from stays. `NotchService.pinned` - the Keep Open in the page's quick-access row and in the island's menu - is the only state that outlasts the leaving, and it goes with the page: `collapse()` clears it, and `retireExpansion()` clears it with `openedByHover`, because a page whose window has gone is closed and a pin kept for it answers the hover of every island shut with nothing on screen to unpin. Opening a page is not a pin, and a card's click is not a pin. See [0006](docs/decisions/0006-a-page-the-pointer-opened-stays-the-pointers-page.md).

What the closed island shows is answered once, in `NotchService.stripContent` (`NotchStripContent`): the pair of activities, and whether the song is named between the wings. Every window of the island draws that content - `NotchView`, `NotchMirrorView`, and the strips - and no window's answer to the pointer and no display's width picks a different arrangement of it. `interactive` gates what a surface *does* under a pointer (its hover, its play and pause, its naming), never what it shows. Geometry, window frame, pointer state, and which window holds the one open page stay per display. See [0002](docs/decisions/0002-one-island-per-display-one-page.md).

The page's display is carried by the window that draws it, not by the pointer. Each island window names its own display to everything it draws - `NotchMirrorModel.displayID`, `NotchView(hostDisplayID:)`, and `EnvironmentValues.notchPageDisplay` - and every page-opening request names the display of the view that started it: the secondary-click menu, the header's way to the gallery, a dashboard card, a gallery tile, a strip, a page's own control, and the wheel. The island's menu is answered by `islandMenuActions(on:)`, which decides the display where the menu is built, so an item chosen after the pointer has travelled to another display still opens its page on the island the menu was opened on. `NotchService.destinationDisplay` resolves a request in one order: the display named, the display already carrying the page, the island's own. A keyboard move, a global shortcut, a service, or a notification that names no display therefore leaves the page where the person left it, and the primary display takes a page only when its own island was used. A new island view that opens a page must pass `on: pageDisplay`. See [0004](docs/decisions/0004-a-page-opens-on-the-display-whose-island-was-used.md).

A surface that stands in no island window and carries its place in its own geometry names its display from that geometry. A screenshot preview is the case: the capture records the area it took (`ScreenshotSelectionController.Capture.anchorRect`), `ScreenshotSupport.captureDisplayID` reads the display off it (the screen holding the captured area, the screen holding most of a region that crosses displays, the pointer's screen on an even split, and no display for an anchor that names no area, such as a clipboard or shelf picture), and `NotchSupport.capturePageDisplay` gives the page to that display where it has an island window and to the island's own display where it does not. The preview is then an ordinary page of that display: a copy's window draws it at that display's measure, and the preview's keyboard, clicks and pointer belong to the window that draws it (`capturePresentationWindow`, `ownsWindow`, `mirrorHover(_:entered:)`). Do not add a per-display copy of the preview, and do not move an island window to reach the capture's display. See [0009](docs/decisions/0009-a-capture-preview-opens-on-the-display-it-was-taken-on.md).

The Splash strip on the closed island shows only a throughput the engine is measuring in the reading that answers work in hand. A last batch's rate and the lifetime averages are figures of what the engine has done: they belong to the Complete Dashboard, and are never drawn in the closed island. See [0003](docs/decisions/0003-splash-strip-throughput-only-when-at-work.md).

Sadoyo's volume and display-brightness feedback is a shared level notice, not a private macOS HUD: every collapsed island surface shows it, while the one display carrying an expanded page suppresses its standalone level notice because that page's header already presents the reading. The same `NotchLevelHUDRouting` rule is applied by the primary island window and every mirror; it follows the expansion owner as the page moves between displays. Keyboard volume and brightness changes and adjustments from Sadoyo's controls enter the same `showVolume` / `showBrightness` presentation path, so they obey the same owner-only suppression rule without changing the underlying level adjustment. Do not globally suppress system feedback or use private HUD APIs; keep the policy scoped to Sadoyo's own per-display island surfaces.

The dashboard's first token's card answers one question, the p50, and draws it as one figure above one purple line. The tail, the p95, is still read from the server, still collected into the live reading, the history, and the chart's window, and is drawn nowhere on the card: the card of one metric (`NotchSplashMetricCard`) draws the figure at the single measure, and no room is kept for the pair that used to sit there. The two throughput cards keep their figure pair and their two lines, and the cache's card is its own reading alone.

The dashboard's recorded past is appended, not rewritten. The polling reads the engine once a second, and one reading's cost on disk is one line of `Splash/history.journal`; the compacted `Splash/history.json` archive is rewritten when the journal reaches its limit, at the end of a session, and on the app's way out - never on a timer. `NotchSplashHistory.record(sample:counters:at:calendar:)` is the one keeping of a reading, answered by the live path and by the journal's replay alike, and a reading that keeps nothing writes nothing. Nothing else in the app may put the measured past on a rewrite timer: rewriting a document of a megabyte every half minute is gigabytes a day of disk, on a chart of ten minutes. See [0014](docs/decisions/0014-the-measured-past-is-appended-a-reading-at-a-time.md).

### Clipboard history surfaces

Sadoyo carries two clipboard history surfaces and they are not interchangeable.
The grid panel (`SuxClipboardHistoryService`, hosted by
`SuxClipboardHistoryPanelView` through an `NSHostingController`) is the ported
page: its entry points are the menu bar clipboard preview, the
`clipboardHistoryShortcut` hotkey, and the settings row, and its store is
`Sadoyo/SuxClipboardHistory` with day folders, a pinned copy beside each pinned
entry, and a pinned index. The quick panel (`ClipboardHistoryService`,
`ClipboardQuickPanelView`) is the native feature: its entries are the copy
actions and their toast, and its store is its own. The grid panel's behaviour
lives in `SuxClipboardHistoryModel`, `SuxClipboardHistoryKeyboardRouter`, and
`SuxClipboardHistoryViewModel`, so the list, filter, search, selection, keyboard,
and paste-plan rules are answered in Swift and tested by the `sux-clipboard`
suite (`Tests/SuxClipboardHistoryPanelTests.swift`); the service keeps stores,
pasteboards, event monitors, and windows. Do not host a `WKWebView` in this app,
and do not route one panel's entry points into the other's store.
See [0018](docs/decisions/0018-the-legacy-clipboard-history-panel-is-native.md).

### Menu bar and app panel
Status items and AppDelegate coordinate multiple presentation destinations. A metric click is not equivalent to opening the general app panel. Preserve the requested metric identity through fallback paths and verify the actual Release interaction where possible.

## Change workflow

Before changing a subsystem:
- Read the file itself. The source is the record; a path, a comment, or a document is a summary of it, not authority. No index, annotation layer, or generated metadata is consulted, and none is required to build, test, or contribute.
- Find its owning service and state model.
- Find all callers and other UI entry points.
- Find tests and any source-generation/build inclusion rules.
- Identify permission, lifecycle, preference, localization, and privacy implications.
- Read `docs/decisions/` when the change touches an ownership, navigation, permission, or data-flow boundary, and update it when such a rule changes.

This guide is intentionally high-level. The implementation and feature-specific documentation remain authoritative.
