// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// Every decision the selection toolbar makes, away from the panel, the taps
/// and the network.
///
/// The toolbar is a port of a Hammerspoon spoon, and the spoon kept its
/// numbers in one file next to its HTML. Here they are in one pure layer
/// instead: the drag threshold, the pill geometry, the capture timings, the
/// provider model, the prompt templates, the search URL templates, the
/// sanitising of captured text and the redaction of a provider key. Each rule
/// is a function of its arguments, so `MetricsTests` can pin the behaviour of
/// a mouse gesture, a clipboard and an HTTP reply without a panel, a tap, a
/// pasteboard or a server.
///
/// Coordinates in the geometry helpers are top-left origin, the space a drag
/// is measured in and the space the spoon's frame math used: `y` grows
/// downward. `cocoaFrame(_:)` converts a result for AppKit, which counts from
/// the bottom of the screen.
enum SelectionToolbarSupport {
    // MARK: - Trigger

    /// The straight-line distance a left drag must reach before it counts as a
    /// text selection. Below it, a plain click on a word or a slider drag
    /// would summon the pill every time it is used.
    static let dragThresholdPoints: CGFloat = 4

    /// The pause between mouse-up and the pill appearing, so the app under the
    /// pointer has published its selection and the pointer has settled.
    static let showDelay: TimeInterval = 0.12

    /// How long the pill stays up on its own.
    static let visibleTimeout: TimeInterval = 3

    /// How long the pointer must rest on the compact pill before it expands.
    static let expandHoverDelay: TimeInterval = 0.6

    /// The pill is 48 x 49.6 points of window; the drawn bar inside it is
    /// 41.6 x 41.6, and each button is 30.4.
    static let compactWindowWidth: CGFloat = 48
    static let windowHeight: CGFloat = 49.6
    static let barSide: CGFloat = 41.6
    static let buttonSide: CGFloat = 30.4
    static let buttonGap: CGFloat = 3.2
    static let barPadding: CGFloat = 4.8
    /// One separator, its side margins and the gap that follows it.
    static let separatorWidth: CGFloat = 7.2
    /// The border and the extra slack the spoon's width math carries.
    static let widthSlack: CGFloat = 18
    /// The gap above the pointer, and the larger gap used when the pill is
    /// flipped below it because there is no room above.
    static let gapAbovePointer: CGFloat = 11.2
    static let gapBelowPointer: CGFloat = 14.4
    /// How far from the screen edge the compact pill and the expanded bar may
    /// come, in the spoon's two measures.
    static let compactEdgeInset: CGFloat = 6.4
    static let expandedEdgeInset: CGFloat = 8

    /// A drag counts when its farthest point from the press reaches the
    /// threshold. Measuring the maximum, not the end point, is what keeps a
    /// drag that comes back over its own start from being read as a click.
    static func dragDidTrigger(distance: CGFloat) -> Bool {
        distance >= dragThresholdPoints
    }

    static func dragDistance(from origin: CGPoint, to point: CGPoint) -> CGFloat {
        let dx = point.x - origin.x
        let dy = point.y - origin.y
        return (dx * dx + dy * dy).squareRoot()
    }

    /// The visible time left of the pill's three seconds: what it had banked
    /// before the pointer arrived, plus what it has spent since the pointer
    /// left. While the pointer is on the pill the caller passes a frozen
    /// `sinceShow`, which is what pauses the countdown.
    static func remainingVisibleTime(elapsedBeforeHover: TimeInterval, sinceShow: TimeInterval) -> TimeInterval {
        max(0, visibleTimeout - (elapsedBeforeHover + max(0, sinceShow)))
    }

    /// The compact pill, centred horizontally on the pointer and above it,
    /// clamped into `screen`.
    static func compactFrame(pointer: CGPoint, screen: CGRect) -> CGRect {
        let x = min(max(pointer.x - compactWindowWidth / 2, screen.minX + compactEdgeInset),
                    screen.maxX - compactWindowWidth - compactEdgeInset)
        var y = pointer.y - windowHeight - gapAbovePointer
        if y < screen.minY + compactEdgeInset { y = pointer.y + gapBelowPointer }
        y = min(max(y, screen.minY + compactEdgeInset), screen.maxY - windowHeight - compactEdgeInset)
        return CGRect(x: x, y: y, width: compactWindowWidth, height: windowHeight)
    }

