import Foundation

/// Builds the one request a single system + user exchange needs, in each
/// format's own shape. Pure, so every provider's thinking knob is tested on the
/// JSON it produces.
public enum ChatRequestBuilder {

    /// The longest answer Anthropic is asked for. The field is required there
    /// and has no "as long as needed" value; this covers a long translation.
    static let anthropicMaxTokens = 8192

    /// `jsonObject` asks for a reply that is one JSON object, where the format
    /// has a switch for it (OpenAI `response_format`, Gemini `responseMimeType`;
    /// Anthropic has none, so there the prompt must ask). In the OpenAI format
    /// the messages must contain the word "json" or the call is refused, and
    /// some compatible services refuse the field outright: retry without it
    /// when the call fails.
    public static func request(_ c: ModelConnection, system: String, user: String,
                               stream: Bool, timeout: TimeInterval, jsonObject: Bool = false) throws -> URLRequest {
        guard let endpoint = c.endpoint, let url = endpoint.chatURL(model: c.model, stream: stream) else {
            throw ModelServiceError.badURL(c.url)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (field, value) in endpoint.authHeaders(apiKey: c.apiKey) {
            request.setValue(value, forHTTPHeaderField: field)
        }
        request.httpBody = try JSONSerialization.data(
            withJSONObject: body(c, system: system, user: user, stream: stream, jsonObject: jsonObject),
            options: [.sortedKeys])
        return request
    }

    /// The request body as a JSON object.
    public static func body(_ c: ModelConnection, system: String, user: String, stream: Bool,
                            jsonObject: Bool = false) -> [String: Any] {
        var body: [String: Any]
        switch c.format {
        case .openAI:
            body = openAIBody(c, system: system, user: user, stream: stream)
            if jsonObject { body["response_format"] = ["type": "json_object"] }
        case .anthropic:
            body = anthropicBody(c, system: system, user: user, stream: stream)
        case .gemini:
            body = geminiBody(c, system: system, user: user)
            if jsonObject {
                var config = body["generationConfig"] as? [String: Any] ?? [:]
                config["responseMimeType"] = "application/json"
                body["generationConfig"] = config
            }
        }
        mergeExtraBody(&body, c.extraBody)
        return body
    }

    /// Merges the user's extra fields (a JSON object string) into `body`. The
    /// user's values win; where both sides hold an object, the two are merged
    /// key by key, so `{"generationConfig": {"temperature": 0.2}}` keeps the
    /// thinking level and JSON switch the package put there.
    static func mergeExtraBody(_ body: inout [String: Any], _ extra: String) {
        guard !extra.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let data = extra.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        body = merged(body, object)
    }

    static func merged(_ base: [String: Any], _ extra: [String: Any]) -> [String: Any] {
        var result = base
        for (key, value) in extra {
            if let inner = value as? [String: Any], let existing = result[key] as? [String: Any] {
                result[key] = merged(existing, inner)
            } else {
                result[key] = value
            }
        }
        return result
    }

    // MARK: - OpenAI Chat Completions

    static func openAIBody(_ c: ModelConnection, system: String, user: String, stream: Bool) -> [String: Any] {
        let effort = c.clampedEffort
        var systemText = system
        if c.dialect == .noThinkPrefix && effort == "none" { systemText = "/no_think\n\(system)" }
        var body: [String: Any] = [
            "model": c.model,
            "messages": [["role": "system", "content": systemText], ["role": "user", "content": user]],
            "stream": stream,
        ]
        switch c.dialect {
        case .qwenFlag:
            // DashScope refuses a non-streaming call with thinking on, and models
            // that think by default refuse it unless told: off for every
            // one-shot call and whenever Off is picked. Streaming with On leaves
            // the model's default (as Flowy measured).
            if !stream || effort == "none" { body["enable_thinking"] = false }
        case .switchAndEffort:
            switch effort {
            case "":     break
            case "none": body["thinking"] = ["type": "disabled"]
            default:     body["reasoning_effort"] = effort
            }
        case .effort, .noThinkPrefix:
            if !effort.isEmpty && effort != "none" { body["reasoning_effort"] = effort }
        case .gateway, .ollama:
            if !effort.isEmpty { body["reasoning_effort"] = effort }
        case .anthropic, .gemini:
            break   // not reachable through this format's own dialects
        }
        return body
    }

    // MARK: - Anthropic Messages

    static func anthropicBody(_ c: ModelConnection, system: String, user: String, stream: Bool) -> [String: Any] {
        var body: [String: Any] = [
            "model": c.model,
            "max_tokens": anthropicMaxTokens,
            "messages": [["role": "user", "content": user]],
            "stream": stream,
        ]
        if !system.isEmpty { body["system"] = system }
        if c.clampedEffort == "none" { body["thinking"] = ["type": "disabled"] }
        return body
    }

    // MARK: - Gemini generateContent

    static func geminiBody(_ c: ModelConnection, system: String, user: String) -> [String: Any] {
        var body: [String: Any] = [
            "contents": [["role": "user", "parts": [["text": user]]]],
        ]
        if !system.isEmpty { body["systemInstruction"] = ["parts": [["text": system]]] }
        let effort = c.clampedEffort
        if !effort.isEmpty && effort != "none" {
            body["generationConfig"] = ["thinkingConfig": ["thinkingLevel": effort]]
        }
        return body
    }
}
