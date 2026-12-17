import Foundation

/// Where a service's API lives, worked out from whatever address the user typed.
///
/// People paste every shape of address: the bare host (`https://api.deepseek.com`),
/// the versioned root (`https://api.openai.com/v1`), or the full chat address
/// copied out of the vendor's docs (`…/v1/chat/completions`, Ollama's
/// `…/api/chat`). `Endpoint` reduces each to one root and derives every address
/// of the format from it, so the chat request and the model list always agree.
///
///     https://api.openai.com/v1/chat/completions  (openAI)
///         base   https://api.openai.com/v1
///         chat   https://api.openai.com/v1/chat/completions
///         models https://api.openai.com/v1/models
public struct Endpoint: Equatable, Sendable {

    public let format: APIFormat
    /// The root every address of the format hangs off: for OpenAI the versioned
    /// root (`…/v1`), for Anthropic and Gemini the part before the version.
    public let base: String
    /// Gemini only: the API version the user's address named (`v1beta` unless it
    /// said `v1`).
    let geminiVersion: String

    /// nil when `url` cannot be read as an address at all.
    public init?(format: APIFormat, url: String) {
        guard let (origin, rawPath) = Self.split(url) else { return nil }
        self.format = format
        var path = rawPath
        var version = "v1beta"
        switch format {
        case .openAI:
            path = Self.stripSuffix(path, ["/chat/completions", "/completions", "/models", "/responses"])
            // Ollama's native addresses: its OpenAI-compatible API is under /v1.
            if ["/api", "/api/chat", "/api/generate", "/api/tags"].contains(path) { path = "/v1" }
            // A bare host stays bare: requests go to host/chat/completions, as
            // they always have (DeepSeek documents both that and /v1, and a proxy
            // configured that way before this package must keep working). A
            // server that wants /v1 is reached by typing it.
        case .anthropic:
            path = Self.stripSuffix(path, ["/v1/messages", "/messages", "/v1/models", "/models"])
            path = Self.stripSuffix(path, ["/v1"])
        case .gemini:
            // Only a trailing "/models" or "/models/<id>[:method]" is the
            // model part; a gateway prefix that contains "/models" is kept.
            // ("/models/v1" is a prefix and a version, not a model named v1.)
            if let r = path.range(of: "/models(/(?!v1(beta|alpha)?$)[^/]+)?$", options: .regularExpression) {
                path = String(path[..<r.lowerBound])
            }
            if path.hasSuffix("/v1") { version = "v1" }
            path = Self.stripSuffix(path, ["/v1beta", "/v1"])
        }
        self.base = origin + path
        self.geminiVersion = version
    }

    /// The address one request for an answer goes to. Only Gemini puts the model
    /// and the streaming choice in the address; the other two put them in the body.
    public func chatURL(model: String, stream: Bool) -> URL? {
        switch format {
        case .openAI:
            return URL(string: base + "/chat/completions")
        case .anthropic:
            return URL(string: base + "/v1/messages")
        case .gemini:
            let id = Self.geminiModelID(model)
            // One path segment: a "/" in an id (gateway names such as
            // google/gemini-x) is escaped rather than read as another level.
            var allowed = CharacterSet.urlPathAllowed
            allowed.remove(charactersIn: "/")
            let escaped = id.addingPercentEncoding(withAllowedCharacters: allowed) ?? id
            let method = stream ? "streamGenerateContent?alt=sse" : "generateContent"
            return URL(string: "\(base)/\(geminiVersion)/models/\(escaped):\(method)")
        }
    }

    /// The address of the model list.
    public var modelsURL: URL? {
        switch format {
        case .openAI:    return URL(string: base + "/models")
        // Both paginate; one page this size holds every model either serves today.
        case .anthropic: return URL(string: base + "/v1/models?limit=1000")
        case .gemini:    return URL(string: "\(base)/\(geminiVersion)/models?pageSize=1000")
        }
    }

    /// Ollama's native `/api/show` endpoint, derived from the service root
    /// (stripping a trailing `/v1` when present).
    public var ollamaShowURL: URL? {
        guard format == .openAI else { return nil }
        let root = Self.stripSuffix(base, ["/v1"])
        return URL(string: root + "/api/show")
    }

    /// The request headers that carry the key, in the format's own way. No key,
    /// no header: local servers such as Ollama need none.
    public func authHeaders(apiKey: String) -> [String: String] {
        var headers: [String: String] = [:]
        if format == .anthropic { headers["anthropic-version"] = "2023-06-01" }
        guard !apiKey.isEmpty else { return headers }
        switch format {
        case .openAI:    headers["Authorization"] = "Bearer \(apiKey)"
        case .anthropic: headers["x-api-key"] = apiKey
        case .gemini:    headers["x-goog-api-key"] = apiKey
        }
        return headers
    }

    /// Gemini's list names models `models/gemini-…`; the address wants the bare id.
    static func geminiModelID(_ model: String) -> String {
        model.hasPrefix("models/") ? String(model.dropFirst("models/".count)) : model
    }

    // MARK: - Parsing the typed address

    /// Splits an address into `scheme://host[:port]` and its path, without a
    /// trailing slash, query or fragment. An address typed without a scheme gets
    /// `http://` when it names this machine and `https://` otherwise.
    static func split(_ raw: String) -> (origin: String, path: String)? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") {
            text = (isLocal(URLComponents(string: "http://" + text)?.host) ? "http://" : "https://") + text
        }
        guard let comps = URLComponents(string: text), let scheme = comps.scheme?.lowercased(),
              let host = comps.percentEncodedHost?.lowercased(), !host.isEmpty else { return nil }
        // An IPv6 literal goes back in brackets, whichever way Foundation hands it over.
        let hostPart = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
        var origin = "\(scheme)://\(hostPart)"
        if let port = comps.port { origin += ":\(port)" }
        var path = comps.percentEncodedPath
        while path.hasSuffix("/") { path.removeLast() }
        return (origin, path)
    }

    /// Whether a host is this machine: only then may an address typed without
    /// a scheme go over plain http.
    static func isLocal(_ host: String?) -> Bool {
        guard let host = host?.lowercased() else { return false }
        if ["localhost", "0.0.0.0", "::1", "[::1]"].contains(host) { return true }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts[0] == "127" && parts.allSatisfy { UInt8($0) != nil }
    }

    /// Removes the first suffix in `suffixes` that `path` ends with.
    static func stripSuffix(_ path: String, _ suffixes: [String]) -> String {
        for s in suffixes where path.hasSuffix(s) { return String(path.dropLast(s.count)) }
        return path
    }
}
