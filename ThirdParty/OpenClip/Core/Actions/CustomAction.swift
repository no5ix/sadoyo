// CustomAction.swift
// OpenClip
//
// Domain model for user-created custom actions (URL, text snippet, shell, JavaScript, AI website). Manifest-backed
// actions attach ExtensionActionRules; GUI-created ones get `.extensionPkg` chrome so they share the
// extension trash path. Shell scripts run through the shared ShellProcessRunner (one watchdog).
import Foundation

public enum CustomActionType: Codable, Sendable, Equatable, Hashable {
    case openURL(urlTemplate: String)
    case textSnippet(template: String)
    case shellScript(script: String, replaceSelection: Bool)
    case javaScript(script: String, isAsync: Bool, replaceSelection: Bool)
    /// AI website: opens `urlTemplate` in the browser, waits `waitSeconds` for the page to load,
    /// then pastes `promptTemplate` (placeholders expanded) into the frontmost window and presses Return.
    case aiWebsite(urlTemplate: String, waitSeconds: Double, promptTemplate: String)

    /// Backward compatibility helper for legacy call sites and tests.
    public static func webSearch(urlTemplate: String) -> CustomActionType {
        .openURL(urlTemplate: urlTemplate)
    }

    private enum CodingKeys: String, CodingKey {
        case openURL
        case webSearch
        case textSnippet
        case shellScript
        case javaScript
        case aiWebsite
    }

    private struct URLParams: Codable {
        let urlTemplate: String
    }

    private struct SnippetParams: Codable {
        let template: String
    }

    private struct ShellParams: Codable {
        let script: String
        let replaceSelection: Bool
    }

    private struct JSParams: Codable {
        let script: String
        let isAsync: Bool
        let replaceSelection: Bool
    }

    private struct AIWebsiteParams: Codable {
        let urlTemplate: String
        let waitSeconds: Double
        let promptTemplate: String
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if container.contains(.openURL) {
            let params = try container.decode(URLParams.self, forKey: .openURL)
            self = .openURL(urlTemplate: params.urlTemplate)
        } else if container.contains(.webSearch) {
            let params = try container.decode(URLParams.self, forKey: .webSearch)
            self = .openURL(urlTemplate: params.urlTemplate)
        } else if container.contains(.textSnippet) {
            let params = try container.decode(SnippetParams.self, forKey: .textSnippet)
            self = .textSnippet(template: params.template)
        } else if container.contains(.shellScript) {
            let params = try container.decode(ShellParams.self, forKey: .shellScript)
            self = .shellScript(script: params.script, replaceSelection: params.replaceSelection)
        } else if container.contains(.javaScript) {
            let params = try container.decode(JSParams.self, forKey: .javaScript)
            self = .javaScript(script: params.script, isAsync: params.isAsync, replaceSelection: params.replaceSelection)
        } else if container.contains(.aiWebsite) {
            let params = try container.decode(AIWebsiteParams.self, forKey: .aiWebsite)
            self = .aiWebsite(urlTemplate: params.urlTemplate, waitSeconds: params.waitSeconds, promptTemplate: params.promptTemplate)
        } else {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unknown CustomActionType"))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .openURL(let urlTemplate):
            try container.encode(URLParams(urlTemplate: urlTemplate), forKey: .openURL)
        case .textSnippet(let template):
            try container.encode(SnippetParams(template: template), forKey: .textSnippet)
        case .shellScript(let script, let replaceSelection):
            try container.encode(ShellParams(script: script, replaceSelection: replaceSelection), forKey: .shellScript)
        case .javaScript(let script, let isAsync, let replaceSelection):
            try container.encode(JSParams(script: script, isAsync: isAsync, replaceSelection: replaceSelection), forKey: .javaScript)
        case .aiWebsite(let urlTemplate, let waitSeconds, let promptTemplate):
            try container.encode(AIWebsiteParams(urlTemplate: urlTemplate, waitSeconds: waitSeconds, promptTemplate: promptTemplate), forKey: .aiWebsite)
        }
    }
}

