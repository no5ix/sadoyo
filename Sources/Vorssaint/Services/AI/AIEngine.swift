// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import AppKit
import Carbon.HIToolbox
import Combine
import Foundation

/// The shared AI engine. General's AI card is its only configuration
/// surface; the floating selection toolbar, the Ctrl+V replacement picker,
/// and Talkify Prompt Shaping are its clients. Prompts stay per-feature —
/// the engine owns the provider, the endpoint, the secrets, the web-site
/// list, and the toolbar/replacement prompt library.
///
/// One provider answers at a time. A web site fills a browser page and
/// never returns text in-process, so features that need an answer (the
/// replacement picker, dictation shaping) run on the last engine provider
/// while a web site is selected.
final class AIEngine: ObservableObject {
    static let shared = AIEngine()

    /// Global kill-switch. Every client checks `isAllowed` before a request
    /// and degrades the way it degrades for an unavailable provider. Settable
    /// so General's switch steers live sessions, not just the next launch;
    /// the write lands on the same UserDefaults key AppStorage mirrors.
    @Published var enabled: Bool {
        didSet {
            guard enabled != oldValue else { return }
            UserDefaults.standard.set(enabled, forKey: DefaultsKey.aiEnabled)
        }
    }

    /// The provider the toolbar acts through: on-device, custom endpoint,
    /// or a web site.
    @Published private(set) var providerKind: AIEngineKind {
        didSet {
            guard providerKind != oldValue else { return }
            UserDefaults.standard.set(providerKind.rawValue, forKey: DefaultsKey.aiProviderKind)
            if providerKind != .web { lastEngineKind = providerKind }
        }
    }

    /// The last provider that can answer (on-device or endpoint). The
    /// replacement picker and shaping fall back to it while a web site is
    /// selected, preserving the picker's behavior from before web
    /// providers existed.
    @Published private(set) var lastEngineKind: AIEngineKind {
        didSet {
            guard lastEngineKind != oldValue else { return }
            UserDefaults.standard.set(
                lastEngineKind.rawValue, forKey: DefaultsKey.aiLastEngineProvider)
        }
    }

    /// Identity of the web site selected when `providerKind == .web`.
    @Published private(set) var selectedWebProviderID: String {
        didSet {
            guard selectedWebProviderID != oldValue else { return }
            UserDefaults.standard.set(
                selectedWebProviderID, forKey: DefaultsKey.aiSelectedWebProviderID)
        }
    }

    /// OpenAI-compatible endpoint. The keys are adopted in place from the
    /// toolbar's original Local AI settings, so adopting users keep their
    /// base URL and model untouched.
    @Published var baseURL: String {
        didSet {
            guard baseURL != oldValue else { return }
            UserDefaults.standard.set(baseURL, forKey: DefaultsKey.selectionToolbarLocalAIBaseURL)
        }
    }
    @Published var model: String {
        didSet {
            guard model != oldValue else { return }
            UserDefaults.standard.set(model, forKey: DefaultsKey.selectionToolbarLocalAIModel)
        }
    }

    /// Browser AI sites, editable in General. The list seeds with doubao,
    /// the toolbar's original hard-coded site.
    @Published private(set) var webProviders: [AIWebProvider] {
        didSet {
            guard webProviders != oldValue else { return }
            writeCodable(webProviders, forKey: DefaultsKey.aiWebProviders)
        }
    }

    /// The prompt library shared by the toolbar's AI group and the
    /// replacement picker. Seeds with the four prompts the toolbar shipped.
    @Published private(set) var selectionPrompts: [AISelectionPrompt] {
        didSet {
            guard selectionPrompts != oldValue else { return }
            writeCodable(selectionPrompts, forKey: DefaultsKey.aiSelectionPrompts)
        }
    }

    /// The endpoint's bearer token, Keychain-backed. Plaintext lived in
    /// UserDefaults until this engine arrived.
    var apiKey: String {
        get { AIKeychain.secret(account: AIKeychain.customEndpointKeyAccount) }
        set { AIKeychain.setSecret(newValue, account: AIKeychain.customEndpointKeyAccount) }
    }

