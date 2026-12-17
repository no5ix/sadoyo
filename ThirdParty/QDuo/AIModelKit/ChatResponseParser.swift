import Foundation

/// Reading the answers back. Pure, so each format's reply and stream are tested
/// on recorded bytes.
public enum ChatResponseParser {

    /// The answer text in a one-shot reply. A model's reasoning (OpenAI-format
    /// `reasoning_content`, Anthropic `thinking` blocks, Gemini parts marked
    /// `thought`) is not part of it.
    public static func text(in data: Data, format: APIFormat) throws -> String {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ModelServiceError.badResponse("The reply is not JSON")
        }
        switch format {
        case .openAI:
            guard let choices = json["choices"] as? [[String: Any]],
                  let message = choices.first?["message"] as? [String: Any] else { break }
            return message["content"] as? String ?? ""
        case .anthropic:
            guard let blocks = json["content"] as? [[String: Any]] else { break }
            return blocks.filter { $0["type"] as? String == "text" }
                .compactMap { $0["text"] as? String }.joined()
        case .gemini:
            if let text = geminiText(json) { return text }
            // A candidate without content: stopped by a safety filter or the
            // length limit. An empty answer, as the other two formats give.
            if let candidates = json["candidates"] as? [[String: Any]], !candidates.isEmpty { return "" }
        }
        throw ModelServiceError.badResponse("Unexpected reply shape")
    }

    /// What one line of a streamed reply means.
    public enum StreamEvent: Equatable {
        /// More answer text.
        case text(String)
        /// The answer is complete.
        case done
        /// The service reported an error inside the stream.
        case error(String)
        /// A line that carries no answer text (an event name, a keep-alive, a
        /// role-only or reasoning-only chunk).
        case other
    }

    /// Reads one line of a Server-Sent Events stream. All three formats put each
    /// chunk on a `data:` line; only the JSON inside differs.
    public static func streamEvent(_ line: String, format: APIFormat) -> StreamEvent {
        guard line.hasPrefix("data:") else { return .other }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payload == "[DONE]" { return .done }
        guard !payload.isEmpty, let data = payload.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .other }
        if let error = json["error"] as? [String: Any] {
            return .error(error["message"] as? String ?? json["message"] as? String ?? "The service reported an error")
        }
        switch format {
        case .openAI:
            guard let choices = json["choices"] as? [[String: Any]],
                  let delta = choices.first?["delta"] as? [String: Any],
                  let chunk = delta["content"] as? String, !chunk.isEmpty else { return .other }
            return .text(chunk)
        case .anthropic:
            switch json["type"] as? String {
            case "content_block_delta":
                guard let delta = json["delta"] as? [String: Any], delta["type"] as? String == "text_delta",
                      let chunk = delta["text"] as? String, !chunk.isEmpty else { return .other }
                return .text(chunk)
            case "message_stop":
                return .done
            case "error":
                return .error(json["message"] as? String ?? "The service reported an error")
            default:
                return .other
            }
        case .gemini:
            guard let chunk = geminiText(json), !chunk.isEmpty else { return .other }
            return .text(chunk)
        }
    }

    /// The answer text of a Gemini reply (or one streamed chunk of it), without
    /// the parts marked as thoughts. nil when there is no candidate content.
    static func geminiText(_ json: [String: Any]) -> String? {
        guard let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else { return nil }
        return parts.filter { $0["thought"] as? Bool != true }.compactMap { $0["text"] as? String }.joined()
    }

    // MARK: - Stream reasoning & token usage

    /// Whether one SSE `data:` line carries a reasoning/thinking delta.
    static func hasReasoningDelta(_ line: String, format: APIFormat) -> Bool {
        guard let json = sseJSON(line) else { return false }
        switch format {
        case .openAI:
            guard let choices = json["choices"] as? [[String: Any]],
                  let delta = choices.first?["delta"] as? [String: Any] else { return false }
            if let r = delta["reasoning"] as? String, !r.isEmpty { return true }
            if let r = delta["reasoning_content"] as? String, !r.isEmpty { return true }
            return false
        case .anthropic:
            guard json["type"] as? String == "content_block_delta",
                  let delta = json["delta"] as? [String: Any],
                  delta["type"] as? String == "thinking_delta",
                  let t = delta["thinking"] as? String else { return false }
            return !t.isEmpty
        case .gemini:
            guard let candidates = json["candidates"] as? [[String: Any]],
                  let content = candidates.first?["content"] as? [String: Any],
                  let parts = content["parts"] as? [[String: Any]] else { return false }
            return parts.contains { ($0["thought"] as? Bool == true) && (($0["text"] as? String)?.isEmpty == false) }
        }
    }

    /// Output token count carried in one SSE `data:` line, when present.
    static func streamUsageOutputTokens(_ line: String, format: APIFormat) -> Int? {
        guard let json = sseJSON(line) else { return nil }
        return usageOutputTokens(in: json, format: format, requireAnthropicMessageDelta: true)
    }

    /// Output token count carried in a one-shot reply JSON body, when present.
    static func oneShotOutputTokens(in data: Data, format: APIFormat) -> Int? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return usageOutputTokens(in: json, format: format, requireAnthropicMessageDelta: false)
    }

    private static func sseJSON(_ line: String) -> [String: Any]? {
        guard line.hasPrefix("data:") else { return nil }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        guard !payload.isEmpty, payload != "[DONE]",
              let data = payload.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json
    }

    private static func usageOutputTokens(in json: [String: Any], format: APIFormat,
                                          requireAnthropicMessageDelta: Bool) -> Int? {
        switch format {
        case .openAI:
            return (json["usage"] as? [String: Any])?["completion_tokens"] as? Int
        case .anthropic:
            if requireAnthropicMessageDelta, json["type"] as? String != "message_delta" { return nil }
            return (json["usage"] as? [String: Any])?["output_tokens"] as? Int
        case .gemini:
            guard let meta = json["usageMetadata"] as? [String: Any] else { return nil }
            let cand = meta["candidatesTokenCount"] as? Int
            let thoughts = meta["thoughtsTokenCount"] as? Int
            guard cand != nil || thoughts != nil else { return nil }
            return (cand ?? 0) + (thoughts ?? 0)
        }
    }

    // MARK: - Inline reasoning

    /// Removes complete `<think>…</think>` blocks some models print in the answer
    /// itself even with thinking off.
    public static func stripThinkTags(_ text: String) -> String {
        guard text.contains("<think>"),
              let regex = try? NSRegularExpression(pattern: "<think>[\\s\\S]*?</think>") else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
    }

    /// While streaming: the text with complete think blocks removed and anything
    /// from a still-open `<think>` onward hidden.
    static func visibleSoFar(_ raw: String) -> String {
        let text = stripThinkTags(raw)
        if let open = text.range(of: "<think>") { return String(text[..<open.lowerBound]) }
        return text
    }

    /// Drops a half-arrived `<think>` opener at the end (`<thi`), so it never
    /// flickers on screen. Only for what is shown mid-stream: at the end of the
    /// answer a trailing `<` is real text.
    static func dropTrailingPartial(of marker: String, in text: String) -> String {
        var prefix = String(marker.dropLast())
        while !prefix.isEmpty {
            if text.hasSuffix(prefix) { return String(text.dropLast(prefix.count)) }
            prefix = String(prefix.dropLast())
        }
        return text
    }
}
