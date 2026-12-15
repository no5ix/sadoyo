// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import Foundation
import Security

/// Keychain storage for AI provider secrets. The app kept API keys in plain
/// UserDefaults until this engine arrived; `migratePlaintextSecret` moves one
/// over once and deletes the plaintext copy. Keys never go to UserDefaults,
/// tests, fixtures, or logs.
enum AIKeychain {
    /// The service this app owns. Derived from the bundle identifier so a
    /// Developer variant keeps its grants separate from the Release bundle,
    /// matching the app-identity rules.
    static var service: String {
        (Bundle.main.bundleIdentifier ?? "com.sadoyo.app") + ".ai"
    }

    /// The stored key for the custom AI endpoint. The account name is kept
    /// from the old UserDefaults key so a migration is traceable.
    static let customEndpointKeyAccount = "selectionToolbarLocalAIKey"
    /// The stored key for the island's Splash status endpoint.
    static let splashAPIKeyAccount = "notchSplashAPIKey"

    static func secret(account: String) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    @discardableResult
    static func setSecret(_ secret: String, account: String) -> Bool {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if secret.isEmpty {
            SecItemDelete(base as CFDictionary)
            return true
        }
        let attributes: [String: Any] = [kSecValueData as String: Data(secret.utf8)]
        let status = SecItemCopyMatching(base as CFDictionary, nil)
        if status == errSecSuccess {
            return SecItemUpdate(base as CFDictionary, attributes as CFDictionary) == errSecSuccess
        }
        guard status == errSecItemNotFound else { return false }
        var entry = base
        entry.merge(attributes) { _, new in new }
        return SecItemAdd(entry as CFDictionary, nil) == errSecSuccess
    }

    /// Moves one plaintext UserDefaults secret into the Keychain. Idempotent:
    /// with the plaintext gone it does nothing. Returns whether the store
    /// changed, so the caller can log a migration exactly once.
    @discardableResult
    static func migratePlaintextSecret(defaultsKey: String, account: String) -> Bool {
        let plaintext = UserDefaults.standard.string(forKey: defaultsKey) ?? ""
        UserDefaults.standard.removeObject(forKey: defaultsKey)
        guard !plaintext.isEmpty, secret(account: account).isEmpty else { return false }
        return setSecret(plaintext, account: account)
    }
}
