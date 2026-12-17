import Foundation

/// One model a service says it serves.
public struct ModelInfo: Identifiable, Equatable, Hashable, Sendable {
    /// What goes in the request's `model` field.
    public let id: String
    /// The service's own name for it when it gives one (Anthropic, Gemini), else
    /// the id.
    public let displayName: String
    /// The thinking levels the model takes ("none" for off), when the list
    /// says: gateways such as Magpie do, the services themselves do not (nil).
    /// Empty: the model does not reason.
    public let reasoningLevels: [String]?

    public init(id: String, displayName: String? = nil, reasoningLevels: [String]? = nil) {
        self.id = id
        self.displayName = (displayName?.isEmpty == false) ? displayName! : id
        self.reasoningLevels = reasoningLevels
    }
}

/// Reading the model-list replies. Pure: bytes in, models out, so every format
/// is tested on recorded replies without a network.
public enum ModelListParser {

    /// The models in a reply from `Endpoint.modelsURL`, in the service's order,
    /// with models that cannot answer a chat request left out. Throws when the
    /// reply is not a model list of `format` at all.
    public static func parse(_ data: Data, format: APIFormat) throws -> [ModelInfo] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ModelServiceError.badResponse("The model list is not JSON")
        }
        var models: [ModelInfo]
        switch format {
        case .openAI:
            // {"object":"list","data":[{"id":"gpt-4o", …}]}. Some servers
            // (older Ollama proxies, a few gateways) use "models" instead.
            guard let items = (json["data"] ?? json["models"]) as? [[String: Any]] else {
                throw ModelServiceError.badResponse("The model list has no \"data\"")
            }
            models = items.compactMap { item in
                guard let id = (item["id"] ?? item["name"]) as? String, !id.isEmpty else { return nil }
                return ModelInfo(id: id, displayName: item["display_name"] as? String,
                                 reasoningLevels: reasoningLevels(in: item))
            }
            models = models.filter { isChatModel($0.id) }
        case .anthropic:
            // {"data":[{"type":"model","id":"claude-…","display_name":"Claude …"}], "has_more":…}
            guard let items = json["data"] as? [[String: Any]] else {
                throw ModelServiceError.badResponse("The model list has no \"data\"")
            }
            models = items.compactMap { item in
                guard let id = item["id"] as? String, !id.isEmpty else { return nil }
                return ModelInfo(id: id, displayName: item["display_name"] as? String)
            }
        case .gemini:
            // {"models":[{"name":"models/gemini-…","displayName":"…",
            //   "supportedGenerationMethods":["generateContent", …]}]}
            guard let items = json["models"] as? [[String: Any]] else {
                throw ModelServiceError.badResponse("The model list has no \"models\"")
            }
            models = items.compactMap { item in
                guard let name = item["name"] as? String, !name.isEmpty else { return nil }
                // Embedding and image-only models do not take generateContent.
                if let methods = item["supportedGenerationMethods"] as? [String],
                   !methods.contains("generateContent") { return nil }
                return ModelInfo(id: Endpoint.geminiModelID(name), displayName: item["displayName"] as? String)
            }
        }
        // A service that lists a model twice (gateways merging upstreams) shows it once.
        var seen = Set<String>()
        return models.filter { seen.insert($0.id).inserted }
    }

    /// A gateway's word on which thinking levels a model takes. Magpie:
    /// `"reasoning": true, "reasoning_levels": ["none","low","high","max"]`
    /// (also as `"supported_reasoning_levels": [{"effort": "low"}, …]`).
    static func reasoningLevels(in item: [String: Any]) -> [String]? {
        if let levels = item["reasoning_levels"] as? [String] { return levels }
        if let items = item["supported_reasoning_levels"] as? [[String: Any]] {
            let levels = items.compactMap { $0["effort"] as? String }
            // Entries in some other shape: unknown, not "does not reason".
            if !levels.isEmpty || items.isEmpty { return levels }
        }
        if item["reasoning"] as? Bool == false { return [] }
        return nil
    }

    /// Parses Ollama's `POST /api/show` reply into the thinking levels the
    /// model supports (`"none"` for off, `[]` when the model does not think,
    /// `nil` when the reply says nothing about thinking).
    static func ollamaReasoningLevels(inShowData data: Data) -> [String]? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let thinking = json["thinking"] as? [String: Any], let values = thinking["values"] as? [Any] {
            var levels: [String] = []
            var hasTrue = false
            var hasNamedLevel = false
            for value in values {
                if let num = value as? NSNumber, CFGetTypeID(num) == CFBooleanGetTypeID() {
                    if !num.boolValue { levels.append("none") }
                    else { hasTrue = true }
                } else if let str = value as? String, !str.isEmpty {
                    levels.append(str)
                    hasNamedLevel = true
                }
            }
            if hasTrue && !hasNamedLevel { levels.append("high") }
            var seen = Set<String>()
            return levels.filter { seen.insert($0).inserted }
        }
        if let capabilities = json["capabilities"] as? [String] {
            return capabilities.contains("thinking") ? ["none", "low", "medium", "high"] : []
        }
        return nil
    }

    /// Whether an OpenAI-format model id can answer a chat request. OpenAI's own
    /// list also carries embedding, speech, image and moderation models; asking
    /// one of those for an answer is an error, so the picker leaves them out.
    /// Anything not recognisably one of those is kept.
    static func isChatModel(_ id: String) -> Bool {
        let lower = id.lowercased()
        let nonChat = ["embedding", "embed-", "whisper", "tts", "dall-e", "gpt-image", "moderation",
                       "transcribe", "-realtime", "davinci-002", "babbage-002", "sora", "rerank"]
        return !nonChat.contains { lower.contains($0) }
    }

    /// The error message inside a failed reply, in any of the three formats
    /// (`{"error":{"message":…}}` for OpenAI, Anthropic and Gemini alike, and
    /// `{"error":"…"}` for Ollama), or nil when there is none.
    public static func errorMessage(in data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let error = json["error"] as? [String: Any], let message = error["message"] as? String { return message }
        if let message = json["error"] as? String { return message }
        if let message = json["message"] as? String { return message }
        return nil
    }
}