    /// The system prompt every request carries, kept from the toolbar's
    /// original Local AI calls.
    static let systemPrompt =
        "Follow the user's instruction precisely and return only the requested result."

    private init() {
        let defaults = UserDefaults.standard
        Self.migrateSecretsIfNeeded()
        Self.migrateProviderChoiceIfNeeded()

        enabled = defaults.object(forKey: DefaultsKey.aiEnabled) as? Bool ?? true
        providerKind = AIEngineKind(
            rawValue: defaults.string(forKey: DefaultsKey.aiProviderKind) ?? "")
            ?? .customEndpoint
        lastEngineKind = AIEngineKind(
            rawValue: defaults.string(forKey: DefaultsKey.aiLastEngineProvider) ?? "")
            ?? .customEndpoint
        selectedWebProviderID =
            defaults.string(forKey: DefaultsKey.aiSelectedWebProviderID) ?? "doubao"
        baseURL = defaults.string(forKey: DefaultsKey.selectionToolbarLocalAIBaseURL) ?? ""
        model = defaults.string(forKey: DefaultsKey.selectionToolbarLocalAIModel) ?? ""

        // A missing store seeds with doubao, the toolbar's original site;
        // an emptied store the user left decodes as-is, so removing the
        // last site stays removed.
        webProviders = Self.readCodable(
            [AIWebProvider].self, forKey: DefaultsKey.aiWebProviders)
            ?? [AIWebProvider.doubaoPreset]
        let storedPrompts = Self.readCodable(
            [AISelectionPrompt].self, forKey: DefaultsKey.aiSelectionPrompts)
        selectionPrompts =
            (storedPrompts?.isEmpty == false ? storedPrompts : nil) ?? AISelectionPrompt.defaults
    }

    // MARK: - Selection

    /// Selects an answering provider (on-device or endpoint).
    func selectEngine(_ kind: AIEngineKind) {
        precondition(kind != .web, "web providers are selected by id")
        providerKind = kind
    }

    /// Selects a web site by id. An unknown id keeps the previous selection;
    /// deleting the selected site must not strand the toolbar on a dead id.
    func selectWebProvider(id: String) {
        guard webProviders.contains(where: { $0.id == id }) else { return }
        selectedWebProviderID = id
        providerKind = .web
    }

    var selectedWebProvider: AIWebProvider? {
        webProviders.first { $0.id == selectedWebProviderID }
    }

    /// The provider a feature that needs an answer (replacement picker,
    /// shaping) runs through, never a web site.
    var answeringKind: AIEngineKind {
        providerKind == .web ? lastEngineKind : providerKind
    }

    var isAllowed: Bool { enabled }

    // MARK: - Availability

    /// Nil when the selected provider can answer now; otherwise one
    /// sentence Settings shows beside the AI card, and the same sentence
    /// clients surface when they degrade.
    func providerUnavailabilityReason() -> String? {
        if !enabled { return "AI is off. Turn it on in Settings under General, AI." }
        switch providerKind {
        case .web:
            // A web site never answers in-process; nothing to gate.
            return nil
        case .customEndpoint:
            let base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            if base.isEmpty { return "Add a server URL in Settings under General, AI." }
            if baseURLNeedsScheme(base) == nil { return "The AI server URL is not valid." }
            return nil
        case .onDevice:
            return AIOnDeviceModel.availabilityReason()
        }
    }

    /// Availability of the provider that answers text requests today
    /// (`answeringKind`), for the picker and shaping.
    func answeringUnavailabilityReason() -> String? {
        if !enabled { return "AI is off. Turn it on in Settings under General, AI." }
        switch answeringKind {
        case .web:
            return nil
        case .onDevice:
            return AIOnDeviceModel.availabilityReason()
        case .customEndpoint:
            let base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            if base.isEmpty { return "Add a server URL in Settings under General, AI." }
            if baseURLNeedsScheme(base) == nil { return "The AI server URL is not valid." }
            return nil
        }
    }