    /// The expanded bar, grown around the compact pill's centre and clamped to
    /// the screen, so a pill near an edge never gets its buttons clipped.
    static func expandedFrame(compact: CGRect, barWidth: CGFloat, screen: CGRect) -> CGRect {
        let width = min(barWidth, screen.width - expandedEdgeInset * 2)
        let centre = compact.midX
        let x = min(max(centre - width / 2, screen.minX + expandedEdgeInset),
                    screen.maxX - width - expandedEdgeInset)
        return CGRect(x: x, y: compact.minY, width: width, height: compact.height)
    }

    /// The width the bar needs for its groups of buttons: padding, buttons,
    /// gaps, one separator between visible groups, and the spoon's slack.
    static func barWidth(groups: [[String]]) -> CGFloat {
        let visible = groups.filter { !$0.isEmpty }
        let buttons = visible.reduce(0) { $0 + $1.count }
        guard buttons > 0 else { return barSide }
        let separators = CGFloat(max(0, visible.count - 1))
        return widthSlack + barPadding * 2 + buttonSide * CGFloat(buttons)
            + buttonGap * CGFloat(buttons) + separatorWidth * separators
    }

    /// Turns a top-left rect into AppKit's bottom-left coordinates for a
    /// screen whose top edge sits at `screenMaxY`.
    static func cocoaFrame(_ frame: CGRect, screenMaxY: CGFloat) -> CGRect {
        CGRect(x: frame.minX, y: screenMaxY - frame.maxY, width: frame.width, height: frame.height)
    }

    // MARK: - Capture timings and text rules

    /// The settle the app that owns the selection gets before the synthetic
    /// Cmd+C, measured from the moment focus is handed back to it.
    static let captureKeystrokeDelay: TimeInterval = 0.25
    /// The first read of the pasteboard after the keystroke, the interval of
    /// the retries, and how many reads there are. Apps publish a copy
    /// asynchronously, so one read too early reads the old clipboard.
    static let captureFirstReadDelay: TimeInterval = 0.18
    static let captureRetryDelay: TimeInterval = 0.12
    static let captureMaxAttempts = 3
    /// The windows in which the app's own clipboard history is told to skip
    /// what this feature writes: the synthetic copy, and the restore.
    static let captureSuppressWindow: TimeInterval = 0.7
    static let restoreSuppressWindow: TimeInterval = 0.35
    /// How long the Accessibility fallback gets for the app that owns the
    /// selection, on top of its own per-question timeouts.
    static let accessibilityReadTimeout: TimeInterval = 0.5
    /// The bound on one whole capture. Every step of a capture is scheduled,
    /// so a capture that never answers would keep its lock and refuse every
    /// later button as busy forever; the watchdog ends it and says so. The
    /// worst honest path — focus handed back, keystroke, three reads, an
    /// Accessibility read, a restore — is well inside this.
    static let captureWatchdog: TimeInterval = 4

    // MARK: - The web AI handoff
    //
    // The spoon kept a web route next to its local model: `CHATGPT_URL`, the
    // prompt put on the pasteboard, the page opened, Cmd+V after the browser
    // has had time to come forward, Return after that. It is the rule this app
    // applies when its own provider is missing or did not answer, so a user
    // without a local server still gets an answer to the prompt they pressed.

    /// The page the spoon opened: Doubao. A user who wants ChatGPT types its
    /// address on the page, and `https://chatgpt.com/` is the address the page
    /// offers as the other choice.
    static let defaultWebFallbackURL = "https://www.doubao.com/chat"
    /// The other page the rule names, offered on the page as the alternative.
    static let chatGPTWebFallbackURL = "https://chatgpt.com/"
    /// How long the browser gets after the address opens before the paste, and
    /// how long after the paste before the Return. These are the spoon's two
    /// waits, and they are long because a browser cold-starts.
    static let webFallbackOpenDelay: TimeInterval = 5
    static let webFallbackReturnDelay: TimeInterval = 1

