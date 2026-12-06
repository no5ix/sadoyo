# 0017. The Splash reading starts when Sadoyo starts

- Status: accepted
- Date: 2026-12-07
- Context: The Splash section has two switches that read as one thing. The
  section's switch in Settings (`notchSplashEnabled`) says the dashboard is
  wanted; the island page's `Start` button begins a reading session. Only
  `NotchSplashService.start()` began a session, and only the page's button and
  the dashboard's card called it, so a person who switched the section on once
  found a silent dashboard on every launch: the section on, the island's card
  gone, the page back on its ruler and its `Start` button, until a hand pressed
  it. `syncWithPreferences()` deliberately never starts a reading, because
  settings syncs run on permission sinks, hub flips and address edits, and
  starting there would restart a session a person had just ended.
- Decision: The section's switch is the ask, and the launch answers it.
  - `NotchSplashService.startAtLaunch()` starts the reading when, and only
    when, the section is enabled, no session is already running, and an address
    is configured. It adds no new state: off stays silent, an address that is
    not there stays unread, and a failure word is not invented for a dashboard
    nobody asked for.
  - Only `FeatureRuntime.syncAtLaunch()` calls it, after the per-feature
    bindings have run. It is not part of `syncWithPreferences()`, not part of
    the feature's availability binding, and not called from any settings
    change, so `Stop` stays the way out for the rest of the run: a later hub
    flip, permission sync, address edit, key edit or interval move never starts
    a reading behind a hand that ended one.
  - Nothing else about a session moves. The way out, the task tracker's clock,
    the idle policy that keeps reading through a quiet engine, the card's rule
    (`showsDashboardCard(sectionVisible:isMonitoring:)`) and the closed island's
    activity stay as [0001](0001-splash-task-liveness-from-status.md) and
    [0003](0003-splash-strip-throughput-only-when-at-work.md) record them. The
    dashboard's card appears on its own the moment the launched reading
    answers, because the card follows the reading.
- Consequences: A section switched on is read from the moment Sadoyo comes up,
  and the first `/status` read lands before the island is opened; a fresh
  install that took the section from the hub's initial island set starts reading
  as soon as it launches. The `Start` button keeps its meaning for a session
  ended by hand and for a section switched off, so it is not dead chrome. The
  reading is plain HTTP to the address in the settings, so starting it asks
  nothing of macOS; notifications for a task's end keep their existing
  permission flow in Settings. A test of the launch path asserts the three
  guards (enabled, not already running, address present) and that a
  `syncWithPreferences()` after a hand-stopped session does not read.
- Related code: `Sources/Vorssaint/Services/Notch/NotchSplashSupport.swift`
  (`startAtLaunch`, `start`, `syncWithPreferences`),
  `Sources/Vorssaint/App/FeatureRuntime.swift` (`syncAtLaunch`),
  `Sources/Vorssaint/UI/Notch/NotchSplashView.swift` (the page and its `Start`
  button), `Sources/Vorssaint/Core/Defaults.swift` (`notchSplashEnabled`).
  Tests: `Tests/NotchSplashTests.swift`.
