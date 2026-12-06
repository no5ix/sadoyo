# 0016. The selection toolbar reads a selection by borrowing the pasteboard and giving it back

- Status: accepted
- Date: 2026-12-06
- Context: macOS has no API that returns the current text selection of an
  arbitrary application. The only way to read what the user highlighted is to
  ask the application to copy, which means writing the user's pasteboard and
  sending Command+C. The Hammerspoon original did that, restored what it
  believed was there before, and additionally offered a mode that selected the
  whole field of the application behind a floating panel and typed the answer
  over it. Each of those has a failure the user pays for: a clipboard whose
  contents are replaced and not restored, a rich or file copy flattened to text
  on the way back, a panel that steals focus so the keystroke lands in the
  panel, a field selected and overwritten while the user was reading something
  else, and an AI provider key sitting in a log line.
- Decision: The toolbar borrows the pasteboard under an ownership check, never
  becomes key, and ships its destructive mode off.
  - **The copy is owned, checked, and returned.** `SelectionToolbarCapture`
    snapshots the pasteboard as `NSPasteboardItem`s plus its `changeCount` on
    `GeneralPasteboardAccess.shared`, sends Command+C, and only treats the
    change as its own when the count moved. `restore(snapshot:ownedBy:)` runs on
    every path, including `.concealed` (a copy the feature did not cause),
    `.notText`, and `.noSelection`. A pasteboard that cannot be snapshotted
    whole is not touched, because a partial restore is worse than no copy.
  - **The panel is never key.** `SelectionToolbarPanel` extends `OverlayPanel`
    and is nonactivating, so the frontmost application keeps focus and Command+C
    reaches it. The bar appears 4 px of drag after the drag settles, with a
    0.12 s show delay and a 3 s visible timeout, and it hides on pointer exit
    and on application change.
  - **Replace mode ships off.** `selectionToolbarReplaceModeEnabled` defaults to
    false. Selecting the field of the application behind the panel and typing
    the AI answer over it is the one action in this feature that can destroy
    user content, so it is opt-in and labelled, and the panel's own keystrokes
    go to the application, not to a text field.
  - **A key is a pref, never a log line.** A provider carries its key in the
    `selectionToolbarProviders` value the user typed in Settings. Request
    building puts it in the `Authorization` header; `failureReason` names the
    failure without quoting the key and without endpoint detail beyond the host
    the user typed. Keys are absent from tests, fixtures, and notifications.
  - **AI is bounded.** At most 6 providers, a timeout clamped to 5-300 s
    (default 120), response and request size caps, cancellation on panel close,
    and the four prompts are the original wording, not a new prompt of Sadoyo's
    own. Captured text is capped (20 000 characters) and sanitised before it
    leaves the machine.
  - **The feature is opt-in and says what it needs.** It ships uninstalled, its
    enable key defaults off, it lists Accessibility, and the page states that
    reading a selection means the feature presses Command+C on the user's
    behalf.
- Consequences: the clipboard is returned to the user in the shape it was
  found; the panel cannot swallow a keystroke; the destructive mode is a
  deliberate choice; a key stays in one preference. Cost: reading a selection
  is a synthetic Command+C, so an application that refuses to copy gives
  `.noSelection`, and the toolbar shows a reason rather than a fake answer.
