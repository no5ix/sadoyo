// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// The rules behind the floating text-selection toolbar: the drag threshold,
/// the bar geometry, the link and web-search destinations, and the AI request.
/// Each is a decision a user feels as a bar that will not appear, a link that
/// opens the wrong place, or an AI action that sends the wrong prompt.
enum SelectionToolbarTests {
    static func run(_ suite: TestSuite) {
        testGestureThreshold(suite)
        testGeometry(suite)
        testLinks(suite)
        testWebSearch(suite)
        testAIRequest(suite)
        testCatalogShape(suite)
    }

    // MARK: - The gesture

    private static func testGestureThreshold(_ suite: TestSuite) {
        // A drag of at least four points is a selection; anything shorter is a
        // click and must not flash the bar.
        suite.expect(SelectionToolbarSupport.dragThreshold == 4,
                     "the selection drag threshold is four points")
        suite.expect(SelectionToolbarSupport.showDelay > 0,
                     "the bar waits a beat after mouse-up so a double-click never flashes it")
        suite.expect(SelectionToolbarSupport.autoHideDelay > SelectionToolbarSupport.showDelay,
                     "the bar stays longer than the delay before it appears")
        suite.expect(SelectionToolbarSupport.expandHoverDelay > 0,
                     "the compact trigger opens after a hover, not instantly")
    }

    // MARK: - The bar

    private static func testGeometry(_ suite: TestSuite) {
        // The expanded bar carries padding, the buttons, the gaps between every
        // adjacent item, and each divider with its margins.
        let one = SelectionToolbarSupport.expandedWidth(buttons: 1, separators: 0)
        suite.expect(abs(one - (SelectionToolbarSupport.barPadding * 2 + SelectionToolbarSupport.buttonSize)) < 0.001,
                     "a single button is padding plus the button")
        let three = SelectionToolbarSupport.expandedWidth(buttons: 3, separators: 0)
        suite.expect(three > one, "more buttons mean a wider bar")
        // Two gaps for three buttons.
        let expectedThree = SelectionToolbarSupport.barPadding * 2
            + 3 * SelectionToolbarSupport.buttonSize
            + 2 * SelectionToolbarSupport.buttonGap
        suite.expect(abs(three - expectedThree) < 0.001, "three buttons carry two gaps")
        // A divider adds its width plus its margins on both sides, and one more
        // gap because it is an item of its own.
        let withSeparators = SelectionToolbarSupport.expandedWidth(buttons: 3, separators: 2)
        suite.expect(withSeparators > three, "separators widen the bar")
        let expectedSeparators = expectedThree
            + 2 * (SelectionToolbarSupport.separatorWidth + SelectionToolbarSupport.separatorMargin * 2)
            + 2 * SelectionToolbarSupport.buttonGap
        suite.expect(abs(withSeparators - expectedSeparators) < 0.001,
                     "the separator accounting is exact")
        suite.expect(SelectionToolbarSupport.expandedWidth(buttons: 0, separators: 0) == SelectionToolbarSupport.compactSize,
                     "no buttons means the compact size")
    }

    // MARK: - Links

    private static func testLinks(_ suite: TestSuite) {
        suite.expect(SelectionToolbarSupport.normalizedLink("example.com") == "https://example.com",
                     "a bare host is assumed to be HTTPS")
        suite.expect(SelectionToolbarSupport.normalizedLink("https://example.com") == "https://example.com",
                     "an https link is left alone")
        suite.expect(SelectionToolbarSupport.normalizedLink("http://localhost:8080/x") == "http://localhost:8080/x",
                     "an explicit http link is left alone")
        // The original's scheme detection requires "//", so a scheme-less URI
        // such as mailto: or tel: is treated as a bare host and gets HTTPS
        // prepended. Reproduced here rather than "fixed", so the port behaves
        // as the original did.
        suite.expect(SelectionToolbarSupport.normalizedLink("mailto:a@b.com") == "https://mailto:a@b.com",
                     "a scheme-less URI gets HTTPS prepended, as the original did")
        suite.expect(SelectionToolbarSupport.normalizedLink("  example.com  ") == "https://example.com",
                     "surrounding whitespace is trimmed")
        suite.expect(SelectionToolbarSupport.looksLikeLink("example.com"),
                     "a host without spaces is a link")
        suite.expect(!SelectionToolbarSupport.looksLikeLink("two words"),
                     "a phrase with a space is not a link")
        suite.expect(!SelectionToolbarSupport.looksLikeLink(""),
                     "nothing is not a link")
    }

    // MARK: - Web search

