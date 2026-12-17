# 0031. QDuo runs as one vendored static module, and keeps its own stores, pages and words

- Status: accepted
- Date: 2026-12-17
- Context: the problem and constraints.
  QDuo (https://github.com/XueshiQiao/qduo, GPL-3.0-or-later) is a whole macOS
  app: 165 Swift files, 39 000 lines. Selecting text in any app opens a ring of
  actions at the cursor (translate, polish, search, read aloud, ask a model,
  22 local transforms, write the result back). The task is to bring that in as a
  Sadoyo feature that opens its configuration from Sadoyo's settings panel and
  starts and stops with a switch, reusing QDuo's Swift as far as it goes.
  Constraints that shape the shape:
  Sadoyo compiles the app as one flat `Vorssaint` module straight from
  `Sources/Vorssaint/**/*.swift` with `swiftc`, no SwiftPM, and 45 of QDuo's
  top-level type names collide with names the app already defines
  (`SettingsPage`, `AppDelegate`, `AppInfo`, `ScreenCaptureService`,
  `FlippedView`, `Metrics`, `Voice`, …).
  QDuo's own state is a triangle of singletons (`ConfigStore` →
  `Brand` → `FileLog`) with 60+ `ConfigStore.shared` call sites behind every
  settings enum, and its words flow through one `L(_:)` that reads
  `Bundle.main`, whose language `LocalizationOverride` changed by swapping the
  class of `Bundle.main`. Its dependencies are three SPM packages that belong
  to QDuo as an app (Sparkle, Aptabase, MoreAppsKit), one package that owns the
  LLM wire protocol (AIModelKit, GPL-3.0), and MarkdownUI over a C library
  (cmark). QDuo is a `.accessory` app that owns its process, status item,
  updater, telemetry and first-run guide.

## Decision

- **Vendor verbatim under `ThirdParty/QDuo/`, and build it as one static
  module, `QDuoKit`** (`build_qduo_modules` in `build.sh`, linked into the app
  and the test binary the way the vendored Sill host modules are). Do not merge
  QDuo into `Sources/Vorssaint/`: the flat namespace owns the 45 colliding
  names, and merging forces a rename sweep through 39 000 lines of upstream
  comments, doc strings and history notes. One module keeps those files
  byte-for-byte upstream at their own paths, which is what makes later
  upstream updates possible at all.
- **Keep QDuo's state as the feature's state.** `ConfigStore` (the JSON file at
  `~/.config/<slug>/config.json`), the stores built on it, the SQLite history
  and the keychain entries stay QDuo's. Sadoyo stores exactly one key for the
  feature, `qduoEnabled`, and nothing else: no mirrored copy of QDuo's settings
  in `Defaults`, no second writer, no migration. A config carried from the
  upstream app works as it did there.
- **Exception to ADR 0030, scoped:** QDuo keeps its own AI stack
  (`Core/LLM` + the vendored `AIModelKit` + its own keychain service
  `<baseID>.llm`). Its actions choose a model per action, and that model,
  thinking level and endpoint live in QDuo's config file; re-plumbing 39 000
  lines onto `AIEngine.shared` would rewrite the vendored code rather than
  reuse it. ADR 0030 stays the rule for Sadoyo's own features: the General AI
  card is their only provider configuration surface, and the QDuo Models page
  configures QDuo's actions and nothing else. The two keychain services do not
  overlap, and the page says what is sent where.
- **One seam, inside the module.** `QDuoKit/Sadoyo/QDuoFeature.swift` exposes
  `QDuoFeature.start(promptForAccessibility:)` / `stop()` / `isRunning` /
  `isAccessibilityTrusted` / `setLanguage(_:)` / `configurationFileURL` and
  `QDuoConfigurationView(language:)`, a tab row of QDuo's own pages. Putting the
  seam inside the module means the vendored pages, stores and controller keep
  upstream's access level: no visibility rewrite anywhere in the vendored tree.
  Sadoyo's side is the ordinary feature shape: `AppFeature.qduo`, one
  `FeatureRuntime` binding, `QDuoService`, and `QDuoSettings` as the page
  registered in `SettingsPage`, `SettingsDirectory` and `SettingsView.detail`,
  so the feature's configuration opens from Sadoyo's sidebar and the hub.
- **Sadoyo runs no second app shell.** QDuo's `main.swift`, `AppDelegate`,
  `MenuBarController`, `AgentIPCServer` and `UpdateController` are not
  imported, and three of its dependencies get inert stand-ins in
  `Sadoyo/SadoyoQDuoShims.swift` (`Analytics`, `MoreAppsStore`,
  `UpdateController`) so their call sites stay untouched. No telemetry leaves
  the app through the vendored code, and the upstream app's telemetry key is
  not in this repository.
