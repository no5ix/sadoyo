// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import AppKit
import Core
import OpenClip

/// Regression tests for the AI Website custom action kind: the payload codec (new key encodes,
/// legacy keys keep decoding), the `perform` contract (placeholders expanded in URL and prompt,
/// invalid URL fails safe), and the effect door's ordering — open the site, wait, paste the
/// prompt, press Return — recorded through the handler's injection seams, with no real key
/// events and no real browser.
enum OpenClipAIWebsiteActionTests {
    static func run(_ suite: TestSuite) {
        codecChecks(suite)
        chromeChecks(suite)
        performChecks(suite)
        effectDoorChecks(suite)
    }

    // MARK: - Codec

    private static func codecChecks(_ suite: TestSuite) {
        let type = CustomActionType.aiWebsite(
            urlTemplate: "https://www.doubao.com/chat",
            waitSeconds: 5,
            promptTemplate: "Translate: {text}"
        )
        do {
            let data = try JSONEncoder().encode(type)
            let json = String(data: data, encoding: .utf8) ?? ""
            suite.expect(json.contains("\"aiWebsite\""), "AI Website encodes under its own key")
            suite.expect(json.contains("\"waitSeconds\""), "wait seconds survive the codec")
            let decoded = try JSONDecoder().decode(CustomActionType.self, from: data)
            suite.expect(decoded == type, "AI Website round-trips through the codec")

            let action = CustomAction(
                id: "custom.aitest1",
                title: "Doubao Translate",
                iconName: "sparkles",
                type: type
            )
            let actionData = try JSONEncoder().encode(action)
            let decodedAction = try JSONDecoder().decode(CustomAction.self, from: actionData)
            suite.expect(decodedAction == action, "the whole action round-trips, icon and all")
        } catch {
            suite.expect(false, "AI Website codec never throws: \(error)")
        }

        // Legacy payloads keep decoding unchanged: the new case must not break stored actions.
        for (key, json) in [
            ("openURL", #"{"openURL":{"urlTemplate":"https://e.example/?q={text}"}}"#),
            ("webSearch", #"{"webSearch":{"urlTemplate":"https://w.example/?q={text}"}}"#),
            ("textSnippet", #"{"textSnippet":{"template":"{text}"}}"#),
            ("shellScript", #"{"shellScript":{"script":"echo hi","replaceSelection":false}}"#),
            ("javaScript", #"{"javaScript":{"script":"action","isAsync":false,"replaceSelection":true}}"#),
        ] {
            do {
                let decoded = try JSONDecoder().decode(CustomActionType.self, from: Data(json.utf8))
                switch key {
                case "openURL", "webSearch":
                    suite.expect(decoded == .openURL(urlTemplate: (key == "openURL" ? "https://e" : "https://w") + ".example/?q={text}"),
                           "legacy \(key) still decodes to openURL")
                case "textSnippet":
                    suite.expect(decoded == .textSnippet(template: "{text}"), "legacy textSnippet still decodes")
                case "shellScript":
                    suite.expect(decoded == .shellScript(script: "echo hi", replaceSelection: false), "legacy shellScript still decodes")
                default:
                    suite.expect(decoded == .javaScript(script: "action", isAsync: false, replaceSelection: true), "legacy javaScript still decodes")
                }
            } catch {
                suite.expect(false, "legacy \(key) decode throws: \(error)")
            }
        }
    }

    private static func chromeChecks(_ suite: TestSuite) {
        let action = CustomAction(
            id: "custom.aitest2",
            title: "Doubao Translate",
            iconName: "sparkles",
            type: .aiWebsite(urlTemplate: "https://www.doubao.com/chat", waitSeconds: 5, promptTemplate: "Translate: {text}")
        )
        suite.expect(action.chrome.popupBehavior == .perform,
               "the AI Website action performs on click, like Open URL")
        suite.expect(action.chrome.outputKind == .none,
               "an AI Website run has no text output to deliver")
        suite.expect(action.chrome.recommendedResult == nil,
               "an AI Website run has no paste/copy recommendation")
        suite.expect(action.icon == .symbol("sparkles"),
               "the toolbar icon comes from the chosen icon name")
    }

    // MARK: - Perform contract

    private static func performChecks(_ suite: TestSuite) {
        let context = ActionContext(selection: SelectionContext(text: "hello, my name is John"))

        let action = CustomAction(
            id: "custom.aitest3",
            title: "Doubao Translate",
            iconName: "sparkles",
            type: .aiWebsite(
                urlTemplate: "https://www.doubao.com/chat",
                waitSeconds: 5,
                promptTemplate: "Translate: {text}"
            )
        )
        let result = awaitOnMain { try? await action.perform(context) }
        if case .aiWebsiteSession(let url, let prompt, let waitSeconds)? = result {
            suite.expect(url.absoluteString == "https://www.doubao.com/chat",
                   "perform carries the website URL through")
            suite.expect(prompt == "Translate: hello, my name is John",
                   "perform expands {text} into the prompt")
            suite.expect(waitSeconds == 5, "perform carries the wait time through")
        } else {
            suite.expect(false, "perform returns the AI Website session effect")
        }

        // The URL template expands and URL-encodes the selection, like Open URL.
        let queryAction = CustomAction(
            id: "custom.aitest4",
            title: "Ask",
            iconName: "sparkles",
            type: .aiWebsite(urlTemplate: "https://ex.example.com/chat?text={text}", waitSeconds: 1, promptTemplate: "Go: {text}")
        )
        let queryResult = awaitOnMain { try? await queryAction.perform(context) }
        if case .aiWebsiteSession(let url, _, _)? = queryResult {
            suite.expect(url.absoluteString == "https://ex.example.com/chat?text=hello%2C%20my%20name%20is%20John",
                   "the URL placeholder is URL-encoded, not raw")
            suite.expect(url.absoluteString.contains("John"), "the selection reaches the URL")
        } else {
            suite.expect(false, "a templated URL still produces the session effect")
        }

        // A non-http(s) template fails safe with a toast, never a side effect.
        let badAction = CustomAction(
            id: "custom.aitest5",
            title: "Bad",
            iconName: "sparkles",
            type: .aiWebsite(urlTemplate: "not a url", waitSeconds: 1, promptTemplate: "Go: {text}")
        )
        let badResult = awaitOnMain { try? await badAction.perform(context) }
        if case .toast = badResult {
            suite.expect(true, "an invalid AI Website URL reports a toast, not an open")
        } else {
            suite.expect(false, "an invalid AI Website URL reports a toast, not an open")
        }
    }

    // MARK: - Effect door (open → wait → paste → Return), recorded through seams

    @MainActor
    private final class KeyRecorder: KeyboardEventPosting {
        var keys: [(keyCode: CGKeyCode, flags: CGEventFlags)] = []
        func postKey(keyCode: CGKeyCode, flags: CGEventFlags) {
            keys.append((keyCode, flags))
        }
    }

    @MainActor
    private final class OpenedURLBox {
        var urls: [URL] = []
    }

    private static func effectDoorChecks(_ suite: TestSuite) {
        let unique = "vorss.tests.OpenClipAIWebsiteTests.\(ProcessInfo.processInfo.processIdentifier)"
        guard let defaults = UserDefaults(suiteName: unique) else {
            suite.expect(false, "test defaults suite opens")
            return
        }
        defer { defaults.removePersistentDomain(forName: unique) }
        let store = DefaultSettingsStore(userDefaults: defaults)
        // Keep the prompt on the test pasteboard so the assertion can read it back.
        store.set(.completionCopyToClipboard, value: true)

        let testPasteboard = NSPasteboard(name: NSPasteboard.Name(unique))
        let prompt = "Translate: hello, my name is John"
        let site = URL(string: "https://www.doubao.com/chat")!

        MainActor.assumeIsolated {
            let recorder = KeyRecorder()
            let opened = OpenedURLBox()
            let handler = DefaultActionResultHandler(
                settingsStore: store,
                keyboardPoster: recorder,
                pasteboard: testPasteboard,
                pasteboardRestoreDelay: 0.05,
                icsCleanupDelay: 1,
                openURL: { opened.urls.append($0) },
                openURLInApp: { url, _ in opened.urls.append(url) },
                appActivator: { _ in },
                targetActiveChecker: { _ in true },
                frontmostApp: { nil }
            )

            let started = Date()
            _ = awaitOnMain {
                try? await handler.handle(
                    .aiWebsiteSession(url: site, prompt: prompt, waitSeconds: 0.05),
                    in: nil,
                    targetApp: nil
                )
                return .success
            }
            let elapsed = Date().timeIntervalSince(started)

            suite.expect(opened.urls == [site], "the browser opened the AI website URL")
            suite.expect(elapsed >= 0.05, "the flow waited for the configured page load")
            suite.expect(recorder.keys.first?.keyCode == Constants.vVirtualKey
                    && recorder.keys.first?.flags == .maskCommand,
                   "the first posted key is the paste keystroke")
            suite.expect(recorder.keys.last?.keyCode == 0x24 && recorder.keys.last?.flags == [],
                   "the last posted key is Return, sending the prompt")
            suite.expect(recorder.keys.count == 2, "the flow posts exactly paste then Return")
            suite.expect(testPasteboard.string(forType: .string) == prompt,
                   "the pasteboard carries the expanded prompt")
        }
    }

    // MARK: - Main-thread await helper

    /// Runs an async MainActor body from the synchronous test entry by pumping the main run
    /// loop until it finishes, so MainActor work progresses without blocking the main thread.
    private static func awaitOnMain(timeout: TimeInterval = 10, _ body: @escaping @MainActor () async -> ActionResult?) -> ActionResult? {
        var result: ActionResult?
        var done = false
        _ = MainActor.assumeIsolated {
            Task { @MainActor in
                result = await body()
                done = true
            }
        }
        let deadline = Date().addingTimeInterval(timeout)
        while !done && Date() < deadline {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02))
        }
        return result
    }
}