    private static func testWebSearch(_ suite: TestSuite) {
        // The five destinations the original shipped, in order.
        suite.expect(SelectionToolbarSupport.webProviders.count == 5,
                     "the five web-search destinations are present")
        suite.expect(SelectionToolbarSupport.webProviders.map { $0.id } == [
            "google", "youdaonew", "xiaohonghsu", "youtube", "youdaoold",
        ], "the web destinations match the original's order")

        let google = SelectionToolbarSupport.webProviders[0]
        let url = SelectionToolbarSupport.webSearchURL(provider: google, text: "hello world")
        suite.expect(url != nil, "a web search produces a URL")
        suite.expect(url?.absoluteString == "https://www.google.com/search?q=hello%20world",
                     "the selection is percent-encoded into the template: \(url?.absoluteString ?? "")")
        // A selection that is itself a URL must not break the template.
        let tricky = SelectionToolbarSupport.webSearchURL(provider: google, text: "a&b=c")
        suite.expect(tricky?.absoluteString.contains("a%26b%3Dc") == true,
                     "reserved characters are encoded: \(tricky?.absoluteString ?? "")")
        // A template that is not http(s) is refused.
        let bad = SelectionToolbarSupport.WebProvider(id: "x", label: "X", symbol: "x",
                                                      urlTemplate: "ftp://example.com/{{text}}")
        suite.expect(SelectionToolbarSupport.webSearchURL(provider: bad, text: "q") == nil,
                     "a non-http template is refused")
    }

    // MARK: - The AI request

    private static func testAIRequest(_ suite: TestSuite) {
        let body = SelectionToolbarSupport.aiRequestBody(model: "test-model",
                                                          promptTemplate: "Polish this: {{text}}",
                                                          text: "hello")
        suite.expect(body != nil, "the request body encodes")
        guard let data = body,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        suite.expect(object["model"] as? String == "test-model", "the model is carried")
        suite.expect((object["temperature"] as? Double) == 0.1, "the temperature is low, as the original set it")
        suite.expect((object["stream"] as? Bool) == false, "the request does not stream")
        if let messages = object["messages"] as? [[String: Any]], messages.count == 2 {
            suite.expect(messages[0]["role"] as? String == "system", "the first message is the system prompt")
            suite.expect(messages[1]["role"] as? String == "user", "the second message is the user prompt")
            let user = messages[1]["content"] as? String ?? ""
            suite.expect(user == "Polish this: hello", "the selection is placed into the prompt: \(user)")
            suite.expect(!user.contains("{{text}}"), "the placeholder is fully replaced")
        } else {
            suite.expect(false, "the request carries two messages")
        }

        // The response read mirrors the original's choices[0].message.content.
        let good = #"{"choices":[{"message":{"content":"  the answer  "}}]}"#
        suite.expect(SelectionToolbarSupport.aiResult(from: Data(good.utf8)) == "the answer",
                     "the result is read and trimmed")
        let empty = #"{"choices":[{"message":{"content":"   "}}]}"#
        suite.expect(SelectionToolbarSupport.aiResult(from: Data(empty.utf8)) == nil,
                     "an empty result is rejected, as the original rejected it")
        let malformed = #"{"error":{"message":"rate limited"}}"#
        suite.expect(SelectionToolbarSupport.aiResult(from: Data(malformed.utf8)) == nil,
                     "an error response has no result")
        suite.expect(SelectionToolbarSupport.aiErrorMessage(from: Data(malformed.utf8)) == "rate limited",
                     "the server's error message is surfaced")
        suite.expect(SelectionToolbarSupport.aiResult(from: Data("not json".utf8)) == nil,
                     "a malformed response is nil, not a crash")
    }

    // MARK: - The catalog

    private static func testCatalogShape(_ suite: TestSuite) {
        // The four built-in AI actions, in the original's order, each with a
        // prompt that places the selection.
        suite.expect(SelectionToolbarSupport.aiPresets.count == 4,
                     "the four built-in AI actions are present")
        suite.expect(SelectionToolbarSupport.aiPresets.map { $0.id } == [
            "Polishing", "correct", "ChineseNative", "ChineseTranslation",
        ], "the AI actions match the original's order")
        suite.expect(SelectionToolbarSupport.aiPresets.allSatisfy { $0.prompt.contains("{{text}}") },
                     "every AI prompt places the selection")
        suite.expect(SelectionToolbarSupport.aiPresets.allSatisfy { !$0.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
                     "no AI prompt is empty")
        // Identifiers are unique across both catalogs, since an action is named
        // by its identifier.
        var ids = Set<String>()
        for provider in SelectionToolbarSupport.webProviders { ids.insert(provider.id) }
        for preset in SelectionToolbarSupport.aiPresets { ids.insert(preset.id) }
        suite.expect(ids.count == SelectionToolbarSupport.webProviders.count + SelectionToolbarSupport.aiPresets.count,
                     "no two actions share an identifier")
    }
}