- **No C dependency for Markdown.** QDuo drew results with MarkdownUI over cmark
  and exported them with cmark's renderers. `Sadoyo/QDuoMarkdown.swift` and
  `Sadoyo/QDuoResultExport.swift` provide the same two seams (the popup's
  `Markdown` view, and `ResultExport`'s `plain`/`html` pair) in pure Swift,
  keeping the block rule the panel showed (one line break inside a paragraph is
  a line break), the plain/HTML contract the copy and replace actions use, the
  escaping of raw HTML in model output, and the rule that a result's images are
  never fetched.
- **The language comes from Sadoyo.** `Sadoyo/QDuoLocale.swift` reads QDuo's
  two shipped tables (`Resources/QDuoL10n/{en,zh-Hans}.lproj/QDuo.strings`)
  in the language Sadoyo is showing, and `L(_:)` points at it. The class
  swizzle of `Bundle.main` is gone: rewriting the bundle every Sadoyo feature
  reads, to move one page's words, is not acceptable inside a shared process.
  `GeneralPage` loses the rows that duplicated Sadoyo's own controls (launch at
  login, app language, the first-run guide). `Core/Brand.swift` answers `baseID` from
  the bundle id (Sadoyo sets no `BrandBaseID`), so the Developer variant keeps its
  own keychain service and support directory, and `slug` names the popup's own
  `~/.config/sadoyo-qduo/` directory rather than the generic `~/.config/app/` that
  the last component of a bundle id would give. Sadoyo's words around QDuo's pages
  are in all 15 languages, in `Core/QDuoStrings.swift`.
- **The switch is the lifecycle.** `FeatureRuntime` owns the one binding;
  installing the feature and turning `qduoEnabled` on starts the monitors, the
  popup hotkey and the OCR hotkey, and starts them again on every launch.
  Turning it off shuts them down. Nothing of QDuo is instantiated before the
  feature is installed. The Accessibility request is never sent unprompted: the
  page states the reason and its button asks, as QDuo's own guide did before its
  prompt.

## Consequences

- Sadoyo carries 163 vendored files and a second 90-second compile step; a
  release build pays it, and `build/qduo` is wiped by the release clean for the
  same reason `build/vv` is, so the module is built after it.
- `Translation.framework` (macOS 15) is weak-linked: the module autolinks it,
  and Sadoyo runs on macOS 14. `build.sh` passes `-weak_framework` for it and
  for `_Translation_SwiftUI`; the system-translation action reports
  `needsNewerSystem` on 14 instead of the app failing to launch.
- The donut ring style needs QDuo's `DonutShaders.metal` compiled into the app's
  `default.metallib` (the `DonutRenderer` resolves its functions from the default
  Metal library). `build.sh` compiles it beside Talkify's shaders; a build that drops
  it keeps working, with QDuo's own flat-skin fallback for that one style.
- Two AI stacks exist on purpose. The QDuo page and `docs/PRIVACY.md` say which
  one a popup action uses. A future unification is a real migration (config
  file, per-action models, keychain services), not a switch.
- QDuo's words ship in English and Simplified Chinese only, the two tables
  upstream shipped; every other Sadoyo language reads the English table, the
  fallback QDuo itself used. Sadoyo's own words around the pages are complete in
  all 15.
- Not ported: QDuo's `qduo://` URL scheme entry, the agent CLI entry point
  (`QDuo cli`, which lived in `main.swift`; the schema and validation code it
  drove is vendored), the Sparkle updater, the Aptabase telemetry, the More Apps
  page, the first-run guide, QDuo's asset catalog (provider marks fall back to
  an SF Symbol), and the pre-signed `Translate.shortcut` (the Shortcut route of
  the system-translate action reports itself unavailable).
- QDuo's backup import asks to restart to apply a whole-config import. It
  restarts Sadoyo (`AppRelaunch`, vendored), which is a heavier action than it
  was in a single-purpose app; the page's own words and the ADR say so.
- Licensing is settled: GPL-3.0 into GPL-3.0-or-later, upstream files kept
  verbatim with their authorship, notices in `ThirdPartyNotices/QDuo-NOTICE.txt`,
  `QDuo-GPL-3.0-LICENSE` and `AIModelKit-GPL-3.0-LICENSE`. Vendored files carry
  no Sadoyo SPDX header, exactly as `ThirdParty/VV` does; the Sadoyo-authored
  files (`ThirdParty/QDuo/QDuoKit/Sadoyo/*`, `Sources/Vorssaint/**`) do.
