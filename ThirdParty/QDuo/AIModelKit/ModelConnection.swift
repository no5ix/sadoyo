import Foundation

/// Everything needed to call one model: which service, at what address, with
/// which key, through which standard, and how hard it should think.
public struct ModelConnection: Equatable, Sendable {
    /// A `Provider.id`. An id the table does not know is treated as `custom`.
    public var providerID: String
    /// The standard to call through. For a known provider, use its `format`.
    public var format: APIFormat
    /// The address as the user typed it; `endpoint` makes sense of it.
    public var url: String
    public var apiKey: String
    public var model: String
    /// A tag from `Provider.thinkingOptions`; anything else is clamped.
    public var effort: String
    /// Extra request-body fields the user typed, as a JSON object
    /// (e.g. `{"temperature": 0.2}`). Merged in last, so they win over what the
    /// package sets. Empty or not a JSON object: ignored.
    public var extraBody: String

    public init(providerID: String, format: APIFormat, url: String, apiKey: String,
                model: String, effort: String, extraBody: String = "") {
        self.providerID = providerID
        self.format = format
        self.url = url
        self.apiKey = apiKey
        self.model = model
        self.effort = effort
        self.extraBody = extraBody
    }

    public var provider: Provider { Provider.named(providerID) ?? .custom }
    public var endpoint: Endpoint? { Endpoint(format: format, url: url) }
    var dialect: ThinkingDialect { provider.dialect(for: format) }
    var clampedEffort: String { provider.clampThinking(effort, for: format) }
}

public enum ModelServiceError: LocalizedError, Equatable {
    /// The address could not be read as one.
    case badURL(String)
    /// The service answered with an error status. `message` is the service's own
    /// explanation when it gave one, else the start of the body.
    case http(status: Int, message: String)
    /// The service answered, but not in the shape the format promises.
    case badResponse(String)

    public var errorDescription: String? {
        switch self {
        case .badURL(let url):               return "Not a usable address: \(url)"
        case .http(let status, let message): return message.isEmpty ? "HTTP \(status)" : "HTTP \(status): \(message)"
        case .badResponse(let message):      return message
        }
    }

    /// The error for a reply with a non-2xx status.
    static func from(status: Int, body: Data) -> ModelServiceError {
        if let message = ModelListParser.errorMessage(in: body) {
            return .http(status: status, message: message)
        }
        let text = String(data: body, encoding: .utf8) ?? ""
        return .http(status: status, message: text.count > 300 ? String(text.prefix(300)) + "…" : text)
    }
}
