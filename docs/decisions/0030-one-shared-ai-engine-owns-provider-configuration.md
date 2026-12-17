# 0030. One shared AI engine owns provider configuration

## Status

Accepted

## Context

The selection toolbar owned its AI whole: four hard-coded prompts, an
OpenAI-compatible endpoint read straight from UserDefaults, the API key in
plain UserDefaults, a hard-coded doubao web fill, and a provider switch that
lived in the toolbar's own key. Talkify Prompt Shaping owned a second,
unrelated AI boundary (Apple's on-device model through FoundationModels),
and its Settings caption diagnosed server misconfigurations as on-device
problems. Three surfaces, three notions of "which AI", two key storages, and
configuration reachable only from a toolbar NSAlert.

The product decision: one AI, configured in exactly one place. General's AI
card is the only configuration surface. The toolbar, the Ctrl+V replacement
picker, and Prompt Shaping are clients of a shared engine.

## Decisions

- **`AIEngine.shared` owns provider config.** The enable switch, the
  provider kind (on-device / custom endpoint / web site), the last
  answering provider, the endpoint base URL and model, the web-site list,
  and the toolbar/replacement prompt library all live on the engine and
  persist under the `ai*` keys. The endpoint keeps the toolbar's adopted
  `selectionToolbarLocalAIBaseURL` / `Model` keys so adopting users keep
  their setup untouched.
- **The key is Keychain-backed.** `AIKeychain` stores the endpoint key and
  the Splash key; a one-time launch migration moves plaintext copies out of
  UserDefaults and deletes them. Nothing writes a secret to UserDefaults,
  tests, fixtures, logs, settings exports, or this document.
  *Amended by docs/decisions/0032-ai-and-sill-secrets-in-plain-storage.md:
  per-app Keychain access control made every rebuilt app ask for the login
  keychain password. The keys now live in plain preferences (`AIKeyStore`),
  and the launch migration runs the other way — in from the Keychain, once,
  deleting the items — after which the app never reads the Keychain. They
  stay out of tests, fixtures, logs, and settings exports.*
- **General is the only configuration surface.** The toolbar's "Configure
  Local AI" NSAlert is gone. The provider quick-switch stays in the toolbar
  (the island of the design is a menu popup: Apple on-device, AI server,
  every web site, and a deep-link row that opens Settings on General with
  the AI section anchor), but it selects; it does not configure.
- **A web site is a toolbar-only fill.** It copies the filled prompt, opens
  the site in the default browser, pastes, and presses Return after the
  site's own delay. No answer ever returns in-process, so it can never
  serve a feature that needs text back.
- **Features that need an answer run on the last answering provider.** The
  replacement picker and Prompt Shaping answer through
  `engine.answeringKind` - the last engine provider selected while a web
  site fronts the toolbar - preserving the picker's behavior from before
  web providers existed.
- **Prompts stay per-feature; the engine owns the shared library.** The
  toolbar's four prompts seed `engine.selectionPrompts` verbatim, ids
  included, so a restored default set keeps every existing action id
  resolving. Talkify keeps its own shaping prompts.
- **Passthrough semantics are byte-stable.** `TalkifyPromptShapingService.shape`
  still races its client on the same deadline and inserts the transcript as
  spoken on any unavailability, failure, empty answer, or timeout; only the
  client's identity changed (`.aiEngine()` replaces `.live` at the call
  sites). The toolbar gates every AI action and the picker on the engine's
  own unavailability sentence - never a silent no-op.

## Consequences

One provider switch in Settings moves the toolbar, the picker, and shaping
together; a web site selected for the toolbar leaves the picker and shaping
on the last answering provider, which is deliberate, not a bug. The
`selectionToolbarProvider` key is read only by the engine's one-time
migration, so old surfaces that still write it cannot steer the toolbar
after this. The shaping caption reads correctly for a server provider, and
its privacy line states plainly that a remote provider receives the
transcript. Costs: the toolbar now depends on the engine's availability
wording, and the Keychain migration can prompt on first launch after the
update (as amended by 0032: the migration reads the Keychain once, so at
most one prompt appears on the first launch after that change, and no
later launch touches it). Tests cover the pure seams (`AIChatRequestBuilder`,
the prompt and web-provider models, and the key store behind seams);
`AIEngine.shared` and the real launch-time migration are verified on the
built app, not in the suite.

## Related code

- `Sources/Vorssaint/Services/AI/`: `AIEngine.swift`, `AIProviderModel.swift`,
  `AIKeyStore.swift` (was `AIKeychain.swift` before 0032),
  `AIChatRequestBuilder.swift`, `AIOnDeviceModel.swift`.
- `Sources/Vorssaint/Services/SelectionToolbar/SelectionToolbarService.swift`:
  the provider menu, the gated dispatch, the engine-backed picker.
- `Sources/Vorssaint/Services/Talkify/TalkifyPromptShapingClientAIEngine.swift`:
  the shaping client; `TalkifyPromptShapingClientPlusLive.swift` keeps the
  FoundationModels boundary for tests.
- `Sources/Vorssaint/UI/Settings/`: General's AI card and the prompt editor.
- Tests: `Tests/AIEngineTests.swift` (suite `ai-engine`),
  `Tests/TalkifyPromptShapingAvailabilityTests.swift`.
- Privacy: `docs/PRIVACY.md`, network connection 14.
