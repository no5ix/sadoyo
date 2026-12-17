// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import Foundation

/// The shared AI engine's pure seams: the request builder's URL and body
/// contracts, the prompt library's fill rules, the web-provider list's
/// identity and storage, and the persisted provider kinds.
///
/// `AIEngine.shared` itself is deliberately untested here: its init reads
/// UserDefaults, which the test process does not own. The key store is
/// tested behind seams (`AIKeyStore.migrateKeychainSecretsIfNeeded`), so
/// the suite never touches the live Keychain (docs/decisions/0031). Engine
/// init and the real migration are verified on the built app.
enum AIEngineTests {
    static func run(_ suite: TestSuite) {
        requestBuilder(suite)
        selectionPrompts(suite)
        webProviders(suite)
        engineKinds(suite)
        keyStoreChecks(suite)
    }

    /// The endpoint and Splash keys: preferences-backed storage, and the
    /// one-time migration out of the old Keychain items behind seams, so
    /// the test process never touches the live Keychain.
    private static func keyStoreChecks(_ suite: TestSuite) {
        let name = "vorss.tests.keystore.\(ProcessInfo.processInfo.processIdentifier)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        for account in AIKeyStore.accounts { defaults.removeObject(forKey: account) }
        defaults.removeObject(forKey: DefaultsKey.aiSecretsMigrated)

        suite.expect(AIKeyStore.secret(account: AIKeyStore.customEndpointKeyAccount, in: defaults).isEmpty
                && AIKeyStore.secret(account: AIKeyStore.splashAPIKeyAccount, in: defaults).isEmpty,
               "both keys begin empty")
        AIKeyStore.setSecret("sk-store-one", account: AIKeyStore.customEndpointKeyAccount, in: defaults)
        suite.expect(AIKeyStore.secret(account: AIKeyStore.customEndpointKeyAccount, in: defaults) == "sk-store-one"
                && defaults.string(forKey: DefaultsKey.selectionToolbarLocalAIKey) == "sk-store-one",
               "the endpoint key round-trips, stored under the pre-engine preferences key")
        AIKeyStore.setSecret("", account: AIKeyStore.customEndpointKeyAccount, in: defaults)
        // The suite's own domain, not object(forKey:): an earlier suite's
        // register(defaults:) lands in the process-wide registration domain,
        // where the registered "" would read as a stored value.
        suite.expect(defaults.persistentDomain(forName: name)?[DefaultsKey.selectionToolbarLocalAIKey] == nil,
               "an emptied key leaves no value behind in its own domain")

        var read: [String] = []
        var deleted: [String] = []
        defaults.set("sk-splash-written", forKey: DefaultsKey.notchSplashAPIKey)
        let moved = AIKeyStore.migrateKeychainSecretsIfNeeded(
            in: defaults,
            readFromKeychain: { account in
                read.append(account)
                return account == AIKeyStore.customEndpointKeyAccount ? "sk-from-keychain" : "sk-splash-keychain"
            },
            deleteFromKeychain: { deleted.append($0) })
        suite.expect(moved
                && AIKeyStore.secret(account: AIKeyStore.customEndpointKeyAccount, in: defaults) == "sk-from-keychain"
                && AIKeyStore.secret(account: AIKeyStore.splashAPIKeyAccount, in: defaults) == "sk-splash-written"
                && read == AIKeyStore.accounts && deleted == AIKeyStore.accounts
                && defaults.bool(forKey: DefaultsKey.aiSecretsMigrated),
               "a Keychain key moves, an existing preference wins, every Keychain item is deleted, and the move is marked")

        let movedAgain = AIKeyStore.migrateKeychainSecretsIfNeeded(
            in: defaults,
            readFromKeychain: { _ in "sk-never" },
            deleteFromKeychain: { _ in })
        suite.expect(!movedAgain
                && AIKeyStore.secret(account: AIKeyStore.customEndpointKeyAccount, in: defaults) == "sk-from-keychain",
               "the migration runs once: a second launch reads no Keychain at all")

        for account in AIKeyStore.accounts { defaults.removeObject(forKey: account) }
        defaults.removeObject(forKey: DefaultsKey.aiSecretsMigrated)
    }

    // MARK: - AIChatRequestBuilder

