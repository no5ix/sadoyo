import Foundation

/// How a service is told how hard to think. There is no field every service
/// honours, so each knows its own (all measured against the real APIs in Flowy
/// and QDuo before they landed here).
public enum ThinkingDialect: Sendable, Equatable {
    /// DeepSeek, Doubao: `thinking: {type: disabled}` turns it off, a level goes
    /// in `reasoning_effort`.
    case switchAndEffort
    /// Qwen on DashScope: `enable_thinking: false` for every non-streaming call
    /// (DashScope refuses one with thinking on) and whenever Off is picked.
    case qwenFlag
    /// Legacy Ollama: a `/no_think` line ahead of the system prompt turns it
    /// off, a level goes in `reasoning_effort`.
    case noThinkPrefix
    /// Ollama: passes any level (including `"none"` for off) in
    /// `reasoning_effort` on `/v1/chat/completions`; `/api/show` supplies
    /// each model's own levels (`ModelInfo.reasoningLevels`) when available.
    case ollama
    /// OpenAI and any other OpenAI-compatible service: a level in
    /// `reasoning_effort`. There is no off switch: "none" sends nothing, like
    /// "", because a model without reasoning refuses the field outright.
    case effort
    /// Anthropic Messages: `thinking: {type: disabled}` turns it off; "" sends
    /// nothing, so the model does what it does by default.
    case anthropic
    /// Gemini: a level in `generationConfig.thinkingConfig.thinkingLevel`
    /// (Gemini 3 and later cannot turn thinking off; Low is the fastest).
    case gemini
    /// A gateway in front of many services (Magpie): any level goes in
    /// `reasoning_effort`, "none" included, and the gateway turns it into each
    /// upstream's own switch. Its model list says which levels each model
    /// takes (`ModelInfo.reasoningLevels`).
    case gateway
}

/// One service a user can pick: its standard, where it lives, what it is called
/// and how it thinks. The table is in `Provider.all`; `custom` is the entry for
/// a service the table does not know (a gateway such as OpenRouter, LM Studio,
/// a company proxy), whose address and standard the user supplies.
public struct Provider: Identifiable, Equatable, Sendable {
    /// Stable id, stored in config files and used for the key's Keychain account.
    public let id: String
    public let displayName: String
    /// The standard this service is called through. For `custom` this is only
    /// the default; the user picks the real one.
    public let format: APIFormat
    public let defaultURL: String
    /// "" where there is no sensible default (Doubao: the endpoint id comes from
    /// the console; custom: unknown until the list is fetched).
    public let defaultModel: String
    /// false for local servers (Ollama), which answer without a key.
    public let needsKey: Bool
    /// Where a key is created, without the scheme, for a "create one at …" link.
    public let keySite: String?
    let dialect: ThinkingDialect?
    let initialEffortValue: String

    public static let deepseek = Provider(
        id: "deepseek", displayName: "DeepSeek", format: .openAI,
        defaultURL: "https://api.deepseek.com", defaultModel: "deepseek-v4-flash",
        needsKey: true, keySite: "platform.deepseek.com", dialect: .switchAndEffort, initialEffortValue: "none")
    public static let openAI = Provider(
        id: "openai", displayName: "OpenAI", format: .openAI,
        defaultURL: "https://api.openai.com/v1", defaultModel: "gpt-4o-mini",
        needsKey: true, keySite: "platform.openai.com", dialect: .effort, initialEffortValue: "none")
    public static let anthropic = Provider(
        id: "anthropic", displayName: "Anthropic", format: .anthropic,
        defaultURL: "https://api.anthropic.com", defaultModel: "claude-haiku-5-5",
        needsKey: true, keySite: "console.anthropic.com", dialect: .anthropic, initialEffortValue: "none")
    public static let gemini = Provider(
        id: "gemini", displayName: "Gemini", format: .gemini,
        defaultURL: "https://generativelanguage.googleapis.com", defaultModel: "gemini-3.5-flash-lite",
        needsKey: true, keySite: "aistudio.google.com/apikey", dialect: .gemini, initialEffortValue: "low")
    public static let doubao = Provider(
        id: "doubao", displayName: "Doubao (Ark)", format: .openAI,
        defaultURL: "https://ark.cn-beijing.volces.com/api/v3", defaultModel: "",
        needsKey: true, keySite: "console.volcengine.com/ark", dialect: .switchAndEffort, initialEffortValue: "none")
    public static let alibaba = Provider(
        id: "alibaba", displayName: "Qwen (DashScope)", format: .openAI,
        defaultURL: "https://dashscope.aliyuncs.com/compatible-mode/v1", defaultModel: "qwen-plus",
        needsKey: true, keySite: "bailian.console.aliyun.com", dialect: .qwenFlag, initialEffortValue: "none")
    public static let ollama = Provider(
        id: "ollama", displayName: "Ollama", format: .openAI,
        defaultURL: "http://localhost:11434/v1", defaultModel: "qwen2.5:7b",
        needsKey: false, keySite: nil, dialect: .ollama, initialEffortValue: "none")
    /// Magpie, the gateway app on this Mac: one address for every service the
    /// user set up in it, no key. It speaks all three standards for every model;
    /// the OpenAI one is used because it is the one with a JSON switch, and its
    /// `reasoning_effort` reaches every upstream's own thinking switch.
    public static let magpie = Provider(
        id: "magpie", displayName: "Magpie", format: .openAI,
        defaultURL: "http://localhost:3425/v1", defaultModel: "",
        needsKey: false, keySite: nil, dialect: .gateway, initialEffortValue: "none")
    /// A service the table does not know. Its key is optional: a gateway on this
    /// machine often needs none.
    public static let custom = Provider(
        id: "custom", displayName: "Custom", format: .openAI,
        defaultURL: "http://localhost:1234/v1", defaultModel: "",
        needsKey: false, keySite: nil, dialect: nil, initialEffortValue: "none")