public struct CustomAction: ConfigurableAction, ActionWithRules, Codable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let iconName: String
    public let type: CustomActionType
    public let chrome: ActionChrome
    public let rules: ExtensionActionRules?
    
    public init(
        id: String,
        title: String,
        iconName: String,
        type: CustomActionType,
        chrome: ActionChrome? = nil,
        rules: ExtensionActionRules? = nil
    ) {
        self.id = id
        self.title = title
        self.iconName = iconName
        self.type = type
        if let chrome {
            self.chrome = chrome
        } else {
            let (outputKind, rec): (ActionOutputKind, ActionResultDeliveryMode?) = switch type {
            case .openURL: (.none, nil)
            case .textSnippet: (.text, .pasteOrCopy)
            case .shellScript(_, let replaceSelection):
                replaceSelection ? (.text, .pasteOrCopy) : (.text, .copy)
            case .javaScript(_, _, let replaceSelection):
                replaceSelection ? (.text, .pasteOrCopy) : (.text, .copy)
            case .aiWebsite:
                (.none, nil)
            }
            self.chrome = ActionChrome(
                badge: .custom,
                rowStyle: .standard,
                popupBehavior: .perform,
                source: .custom,
                outputKind: outputKind,
                recommendedResult: rec
            )
        }
        self.rules = rules
    }
    
    public var icon: ActionIcon {
        ActionIcon.resolve(from: iconName)
    }

    public var preferenceIconName: String {
        iconName
    }
    
    @MainActor
    public func isEnabled(for context: ActionContext) -> Bool {
        guard let rules else {
            return !context.selection.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return rules.resolveVisibility(for: context).enabled
    }

    @MainActor
    public func matchInfo(for context: ActionContext) -> ActionMatchInfo? {
        guard let rules else { return nil }
        return rules.resolveVisibility(for: context).match
    }
    
    @MainActor
    public func perform(_ context: ActionContext) async throws -> ActionResult {
        let text = context.selection.text
        let raw: ActionResult
        switch type {
        case .openURL(let urlTemplate):
            let urlString = TextPlaceholderEngine.replacePlaceholders(in: urlTemplate, context: context, urlEncode: true)
            if let url = URL(string: urlString) {
                let sourceBundleID = context.selection.sourceApp.bundleIdentifier
                if let browserID = BrowserDetector.browserToOpen(url, sourceBundleIdentifier: sourceBundleID) {
                    raw = .openURLInApp(url: url, appBundleIdentifier: browserID)
                } else {
                    raw = .openURL(url)
                }
            } else {
                raw = .none
            }

        case .textSnippet(let template):
            let formatted = TextPlaceholderEngine.replacePlaceholders(in: template, context: context, urlEncode: false)
            raw = .text(formatted) // implicitly returned text, governed by the user's per-click preference

        case .shellScript(let script, let replaceSelection):
            let match = context.match

            var env = ProcessInfo.processInfo.environment
            env[Constants.envVarText] = text
            env.removeValue(forKey: Constants.envVarHTML)
            env.removeValue(forKey: Constants.envVarRTF)
            if let html = context.selection.html {
                env[Constants.envVarHTML] = html
            }
            if let rtf = context.selection.rtf {
                env[Constants.envVarRTF] = rtf
            }
            env[Constants.envVarMatched] = match?.matchedText ?? text
            if let bundleID = match?.sourceBundleID ?? context.selection.sourceApp.bundleIdentifier {
                env[Constants.envVarBundleID] = bundleID
            }
            if let captures = match?.captures {
                for (index, capture) in captures.enumerated() {
                    env[Constants.envVarCapturePrefix + "\(index + 1)"] = capture
                }
            }
            env[Constants.envVarLocale] = AppLocale.primaryLocaleIdentifier()
            env[Constants.envVarLanguage] = AppLocale.primaryLanguageTag()
            TextLanguageDetector.assignTextLanguage(of: text, to: &env)

            let output = try await ShellProcessRunner.run(ShellProcessRunner.Invocation(
                executableURL: URL(fileURLWithPath: "/bin/zsh"),
                arguments: ["-c", script],
                environment: env,
                stdinText: nil
            ))

            // Precedence: JSON stdout, then an existing file path (when !replaceSelection), then paste/copy.
            if let jsonResult = ShellResultMapper.actionResult(from: output.stdout, actionID: id) {
                raw = jsonResult
            } else if !replaceSelection, let fileResult = ShellResultMapper.detectFileResult(from: output.stdout) {
                raw = fileResult
            } else if !output.stdout.isEmpty {
                raw = replaceSelection ? .paste(output.stdout) : .copy(output.stdout)
            } else {
                raw = .success
            }

        case .javaScript(let script, let isAsync, let replaceSelection):
            guard let runner = CustomActionJSRunnerRegistry.runner else {
                raw = .toast(StatusFeedback(message: String(localized: "JavaScript runner unavailable"), style: .error))
                break
            }
            raw = try await runner.run(
                script: script,
                isAsync: isAsync,
                replaceSelection: replaceSelection,
                context: context,
                actionID: id
            )

        case .aiWebsite(let urlTemplate, let waitSeconds, let promptTemplate):
            let urlString = TextPlaceholderEngine.replacePlaceholders(in: urlTemplate, context: context, urlEncode: true)
            guard let url = URL(string: urlString),
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else {
                raw = .toast(StatusFeedback(message: String(localized: "The AI Website URL is not valid."), style: .error))
                break
            }
            let prompt = TextPlaceholderEngine.replacePlaceholders(in: promptTemplate, context: context, urlEncode: false)
            raw = .aiWebsiteSession(url: url, prompt: prompt, waitSeconds: waitSeconds)
        }

        return raw
    }
}

/// Implemented in OpenClip (wraps OpenClipJSHost) so Core stays free of JavaScriptCore.
@MainActor
public protocol CustomActionJSRunning: Sendable {
    func run(
        script: String,
        isAsync: Bool,
        replaceSelection: Bool,
        context: ActionContext,
        actionID: String
    ) async throws -> ActionResult
}

/// Runner injected at app startup.
@MainActor
public enum CustomActionJSRunnerRegistry {
    public static var runner: (any CustomActionJSRunning)?
}
