# 0024. A dictation session holds the island by lease

- Status: accepted
- Date: 2026-12-12
- Context: Talkify's dictation, Drop Transcription and read-aloud surfaces drew
  themselves in a window of Talkify's own: `HUDStage` created an `NSPanel`, sized it
  from the display's housing, ordered it front, and owned its reveal, its retract,
  its self-dismissing timers, and which of its three surfaces (dictation, drop,
  message) was allowed to be on screen. Sadoyo owns the Dynamic Island: one window
  per display, one page at a time, a page list, a notice queue, a capture preview,
  hover and pointer rules, and a height policy that sizes the island to the page it
  is drawing (ADR-0002, ADR-0013). Two windows at the top centre of the screen, one
  from each app, cannot both be the island: they fight over focus, over the notch
  the camera lives in, and over which of them the pointer belongs to.
- Decision: Talkify's controllers keep their own state and their own rules, and are
  given a surface that is Sadoyo's island. The seam is `TalkifyHUDStage`, and the
  arbitration the controllers depend on lives in `TalkifyHUDStageCore`, in the
  ported layer, where it is covered by that layer's tests: who may preempt whom,
  that dictation evicts a drop surface, that a claim cancels a pending message
  dismiss, that a retract clears its models only after the animation has run, that
  `schedule(after:while:)` fires only while the occupant it was armed for still
  holds the shape. The four things the core cannot know are the adapter's, in
  `TalkifyNotchStage`: put the surface on a display, draw one parked frame, take the
  surface away, and decide whether the pointer may reach it.
  The surface itself is a lease on the island (`presentTalkify`,
  `updateTalkifyHeight`, `isTalkifyVisible`, `removeTalkify`), taken in the shape of
  the capture preview's lease and carrying a session id. Every callback is answered
  only for the id the island is holding, so a late callback from a session that has
  already ended cannot resize, replace, or close a newer session's page. The page
  measures itself and reports its height, and the island sizes to it like any other
  page. The dictation module is `isAvailable` only while a lease is up, so it joins
  the island's modules for the length of a session and is absent from the
  configuration lists, the dashboard, the sections, the Command Bar and the content
  editor at every other moment.
  A dictation session does not take the island's keyboard focus: it is display-only,
  and the application the user is speaking into keeps the keyboard. Only a drop
  surface, which the pointer acts on, takes focus. While the island's own text pages
  hold the keys (the clipboard page's search, the scratchpad's editor) the session's
  key tap is suspended; while a session is running, the clipboard history's global
  hot key is released and taken back afterwards. A session's synthetic paste is
  declared to the clipboard history's suppression window, so dictated words do not
  arrive in the history as a copy nobody made (ADR-0022, ADR-0023).
- Consequences: one window, one island, one set of pointer and hover rules, and no
  second panel to coordinate with the notch. The session's look is Talkify's, because
  the page reads Talkify's content models; the island's chrome, width and height
  limits are Sadoyo's, so a session's page follows the island's display, its
  expansion and the display's 80 percent limit for free.
  Costs. The lease is a fourth presentation path beside the page list, the notice
  queue and the capture preview, and the gates have to be stated: notices are
  suppressed while a session holds the island, a capture preview is refused, and an
  opening request from any other section is answered where it was made rather than
  queued. The island's height for a session is only as good as the page's own
  measurement. And the ported drop surface that draws the target, the held file, the
  transcript card and the notice is Talkify's view; it is width-flexible, so it
  composes at the island's width, while Talkify's own surface view, which sizes
  itself to a window and a housing band, was deliberately not ported.
  Testing: the lease is checked in the built app by `--selftest`, which presents a
  page, resizes it, releases it and asserts the island stopped answering the released
  id; it warns rather than claims when the island is not drawing a window. The
  arbitration in `TalkifyHUDStageCore` is tested in the ported layer. A real session
  needs the microphone, Accessibility and a key held down, so those paths are
  verified by hand, not here.
- Related code: `Sources/Vorssaint/Talkify/HUD/TalkifyHUDStage.swift`,
  `Sources/Vorssaint/Services/Talkify/TalkifyNotchStage.swift`,
  `Sources/Vorssaint/Services/Talkify/TalkifyNotchPresentation.swift`,
  `Sources/Vorssaint/Services/Talkify/TalkifyRuntime.swift`,
  `Sources/Vorssaint/Services/Notch/NotchService.swift` (`presentTalkify`,
  `updateTalkifyHeight`, `isTalkifyVisible`, `removeTalkify`, `refreshModules`),
  `Sources/Vorssaint/UI/Notch/TalkifyDictationIslandView.swift`,
  `Sources/Vorssaint/UI/Notch/TalkifyDropIslandView.swift`,
  `Sources/Vorssaint/Support/SelfTest.swift`, `Tests/Talkify*.swift`.