    /// Every provider, in the order a picker shows them.
    public static let all: [Provider] = [deepseek, openAI, anthropic, gemini, doubao, alibaba, ollama, magpie, custom]

    /// The provider with this id, or nil for an id the table does not know.
    public static func named(_ id: String) -> Provider? { all.first { $0.id == id } }

    // MARK: - Thinking

    /// How this provider is told how hard to think when called through `format`
    /// (which only differs from `self.format` for `custom`).
    public func dialect(for format: APIFormat) -> ThinkingDialect {
        if let dialect { return dialect }
        switch format {
        case .openAI:    return .effort
        case .anthropic: return .anthropic
        case .gemini:    return .gemini
        }
    }

    /// The thinking picker's choices, in order: the value stored, and its label.
    /// Each provider offers only what its API accepts.
    ///
    /// `levels` is the chosen model's `ModelInfo.reasoningLevels`, when the
    /// list was fetched and said. Only a gateway's list says, and only there is
    /// it used: the picker then offers exactly that model's levels.
    public func thinkingOptions(for format: APIFormat? = nil,
                                levels: [String]? = nil) -> [(tag: String, label: String)] {
        switch dialect(for: format ?? self.format) {
        case .qwenFlag:
            return [("", "On"), ("none", "Off")]
        case .switchAndEffort where id == "doubao":
            return [("none", "Off"), ("minimal", "Minimal"), ("low", "Low"), ("medium", "Medium"), ("high", "High")]
        case .switchAndEffort:
            return [("none", "Off"), ("high", "High"), ("max", "Max")]
        case .noThinkPrefix:
            return [("", "Default"), ("none", "Off"), ("low", "Low"), ("medium", "Medium"), ("high", "High")]
        case .effort where id == "openai":
            return [("", "Default"), ("none", "Off"), ("low", "Low"), ("medium", "Medium"), ("high", "High")]
        case .effort:
            // An unknown OpenAI-compatible service: "none" is not a level every
            // one of them accepts, so it is not offered.
            return [("", "Default"), ("low", "Low"), ("medium", "Medium"), ("high", "High")]
        case .anthropic:
            return [("none", "Off"), ("", "Default")]
        case .gemini:
            return [("", "Default"), ("low", "Low"), ("medium", "Medium"), ("high", "High")]
        case .gateway, .ollama:
            guard let levels else {
                return [("", "Default"), ("none", "Off"), ("low", "Low"), ("medium", "Medium"), ("high", "High")]
            }
            // A model that does not reason lists none: only Default, which sends nothing.
            return [("", "Default")] + levels.filter { !$0.isEmpty }.map { ($0, Self.levelLabel($0)) }
        }
    }

    static func levelLabel(_ level: String) -> String {
        switch level {
        case "none":  return "Off"
        case "xhigh": return "Extra High"
        default:      return level.prefix(1).uppercased() + level.dropFirst()
        }
    }

    /// Keeps a stored level inside what the provider accepts: an unknown one
    /// becomes "none" where there is an off switch, else "" (the model's default).
    ///
    /// A gateway or Ollama without the model's levels at hand keeps any level:
    /// it may be one the model listed (such as "xhigh" or "max"), and the
    /// service is the one that knows.
    public func clampThinking(_ effort: String, for format: APIFormat? = nil, levels: [String]? = nil) -> String {
        let d = dialect(for: format ?? self.format)
        if levels == nil && (d == .gateway || d == .ollama) { return effort }
        let tags = thinkingOptions(for: format, levels: levels).map(\.tag)
        if tags.contains(effort) { return effort }
        return tags.contains("none") ? "none" : ""
    }

    /// The level a newly picked provider starts at: off where it can be turned
    /// off (fastest for translation and other short jobs), else its fastest.
    public func initialEffort(for format: APIFormat? = nil, levels: [String]? = nil) -> String {
        clampThinking(initialEffortValue, for: format, levels: levels)
    }
}