    // MARK: - Requests

    /// One-turn completion through the answering provider. Throws
    /// `AIEngineError` on every failure; callers show it inline.
    func complete(user: String, timeout: TimeInterval = 120) async throws -> String {
        try await complete(
            system: Self.systemPrompt, user: user,
            kind: answeringKind, timeout: timeout)
    }

    func complete(
        system: String, user: String,
        kind: AIEngineKind, timeout: TimeInterval
    ) async throws -> String {
        if !enabled { throw AIEngineError.disabled }
        switch kind {
        case .web:
            throw AIEngineError.webProviderCannotAnswer
        case .onDevice:
            return try await AIOnDeviceModel.complete(system: system, prompt: user)
        case .customEndpoint:
            return try await completeViaEndpoint(
                system: system, user: user, timeout: timeout)
        }
    }

    private func completeViaEndpoint(
        system: String, user: String, timeout: TimeInterval
    ) async throws -> String {
        guard let url = AIChatRequestBuilder.endpointURL(base: baseURL) else {
            throw AIEngineError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let key = apiKey
        if !key.isEmpty {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        let body = AIChatRequestBuilder.body(model: model, system: system, user: user)
        guard let bodyData = try? JSONSerialization.data(withJSONObject: body) else {
            throw AIEngineError.encodingFailed
        }
        request.httpBody = bodyData
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw AIEngineError.httpStatus(http.statusCode)
        }
        guard let content = AIChatRequestBuilder.content(from: data) else {
            throw AIEngineError.noContent
        }
        return content
    }

    /// Rejects bases without a scheme and host (the builder's check).
    private func baseURLNeedsScheme(_ base: String) -> URL? {
        AIChatRequestBuilder.endpointURL(base: base)
    }

    // MARK: - Web site fill

    /// Copies the filled prompt, opens the site, and after the site's own
    /// delay posts ⌘V and Return. The toolbar's original doubao fill, now
    /// generic over every configured site. No result ever comes back;
    /// answering features must not call this.
    func fillWebProvider(_ provider: AIWebProvider, prompt: String) {
        guard let url = URL(string: provider.url) else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(prompt, forType: .string)
        NSWorkspace.shared.open(url)
        let delay = max(0, provider.fillDelaySeconds)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            Self.pasteKey()
            Self.returnKey()
        }
    }

    private static func pasteKey() {
        postKey(kVK_ANSI_V, flags: .maskCommand)
    }

    private static func returnKey() {
        postKey(kVK_Return, flags: [])
    }

    private static func postKey(_ keyCode: Int, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .combinedSessionState)
        let key = CGKeyCode(keyCode)
        guard
            let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
        else { return }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    // MARK: - Prompt library

    func updateSelectionPrompt(_ prompt: AISelectionPrompt) {
        guard let index = selectionPrompts.firstIndex(where: { $0.id == prompt.id }) else { return }
        selectionPrompts[index] = prompt
    }

    @discardableResult
    func addSelectionPrompt(name: String = "New Prompt", icon: String = "✨") -> AISelectionPrompt {
        let prompt = AISelectionPrompt(
            id: "custom-\(UUID().uuidString.prefix(8))",
            name: name, icon: icon,
            prompt: "\(AISelectionPrompt.textPlaceholder)")
        selectionPrompts.append(prompt)
        return prompt
    }

    func removeSelectionPrompt(id: String) {
        selectionPrompts.removeAll { $0.id == id }
    }

    /// Re-seeds the four prompts the toolbar shipped, verbatim.
    func restoreDefaultSelectionPrompts() {
        selectionPrompts = AISelectionPrompt.defaults
    }

    // MARK: - Web provider list

    func updateWebProvider(_ provider: AIWebProvider) {
        guard let index = webProviders.firstIndex(where: { $0.id == provider.id }) else { return }
        webProviders[index] = provider
    }

