import Foundation

/// The wire standard a model service speaks. Almost every service — the big
/// vendors, local servers such as Ollama and LM Studio, and gateways such as
/// Magpie or OpenRouter — speaks one of these three, so these three are all a
/// client needs to talk to any of them.
public enum APIFormat: String, CaseIterable, Codable, Sendable {
    /// OpenAI Chat Completions: `POST …/chat/completions`, `GET …/models`,
    /// `Authorization: Bearer <key>`.
    case openAI = "openai"
    /// Anthropic Messages: `POST …/v1/messages`, `GET …/v1/models`,
    /// `x-api-key: <key>` plus `anthropic-version`.
    case anthropic = "anthropic"
    /// Google Gemini: `POST …/v1beta/models/<model>:generateContent`,
    /// `GET …/v1beta/models`, `x-goog-api-key: <key>`.
    case gemini = "gemini"

    /// How the format is named in a picker.
    public var displayName: String {
        switch self {
        case .openAI:    return "OpenAI"
        case .anthropic: return "Anthropic"
        case .gemini:    return "Gemini"
        }
    }
}
