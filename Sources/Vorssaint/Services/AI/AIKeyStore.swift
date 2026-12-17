// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import Foundation
import Security

/// Key storage for AI provider secrets.
///
/// The shared engine (docs/decisions/0030) kept these keys in the macOS
/// Keychain. Keychain items are gated by per-app access control, and this
/// repository's workflow launches rebuilt apps — new binaries at new paths,
/// per worktree — so every build was asked for the login keychain password,
/// and "Always Allow" covered only the bundle it was clicked for. The
/// maintainer decided (docs/decisions/0031-ai-and-sill-secrets-in-plain-storage.md)
/// that these keys are not worth that prompt: `AIKeyStore` keeps them in
/// plain app preferences under the pre-engine key names, and the launch
/// migration moves the old Keychain items in and deletes them. The
/// migration is the app's only Keychain read, so at most one prompt ever
/// appears — on the first launch after the update — and no later launch
/// touches the Keychain.
///
/// Keys never go to tests, fixtures, logs, or settings exports (they sit in
/// `SettingsBackupSupport.machineStateKeys`).
enum AIKeyStore {
    /// The stored key for the custom AI endpoint. The account name is kept
    /// from the old UserDefaults key so a migration is traceable.
    static let customEndpointKeyAccount = "selectionToolbarLocalAIKey"
    /// The stored key for the island's Splash status endpoint.
    static let splashAPIKeyAccount = "notchSplashAPIKey"

    /// Both stored accounts, in migration order.
    static var accounts: [String] { [customEndpointKeyAccount, splashAPIKeyAccount] }

    /// The stored key for `account`, "" when there is none.
    static func secret(account: String, in defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: account) ?? ""
    }

    /// Stores `secret` for `account`; an empty string clears it.
    @discardableResult
    static func setSecret(_ secret: String, account: String,
                          in defaults: UserDefaults = .standard) -> Bool {
        if secret.isEmpty {
            defaults.removeObject(forKey: account)
        } else {
            defaults.set(secret, forKey: account)
        }
        return true
    }

    /// One-time move out of the old Keychain items: for each account, read
    /// the Keychain, prefer a value already in preferences, store it there,
    /// and delete the Keychain item; then mark `aiSecretsMigrated`.
    /// Idempotent: with the mark set it does nothing. `readFromKeychain` and
    /// `deleteFromKeychain` are seams so tests never touch the real
    /// Keychain. Returns whether a secret moved.
    @discardableResult
    static func migrateKeychainSecretsIfNeeded(
        in defaults: UserDefaults = .standard,
        readFromKeychain: (String) -> String = legacyKeychainSecret(account:),
        deleteFromKeychain: (String) -> Void = legacyKeychainDelete(account:)
    ) -> Bool {
        guard !defaults.bool(forKey: DefaultsKey.aiSecretsMigrated) else { return false }
        var moved = false
        for account in accounts {
            let stored = readFromKeychain(account)
            if secret(account: account, in: defaults).isEmpty && !stored.isEmpty {
                defaults.set(stored, forKey: account)
                moved = true
            }
            deleteFromKeychain(account)
        }
        defaults.set(true, forKey: DefaultsKey.aiSecretsMigrated)
        return moved
    }

    // MARK: - The old Keychain items (read once, then deleted)

    /// The service the engine's Keychain items lived under. Derived from the
    /// bundle identifier so a Developer variant cleans up its own items,
    /// matching the app-identity rules.
    static var legacyService: String {
        (Bundle.main.bundleIdentifier ?? "com.sadoyo.app") + ".ai"
    }

    private static func legacyKeychainSecret(account: String) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: legacyService,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    private static func legacyKeychainDelete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: legacyService,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