    @discardableResult
    func addWebProvider(_ preset: AIWebProvider) -> AIWebProvider {
        var id = preset.id
        if webProviders.contains(where: { $0.id == id }) {
            id = "site-\(UUID().uuidString.prefix(8))"
        }
        let provider = AIWebProvider(
            id: id, name: preset.name, icon: preset.icon,
            url: preset.url, fillDelaySeconds: preset.fillDelaySeconds)
        webProviders.append(provider)
        return provider
    }

    func removeWebProvider(id: String) {
        webProviders.removeAll { $0.id == id }
        if selectedWebProviderID == id, let first = webProviders.first {
            selectedWebProviderID = first.id
        }
    }

    // MARK: - Migrations

    /// Moves the endpoint key and the Splash key from plain UserDefaults
    /// into the Keychain once, deleting the plaintext copies. Runs on first
    /// launch after the update; idempotent.
    private static func migrateSecretsIfNeeded() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: DefaultsKey.aiSecretsMigrated) else { return }
        // Already migrated once: ensure the plaintext copies stayed deleted.
        defaults.removeObject(forKey: DefaultsKey.selectionToolbarLocalAIKey)
        defaults.removeObject(forKey: DefaultsKey.notchSplashAPIKey)
        defaults.set(true, forKey: DefaultsKey.aiSecretsMigrated)
    }

    /// First launch after the update: move both plaintext keys, then mark.
    static func migrateSecretsOnLaunchIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: DefaultsKey.aiSecretsMigrated) else { return }
        AIKeychain.migratePlaintextSecret(
            defaultsKey: DefaultsKey.selectionToolbarLocalAIKey,
            account: AIKeychain.customEndpointKeyAccount)
        AIKeychain.migratePlaintextSecret(
            defaultsKey: DefaultsKey.notchSplashAPIKey,
            account: AIKeychain.splashAPIKeyAccount)
        defaults.set(true, forKey: DefaultsKey.aiSecretsMigrated)
    }

    /// The toolbar's provider switch stored "local" / "web"; carry the
    /// choice over to the engine's kinds once, keeping web users on doubao.
    private static func migrateProviderChoiceIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: DefaultsKey.aiProviderKindMigrated) else { return }
        switch defaults.string(forKey: DefaultsKey.selectionToolbarProvider) {
        case "web":
            defaults.set(AIEngineKind.web.rawValue, forKey: DefaultsKey.aiProviderKind)
        default:
            defaults.set(AIEngineKind.customEndpoint.rawValue, forKey: DefaultsKey.aiProviderKind)
        }
        defaults.set(AIEngineKind.customEndpoint.rawValue,
                     forKey: DefaultsKey.aiLastEngineProvider)
        defaults.set(true, forKey: DefaultsKey.aiProviderKindMigrated)
    }

    // MARK: - Codable storage

    private static func readCodable<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func writeCodable<T: Encodable>(_ value: T, forKey key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

/// Every way a request can fail, with one sentence per case, in the words
/// the toolbar's result panels already used.
enum AIEngineError: LocalizedError {
    case disabled
    case webProviderCannotAnswer
    case onDeviceUnavailable
    case invalidURL
    case encodingFailed
    case httpStatus(Int)
    case noContent

    var errorDescription: String? {
        switch self {
        case .disabled:
            "AI is off. Turn it on in Settings under General, AI."
        case .webProviderCannotAnswer:
            "This AI site cannot answer the replacement picker. Pick a server or the on-device model."
        case .onDeviceUnavailable:
            AIOnDeviceModel.availabilityReason()
            ?? "Apple's on-device model is not available on this Mac"
        case .invalidURL:
            "Invalid AI server URL."
        case .encodingFailed:
            "Could not encode the AI request."
        case .httpStatus(let status):
            "AI request failed (HTTP \(status))."
        case .noContent:
            "The AI server returned no result."
        }
    }
}
