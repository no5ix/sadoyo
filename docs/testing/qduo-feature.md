# Testing the QDuo text-selection popup

The QDuo feature is a vendored codebase (`ThirdParty/QDuo`, built as the
`QDuoKit` module) driven by a thin Sadoyo feature. The two halves need
different evidence, so they are recorded separately. See
`docs/decisions/0031-qduo-text-selection-popup.md` for the boundary and
`ThirdPartyNotices/QDuo-NOTICE.txt` for what was imported and modified.

## Automated evidence (what the suite can prove)

```sh
./build.sh --test-suite=qduo      # the focused suite
./build.sh --test-suite=utilities # the group QDuo sits in
./build.sh --test-suite=localization
./build.sh --test-suite=repository
```

`Tests/QDuoFeatureTests.swift` asserts the parts that are Sadoyo's, without
starting the popup, installing a hotkey, reading a selection, asking for a
permission, opening a panel, or sending a request:

- the feature's place in the catalog: the tools group, opt-in, one enable key
  (`qduoEnabled`), Accessibility named as a permission it needs;
- the settings route: `AppFeature.qduo.settingsDestination` is `.qduo`, and the
  page is gated by the feature, so an uninstall hides it;
- the lifecycle rule: an uninstalled feature stays stopped when
  `FeatureRuntime` syncs, and the switch alone does not start it;
- the seam's promises: the config file the page names is QDuo's own
  `~/.config/<slug>/config.json`, and `stop()` on an idle feature is a no-op;
- the Markdown seams that replaced MarkdownUI and cmark: block parsing, the
  plain form Replace writes (marks stripped, a link reduced to its words), the
  HTML copy (bold and links kept, raw HTML in model output escaped), and the
  rule that a result's images are never fetched;
- the language mapping over QDuo's two tables (every Chinese language reads the
  Chinese table, the rest fall back to English) and the key fallback;
- the completeness of Sadoyo's own words in all 15 languages, and parity of the
  two vendored string tables in `Resources/QDuoL10n`.

A green suite does not prove the popup appears, that a selection was read from
a real app, that the ring aims at the cursor, that a write-back lands, that the
permission prompt appeared, or that any layout fits. Those need the app.

## Live verification (the release app, on a real Mac)

Record the bundle path, the bundle identifier, the macOS version and Mac model,
the display/Space conditions, and the exact clicks, as `docs/testing/README.md`
requires.

1. Build the Release app (`./build.sh`), launch
   `build/stage/Sadoyo.app`, and confirm the running process and bundle
   identity before claiming anything about the build.
2. Features hub, Tools: install "Text Selection Popup". Confirm the switch.
3. Settings sidebar: open the QDuo page. Confirm the page opens directly, that
   QDuo's tabs (General, Actions, Advanced, OCR, History, Models, Speech, AI
   setup) render inside Sadoyo's detail pane, and that the Accessibility notice
   shows while the grant is missing.
4. Grant Accessibility from that page's button (the page's own button, not a
   prompt at launch), and confirm the notice disappears within two seconds.
5. Select text in TextEdit, Notes, a browser, and a terminal: confirm the popup
   appears at the cursor, that the shape (capsule, liquid ring, donut) follows
   the page's style, and that an excluded app in the page's list stays silent.
6. Run one local action (a transform, copy), one AI action against a model
   configured on the Models page, one read-aloud, and Replace on a text field:
   confirm the result renders, and that Replace writes into the field the text
   came from.
7. Turn the popup's hotkey on, then turn the feature's switch off: confirm the
   monitors stop (no popup appears, no hotkey is taken) and that the OCR hotkey
   stops with them.
8. Switch Sadoyo's language (Settings → language) with the QDuo page open: the
   Sadoyo labels and QDuo's page must switch together (Chinese and English are
   the two tables QDuo ships; the other languages keep QDuo's English words).
9. QDuo's History page: records appear, retention sheds old ones, the
   exclusion list works.

## Known limits to report, not hide

- Provider marks: Sadoyo's bundle carries no QDuo asset catalog, so the models
  pickers fall back to an SF Symbol (upstream's Lobe Icons stay in QDuo).
- The system-translate action's Shortcut route is unavailable: the pre-signed
  `Translate.shortcut` belongs to QDuo's own identity and is not vendored. The
  `Translation.framework` route needs macOS 15; on 14 the action reports that
  the system is too old, because the framework is weak-linked.
- The backup import's restart restarts Sadoyo, not a single-purpose app.
- `qduo://` links, the `QDuo cli` entry point and the agent IPC server are not
  ported: they lived in QDuo's own `main.swift`.
- Voice services and model providers need real keys; the keychain entries live
  in Sadoyo's own keychain service, not QDuo's.