    private static func requestBuilder(_ suite: TestSuite) {
        suite.expect(AIChatRequestBuilder.endpointURL(base: "http://127.0.0.1:8000/v1")?.absoluteString
                        == "http://127.0.0.1:8000/v1/chat/completions",
                     "a plain base gains /chat/completions")
        suite.expect(AIChatRequestBuilder.endpointURL(base: "https://api.example.com/v1/")?.absoluteString
                        == "https://api.example.com/v1/chat/completions",
                     "a trailing slash is not doubled")
        suite.expect(AIChatRequestBuilder.endpointURL(base: " https://api.example.com/v1 \n")?.absoluteString
                        == "https://api.example.com/v1/chat/completions",
                     "surrounding whitespace is trimmed, https is kept")
        suite.expect(AIChatRequestBuilder.endpointURL(base: "127.0.0.1:8000/v1") == nil,
                     "a base with no scheme is rejected")
        suite.expect(AIChatRequestBuilder.endpointURL(base: "") == nil,
                     "an empty base is rejected")
        suite.expect(AIChatRequestBuilder.endpointURL(base: "ftp:/") == nil,
                     "a scheme without a host is rejected")

        let body = AIChatRequestBuilder.body(model: "Qwen-test", system: "sys", user: "usr")
        suite.expect(body["model"] as? String == "Qwen-test", "the body carries the model")
        suite.expect(body["temperature"] as? Double == 0.1, "the body keeps the toolbar's low temperature")
        suite.expect(body["stream"] as? Bool == false, "the body never streams")
        let messages = body["messages"] as? [[String: Any]]
        suite.expect(messages?.count == 2, "the body carries exactly two turns")
        suite.expect(messages?.first?["role"] as? String == "system"
                        && messages?.last?["role"] as? String == "user",
                     "the turns are one system then one user")
        suite.expect(messages?.first?["content"] as? String == "sys"
                        && messages?.last?["content"] as? String == "usr",
                     "the turns carry the given text")

        let payload = #"{"choices":[{"message":{"role":"assistant","content":"  Hi  "}}]}"#
        suite.expect(AIChatRequestBuilder.content(from: Data(payload.utf8)) == "Hi",
                     "the first choice's content is trimmed out")
        let empty = #"{"choices":[{"message":{"role":"assistant","content":"   "}}]}"#
        suite.expect(AIChatRequestBuilder.content(from: Data(empty.utf8)) == nil,
                     "whitespace-only content is no content")
        let missing = #"{"choices":[]}"#
        suite.expect(AIChatRequestBuilder.content(from: Data(missing.utf8)) == nil,
                     "no choices is no content")
        suite.expect(AIChatRequestBuilder.content(from: Data("not json".utf8)) == nil,
                     "a malformed reply is nil, not a crash")
    }

    // MARK: - AISelectionPrompt

    private static func selectionPrompts(_ suite: TestSuite) {
        let ids = AISelectionPrompt.defaults.map(\.id)
        suite.expect(ids == ["Polishing", "correct", "ChineseNative", "ChineseTranslation"],
                     "the library seeds with the toolbar's four prompts, ids verbatim")
        suite.expect(AISelectionPrompt.defaults.allSatisfy { $0.prompt.contains(AISelectionPrompt.textPlaceholder) },
                     "every default prompt carries the {{text}} placeholder")
        let filled = AISelectionPrompt(id: "x", name: "X", icon: "✨", prompt: "before {{text}} after")
            .filled(with: "SELECTION")
        suite.expect(filled == "before SELECTION after", "filled splices the selection in")
        let bare = AISelectionPrompt(id: "x", name: "X", icon: "✨", prompt: "no placeholder here")
            .filled(with: "SELECTION")
        suite.expect(bare == "no placeholder here",
                     "a prompt without the placeholder fills to itself, selection unattached")
        // Restore-Defaults keeps ids, so a selection's "custom-<id>" action
        // and stored results survive a verbatim restore.
        suite.expect(AISelectionPrompt.defaults.map(\.id) == ids
                        && AISelectionPrompt.defaults == AISelectionPrompt.defaults,
                     "a verbatim restore is id-stable and byte-stable")
    }

    // MARK: - AIWebProvider

    private static func webProviders(_ suite: TestSuite) {
        let ids = AIWebProvider.presets.map(\.id) + [AIWebProvider.doubaoPreset.id]
        suite.expect(Set(ids).count == ids.count, "preset ids are unique")
        suite.expect(AIWebProvider.doubaoPreset.url == "https://www.doubao.com/chat",
                     "the doubao preset keeps the toolbar's hard-coded site")
        let provider = AIWebProvider(id: "site", name: "Site", icon: "🌐",
                                     url: "https://example.com/chat", fillDelaySeconds: 2.5)
        let data = try? JSONEncoder().encode(provider)
        let restored = data.flatMap { try? JSONDecoder().decode(AIWebProvider.self, from: $0) }
        suite.expect(restored == provider, "a web provider round-trips through its JSON")
        suite.expect(restored?.fillDelaySeconds == 2.5,
                     "the fill delay survives the round trip, so an edited site keeps its timing")
    }

    // MARK: - AIEngineKind

    private static func engineKinds(_ suite: TestSuite) {
        suite.expect(AIEngineKind.onDevice.rawValue == "onDevice"
                        && AIEngineKind.customEndpoint.rawValue == "customEndpoint"
                        && AIEngineKind.web.rawValue == "web",
                     "the persisted raw values are stable")
        let data = try? JSONEncoder().encode(AIEngineKind.customEndpoint)
        let json = data.flatMap { String(data: $0, encoding: .utf8) }
        suite.expect(json == "\"customEndpoint\"", "a kind encodes as its raw value")
        let restored = json.flatMap { try? JSONDecoder().decode(AIEngineKind.self, from: Data($0.utf8)) }
        suite.expect(restored == .customEndpoint, "a stored kind decodes back")
        suite.expect(AIEngineKind(rawValue: "local") == nil,
                     "the legacy \"local\" string is not silently a kind; the engine migrates it")
    }
}