    /// The address to open: what the user stored, or the spoon's page when the
    /// box is empty. Only http and https are opened, and a stored address that
    /// is half-typed is refused rather than opened at the default: the page
    /// keeps what the user wrote and the panel says the address is not one.
    static func webFallbackURL(_ stored: String) -> URL? {
        let trimmed = stored.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return URL(string: defaultWebFallbackURL) }
        guard let url = URL(string: validEndpoint(trimmed) ?? "") else { return nil }
        return url
    }

    /// The reasons the web handoff answers. A provider that is not configured,
    /// an address that is not an address, and a server that did not answer,
    /// answered with an error, or answered with something that is not a reply:
    /// all of them are the provider failing, and the rule sends the prompt to
    /// the web page instead. A request the user cancelled is not a failure, and
    /// an empty selection has nothing to send, so neither hands off.
    static func fallsBackToWeb(_ failure: Failure) -> Bool {
        switch failure {
        case .noProvider, .invalidEndpoint, .invalidRequest, .tooLarge,
             .status, .invalidJSON, .noContent, .offline: return true
        case .cancelled: return false
        }
    }

    /// The longest selection the feature will handle, in characters. A whole
    /// document picked with Cmd+A is not a selection this pill is for, and a
    /// long text turns a local model request into a long upload.
    static let maxSelectedTextCharacters = 20_000

    static func textTooLong(_ text: String) -> Bool {
        text.count > maxSelectedTextCharacters
    }

    /// Trims, drops the control characters a capture brings along (a copy of a
    /// terminal block carries tabs, escapes and nulls), and bounds the length.
    static func sanitizedSelectedText(_ raw: String) -> String {
        let scalars = raw.unicodeScalars.filter { scalar in
            scalar.value == 0x0A || scalar.value == 0x09 || (scalar.value >= 0x20 && scalar.value != 0x7F)
        }
        let trimmed = String(String.UnicodeScalarView(scalars))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxSelectedTextCharacters else { return trimmed }
        return String(trimmed.prefix(maxSelectedTextCharacters))
    }

    /// True when a pasteboard payload is plain text this feature can work on.
    /// An image, a file URL, a bare path, a web archive flavour: none of them
    /// is text, and none should be sent to a model or to a search page.
    static func isPlainTextCapture(_ value: String) -> Bool {
        guard !value.isEmpty else { return false }
        if looksLikeImagePayload(value) { return false }
        if value.hasPrefix("file://") { return false }
        if value.hasPrefix("file:") { return false }
        // A single token that starts at the root is a path, not a sentence.
        if value.hasPrefix("/"), !value.contains(" "), !value.contains("\n") { return false }
        return true
    }

    static func looksLikeImagePayload(_ value: String) -> Bool {
        value.hasPrefix("data:image/")
            || value.hasPrefix("iVBORw0KGgo")
            || value.hasPrefix("/9j/")
            || value.hasPrefix("R0lGOD")
            || value.hasPrefix("UklGR")
    }

    // MARK: - Buttons

    /// One button on the bar. `id` is the stable action name; the label comes
    /// from `SelectionToolbarStrings`, and the symbol is the icon.
    struct Action: Identifiable, Equatable {
        let id: String
        let symbol: String
    }

    static let copyActionID = "copy"
    static let cutActionID = "cut"
    static let openLinkActionID = "openLink"
    static let aiMenuActionID = "aiMenu"
    static let webSearchMenuActionID = "webSearch"

    struct Layout: Equatable {
        /// Groups in display order, separators drawn between the non-empty ones.
        let groups: [[Action]]
        var actions: [Action] { groups.flatMap { $0 } }
        var isEmpty: Bool { actions.isEmpty }
    }

    /// The bar's contents from the user's switches. Copy is always there: it is
    /// why the pill exists, and a bar with no buttons would be an empty window
    /// over the user's text.
    static func layout(cutEnabled: Bool,
                       openLinkEnabled: Bool,
                       aiMenuEnabled: Bool,
                       customAIEnabled: Bool,
                       webSearchEnabled: Bool,
                       prompts: [Prompt]) -> Layout {
        var first: [Action] = [Action(id: copyActionID, symbol: "doc.on.doc")]
        if cutEnabled { first.append(Action(id: cutActionID, symbol: "scissors")) }
        if openLinkEnabled { first.append(Action(id: openLinkActionID, symbol: "arrow.up.forward.square")) }
        var ai: [Action] = []
        if aiMenuEnabled {
            ai.append(Action(id: aiMenuActionID, symbol: "sparkles"))
            if customAIEnabled {
                ai.append(contentsOf: prompts.map { Prompt.action(id: $0.id) })
            }
        }
        var web: [Action] = []
        if webSearchEnabled {
            web.append(contentsOf: webSearchSources.map { source in
                Action(id: webActionID(source.id), symbol: source.symbol)
            })
        }
        return Layout(groups: [first, ai, web])
    }

    static func webActionID(_ sourceID: String) -> String { "web.\(sourceID)" }
    static func promptActionID(_ promptID: String) -> String { "prompt.\(promptID)" }

    static func isWebAction(_ id: String) -> Bool { id.hasPrefix("web.") }
    static func isPromptAction(_ id: String) -> Bool { id.hasPrefix("prompt.") }

    // MARK: - Web search

    struct WebSearchSource: Equatable {
        let id: String
        let symbol: String
        /// `{{text}}` is replaced by the percent-encoded selection.
        let urlTemplate: String
    }

    /// The spoon's five search buttons, as data. Their ids stay as the spoon
    /// named them, because they are the label on the button: a site name is
    /// notation, like a keycap, and reads the same in every language.
    static let webSearchSources: [WebSearchSource] = [
        WebSearchSource(id: "google", symbol: "magnifyingglass",
                        urlTemplate: "https://www.google.com/search?q={{text}}"),
        WebSearchSource(id: "youdaonew", symbol: "book",
                        urlTemplate: "https://dict.youdao.com/result?word={{text}}&lang=en"),
        WebSearchSource(id: "xiaohonghsu", symbol: "character.book.closed",
                        urlTemplate: "https://www.xiaohongshu.com/search_result_ai?keyword={{text}}&source=web_explore_feed"),
        WebSearchSource(id: "youtube", symbol: "play.rectangle",
                        urlTemplate: "https://www.youtube.com/results?search_query={{text}}"),
        WebSearchSource(id: "youdaoold", symbol: "text.book.closed",
                        urlTemplate: "https://dict.youdao.com/w/{{text}}"),
    ]

    /// The characters the spoon's encoder leaves alone: the unreserved set.
    private static let unreservedCharacters =
        CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~")

    /// Percent-encodes every byte outside the unreserved set, then substitutes
    /// it into the template. A template with no `{{text}}` gets no query, so
    /// the search is refused rather than opening an unrelated page.
    static func searchURL(sourceID: String, text: String) -> URL? {
        guard let source = webSearchSources.first(where: { $0.id == sourceID }) else { return nil }
        let clean = sanitizedSelectedText(text)
        guard !clean.isEmpty, clean.count <= maxSelectedTextCharacters,
              urlTemplateHasPlaceholder(source.urlTemplate) else { return nil }
        let encoded = clean.addingPercentEncoding(withAllowedCharacters: unreservedCharacters) ?? ""
        guard !encoded.isEmpty else { return nil }
        let built = source.urlTemplate.replacingOccurrences(of: "{{text}}", with: encoded)
        guard let url = URL(string: built), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else { return nil }
        return url
    }

    static func urlTemplateHasPlaceholder(_ template: String) -> Bool {
        template.contains("{{text}}")
    }

    // MARK: - Open link

    /// Treats the selection as a browser destination: a selection with no
    /// scheme is read as HTTPS, as the spoon does. Only http and https are
    /// opened, and a selection with whitespace in it is refused: it is a
    /// sentence the user highlighted, not an address.
    static func linkURL(from text: String) -> URL? {
        let clean = sanitizedSelectedText(text)
        guard !clean.isEmpty, !clean.contains(" "), clean.count <= 2_048 else { return nil }
        let destination = schemePrefix(in: clean) == nil ? "https://\(clean)" : clean
        guard let url = URL(string: destination),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = url.host, !host.isEmpty else { return nil }
        return url
    }

    /// The `scheme:` a text already carries, or nil when it needs https.
    static func schemePrefix(in text: String) -> String? {
        guard let colon = text.firstIndex(of: ":") else { return nil }
        let prefix = text[..<colon]
        guard let first = prefix.first, first.isLetter else { return nil }
        guard prefix.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "+" || $0 == "." || $0 == "-" }) else {
            return nil
        }
        return String(prefix)
    }

    // MARK: - AI providers

    struct Provider: Codable, Equatable, Identifiable {
        let id: UUID
        var name: String
        var endpoint: String
        var model: String
        /// Typed by the user at runtime. Never logged, never in a fixture,
        /// never in an error message: see `redacting`.
        var key: String
        var enabled: Bool
        var timeoutSeconds: Int
    }

    static let maxProviders = 6
    static let minTimeoutSeconds = 5
    static let maxTimeoutSeconds = 300
    static let defaultTimeoutSeconds = 120
    static let defaultEndpoint = "http://127.0.0.1:8000/v1"
    static let defaultModel = "Qwen3-4B-Instruct-2507-4bit"
    static let defaultProviderName = "Local"
    static let nameLimit = 40
    static let endpointLimit = 512
    static let modelLimit = 128
    static let keyLimit = 512

    /// The provider a fresh install starts with: the local server the spoon
    /// talked to, with no key, since a local server has none.
    static func defaultProvider() -> Provider {
        Provider(id: UUID(), name: defaultProviderName, endpoint: defaultEndpoint,
                 model: defaultModel, key: "", enabled: true, timeoutSeconds: defaultTimeoutSeconds)
    }

    /// Decodes and re-bounds a stored list. Nothing is invented: an unreadable
    /// list yields the empty list, and the page says so. An entry whose address
    /// the user is still typing is kept, because a half-typed address is what
    /// people have in the box while they type it, and the request path refuses
    /// it with its own reason.
    static func providers(json: String) -> [Provider] {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([Provider].self, from: data) else { return [] }
        return decoded.prefix(maxProviders).map { sanitized(provider: $0) }
    }

    static func json(providers: [Provider]) -> String {
        guard !providers.isEmpty else { return "" }
        guard let data = try? JSONEncoder().encode(providers),
              let text = String(data: data, encoding: .utf8) else { return "" }
        return text
    }

    /// Trims every field and clamps each to its own limit: a name, an address,
    /// a model, a key made of nothing but spaces, and a timeout outside 5 to 300
    /// seconds. An address that is not http(s) is kept as typed, and
    /// `chatCompletionsURL(endpoint:)` is what refuses it: nothing is sent to an
    /// unknown scheme, and the page keeps what the user wrote.
    static func sanitized(provider: Provider) -> Provider {
        var clean = provider
        clean.name = clamp(provider.name.trimmingCharacters(in: .whitespacesAndNewlines), nameLimit)
        if clean.name.isEmpty { clean.name = defaultProviderName }
        clean.endpoint = clamp(provider.endpoint.trimmingCharacters(in: .whitespacesAndNewlines), endpointLimit)
        clean.model = clamp(provider.model.trimmingCharacters(in: .whitespacesAndNewlines), modelLimit)
        if clean.model.isEmpty { clean.model = defaultModel }
        clean.key = clamp(provider.key.trimmingCharacters(in: .whitespacesAndNewlines), keyLimit)
        clean.timeoutSeconds = clampedTimeout(provider.timeoutSeconds)
        return clean
    }

    static func clampedTimeout(_ seconds: Int) -> Int {
        min(max(seconds, minTimeoutSeconds), maxTimeoutSeconds)
    }

    static func validEndpoint(_ endpoint: String) -> String? {
        let trimmed = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              url.host != nil else { return nil }
        return trimmed
    }

    private static func clamp(_ text: String, _ limit: Int) -> String {
        text.count > limit ? String(text.prefix(limit)) : text
    }

    /// The chat completions endpoint of a base URL. The spoon strips the
    /// trailing slashes and appends its path; a base URL that already carries
    /// the path is left alone, so both spellings work.
    static func chatCompletionsURL(endpoint: String) -> URL? {
        guard var clean = validEndpoint(endpoint) else { return nil }
        while clean.hasSuffix("/") { clean = String(clean.dropLast()) }
        guard clean.count + "/chat/completions".count <= endpointLimit + 32 else { return nil }
        let path = clean.hasSuffix("/chat/completions") ? clean : clean + "/chat/completions"
        return URL(string: path)
    }

    // MARK: - Prompts

    struct Prompt: Equatable {
        let id: String
        let label: String
        let symbol: String
        /// The instruction, with `{{text}}` where the selection goes.
        let template: String

        static func action(id: String) -> Action {
            Action(id: promptActionID(id), symbol: promptSymbol(id))
        }

        static func promptSymbol(_ id: String) -> String {
            switch id {
            case "Polishing": return "wand.and.stars"
            case "correct": return "pencil"
            case "ChineseNative": return "character"
            case "ChineseTranslation": return "globe.asia.australia"
            default: return "sparkles"
            }
        }
    }

    static let promptPlaceholder = "{{text}}"

    /// The spoon's four custom prompt buttons, kept as data with their ids,
    /// labels and templates, so the choice of template is a table lookup a
    /// test can pin.
    static let customPrompts: [Prompt] = [
        Prompt(id: "Polishing", label: "Polishing", symbol: "wand.and.stars",
               template: SelectionToolbarPrompts.polishing),
        Prompt(id: "correct", label: "Correct", symbol: "pencil",
               template: SelectionToolbarPrompts.correct),
        Prompt(id: "ChineseNative", label: "ChineseNative", symbol: "character",
               template: SelectionToolbarPrompts.chineseNative),
        Prompt(id: "ChineseTranslation", label: "ChineseTranslation", symbol: "globe.asia.australia",
               template: SelectionToolbarPrompts.chineseTranslation),
    ]

    static func prompt(id: String) -> Prompt? {
        customPrompts.first { $0.id == id }
    }

    static func prompt(forAction id: String) -> Prompt? {
        guard isPromptAction(id) else { return nil }
        return prompt(id: String(id.dropFirst("prompt.".count)))
    }

    /// Puts the selection where the template asks for it. A template with no
    /// placeholder gets the selection appended after a blank line, which is
    /// what the spoon's single-line prompts did (they ended in ": ").
    static func renderPrompt(template: String, text: String) -> String {
        let clean = sanitizedSelectedText(text)
        guard !clean.isEmpty else { return "" }
        if template.contains(promptPlaceholder) {
            return template.replacingOccurrences(of: promptPlaceholder, with: clean)
        }
        return template.trimmingCharacters(in: .whitespacesAndNewlines) + "\n\n" + clean
    }

    /// The system line the spoon sent with every request.
    static let systemInstruction =
        "Follow the user's instruction precisely and return only the requested result."

    static let testPrompt = "Reply with the single word: ok"

    // MARK: - The AI request and its reply

    /// The most a chat server may send back. A local model answers in
    /// kilobytes; anything past this is a runaway stream, a wrong endpoint
    /// serving a page, or a proxy, and it is not decoded.
    static let maxResponseBytes = 1_048_576

    struct ChatRequestBody: Encodable {
        struct Message: Encodable {
            let role: String
            let content: String
        }
        let model: String
        let messages: [Message]
        let temperature: Double
        let stream: Bool
    }

    static func chatRequestBody(model: String, prompt: String) -> Data? {
        let body = ChatRequestBody(
            model: model,
            messages: [
                ChatRequestBody.Message(role: "system", content: systemInstruction),
                ChatRequestBody.Message(role: "user", content: prompt),
            ],
            temperature: 0.1,
            stream: false
        )
        return try? JSONEncoder().encode(body)
    }

    enum Failure: Equatable {
        case noProvider
        case invalidEndpoint
        case invalidRequest
        case tooLarge
        case status(Int)
        case invalidJSON
        case noContent
        case cancelled
        case offline
    }

    enum Outcome: Equatable {
        case text(String)
        case failure(Failure)

        var isText: Bool {
            if case .text = self { return true }
            return false
        }
    }

    /// Reads `choices[0].message.content` out of an OpenAI-compatible reply,
    /// and the server's own words out of `error.message` when it answers with
    /// an error. A reply that is a whole document, not JSON, is
    /// `invalidJSON`, never a successful empty answer.
    static func chatCompletionText(from data: Data?) -> Outcome {
        guard let data else { return .failure(.invalidJSON) }
        guard data.count <= maxResponseBytes else { return .failure(.tooLarge) }
        guard !data.isEmpty else { return .failure(.invalidJSON) }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .failure(.invalidJSON)
        }
        if let content = completionContent(in: object) { return .text(content) }
        if object["error"] != nil { return .failure(.noContent) }
        return .failure(.noContent)
    }

    private static func completionContent(in object: [String: Any]) -> String? {
        guard let choices = object["choices"] as? [Any],
              let first = choices.first as? [String: Any] else { return nil }
        let message = first["message"] as? [String: Any]
        let content = (message?["content"] as? String) ?? (first["text"] as? String)
        guard let content, !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Maps a transport failure to the one reason the feature reports. The
    /// request's own URL and the key never travel through here, so nothing on
    /// this path can quote a credential.
    static func failure(for error: Error?) -> Failure {
        guard let error = error as? URLError else { return .offline }
        switch error.code {
        case .cancelled: return .cancelled
        case .timedOut, .cannotFindHost, .cannotConnectToHost, .networkConnectionLost,
             .notConnectedToInternet, .dnsLookupFailed, .resourceUnavailable: return .offline
        default: return .offline
        }
    }

    /// A one-line reason for a failure, with no endpoint detail beyond the
    /// host the user typed themselves. Nothing here quotes a key: the header
    /// is never part of these strings.
    static func failureReason(_ failure: Failure) -> String {
        switch failure {
        case .noProvider: return "No provider is enabled."
        case .invalidEndpoint: return "The endpoint is not an http or https address."
        case .invalidRequest: return "The request could not be built."
        case .tooLarge: return "The answer was larger than the size limit."
        case .status(let code): return "The server answered \(code)."
        case .invalidJSON: return "The server answered something that is not a chat reply."
        case .noContent: return "The server gave no answer."
        case .cancelled: return "The request was cancelled."
        case .offline: return "The server did not answer."
        }
    }

    /// True when the provider's host is this machine. A local model runs on
    /// the user's own Mac, so text can go to it under the same rules text
    /// moves between two local apps; anything off this machine is a network
    /// send, and the privacy guard in the service applies to that.
    static func isLoopback(endpoint: String) -> Bool {
        guard let host = URL(string: endpoint)?.host?.lowercased() else { return false }
        return host == "127.0.0.1" || host == "::1" || host == "localhost" || host.hasPrefix("127.")
    }

    /// Replaces every occurrence of each secret with a marker, so a log line,
    /// an alert, an error string and a crash context can carry the message a
    /// server sent without carrying a key. Applied to text built from an
    /// untrusted reply, and to the endpoint, which the user may have typed
    /// with a key baked into the query.
    static func redacting(_ text: String, secrets: [String]) -> String {
        var redacted = text
        for secret in secrets where !secret.isEmpty {
            redacted = redacted.replacingOccurrences(of: secret, with: "[redacted]")
        }
        return redacted
    }

    /// The shortest form of an endpoint that is safe to show in a log: scheme
    /// and host, no user info, no query, no path.
    static func endpointLabel(_ endpoint: String) -> String {
        guard let url = URL(string: endpoint), let scheme = url.scheme, let host = url.host else {
            return "[endpoint]"
        }
        if let port = url.port { return "\(scheme)://\(host):\(port)" }
        return "\(scheme)://\(host)"
    }

    // MARK: - Replace mode

    /// Ctrl+V: Cmd+A, then Cmd+C, then the read of the field's whole contents.
    static let replaceSelectDelay: TimeInterval = 0.12
    static let replaceCopyReadDelay: TimeInterval = 0.20
    /// Applying: return focus, write the answer, Cmd+A, Cmd+V, restore.
    static let replaceActivateDelay: TimeInterval = 0.20
    static let replaceWriteDelay: TimeInterval = 0.05
    static let replaceSelectAllDelay: TimeInterval = 0.07
    static let replacePasteSettle: TimeInterval = 0.10
    /// The four answers the panel shows side by side, one per custom prompt.
    static let replacementColumns = 4

    /// A replacement card's grid: at most four across, as the spoon laid them.
    static func replacementGrid(count: Int) -> (columns: Int, rows: Int) {
        let columns = min(max(count, 1), replacementColumns)
        return (columns, (count + replacementColumns - 1) / replacementColumns)
    }

    // MARK: - The pill's model

    /// What the pill shows: the selection it was summoned for (never an
    /// invented string, empty until a capture says what was selected), the
    /// buttons, and whether it is expanded.
    struct Content: Equatable {
        var actions: [Action] = []
        var groups: [[Action]] = []
        var selectedText: String = ""
        var expanded = false
        var hovered = false

        var isEmpty: Bool { actions.isEmpty }
    }
}
