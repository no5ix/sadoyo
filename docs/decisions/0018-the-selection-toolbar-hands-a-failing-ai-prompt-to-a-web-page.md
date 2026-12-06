# 0018. The selection toolbar hands a failing AI prompt to a web page

- Status: accepted
- Date: 2026-12-07
- Context: The selection toolbar's AI buttons were ported from a Hammerspoon
  spoon that kept two routes side by side. One asked a local OpenAI-compatible
  server. The other, `runChatGPTWorkflow` and `runDoubao`, put the finished
  prompt on the pasteboard, opened a chat page in the user's own browser, and
  posted Command+V and Return once the page had come forward. The spoon used the
  web route on its own initiative, and its own setting named the page. The Swift
  port kept only the provider route, so a user with no local server, or a server
  that was not running, pressed an AI button and got a line of red text and no
  answer. The rule asked for on this branch is that a provider that is not
  configured, or that fails, disconnects, or answers with an error, hands the
  prompt to ChatGPT or Doubao instead.
- Decision: A provider failure is not the last word; the same prompt goes to a
  web page, in the user's own browser, under the same privacy line as a provider
  request.
  - **The rule is a pure function.** `SelectionToolbarSupport.fallsBackToWeb(_:)`
    answers for `.noProvider`, `.invalidEndpoint`, `.invalidRequest`, `.tooLarge`,
    `.status`, `.invalidJSON`, `.noContent`, and `.offline`.
    `.cancelled` is not a failure: it is the user closing the panel, and closing
    a panel opens no page. A prompt that captured no text has nothing to send, so
    it reports the empty selection instead.
  - **The page is opened, not embedded.** `SelectionToolbarWebHandoff` writes the
    finished prompt to the pasteboard, opens the address with
    `NSWorkspace.shared.open`, waits `webFallbackOpenDelay` (5 s, the spoon's
    number, because a browser cold-starts), posts Command+V, and after
    `webFallbackReturnDelay` (1 s) posts Return. The prompt stays on the
    clipboard: a page that opens slower than the paste is the ordinary reason the
    automatic paste misses, and the user is then one keystroke from the answer.
  - **A handoff is one generation.** Every step is scheduled under a generation
    that a newer handoff, a closed panel, and `suspend()` all bump, so a stale
    Command+V is never posted into whatever window the user moved on to.
  - **The address is a pref; its keys are not.** `selectionToolbarWebFallbackURL`
    holds the page, defaulting to the spoon's `https://www.doubao.com/chat`, with
    `https://chatgpt.com/` offered as the other button on the page. The feature's
    sign-in, and any key for it, belong to the browser and to the user's own
    session, never to this app, and nothing about the page is stored beyond the
    address. `selectionToolbarWebFallbackEnabled` is on by default, because for a
    user with no local server the fallback is the point of the AI buttons.
  - **The privacy line is the provider's line.** The page is not this Mac, so
    text that reads like a credential is refused, not sent, and the panel says so
    in the privacy words the feature already uses. The panel names the provider's
    failure, the host it opened, and what is left for the user to press.
  - **The ✨ button answers without a capture.** It lists providers, which needs
    no selection, so it shows its panel at once and the text is collected when a
    prompt is chosen. A capture is asked for by the buttons that cannot answer
    without one.
- Consequences: an AI button answers on a machine with no model running, and the
  answer arrives in the user's browser with the prompt already sent. Cost: the
  selection is sent to a third-party website when the provider fails, which is
  why the credential guard is not optional and why the switch exists; the
  automatic paste is a timed keystroke into a browser, so a slow page leaves the
  prompt on the clipboard for the user to paste; and the page's own answer is
  outside this app, so it cannot be replaced into the field the way a provider
  answer is.
