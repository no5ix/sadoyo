// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

// QDuo's words, read in the language Sadoyo is showing.
//
// Upstream QDuo localized through `NSLocalizedString`, so a single global
// `L(_:)' (UI/AppChrome.swift) flowed through `Bundle.main`, and
// `Core/LocalizationOverride.swift` changed the rendered language by swapping
// `Bundle.main's class for a subclass that consults one `<code>.lproj`
// sub-bundle. That is a process-wide rewrite of the bundle every other Sadoyo
// feature reads, and it fights Sadoyo's own language switch
// (Core/Localization.swift, which every Sadoyo surface observes).
//
// So the vendored module keeps the two names — `L(_:)' and
// `LocalizationOverride' — and the two tables QDuo ships
// (`Resources/QDuoL10n/en.lproj/QDuo.strings` and its `zh-Hans` twin), and
// drops the swizzle: the language comes from Sadoyo, and the tables are read
// directly. QDuo's Simplified Chinese table is the only Chinese one upstream
// shipped, so every Chinese Sadoyo language reads it; the other languages read
// the English table, which is what QDuo itself fell back to.

import Foundation

extension Notification.Name {
    /// Posted after the language QDuo renders in changed. The vendored pages
    /// observe it and rebuild, exactly as they did upstream.
    static let appLanguageChanged = Notification.Name("AppLanguageChanged")
}

/// QDuo's string tables, resolved in Sadoyo's current language.
public enum QDuoLocale {

    /// The tables shipped in the bundle.
    public static let supportedCodes: [String] = ["en", "zh-Hans"]

    /// Sadoyo's language, as an `AppLanguage' raw value (`"zh-Hans"`,
    /// `"de"`, …). Set once at startup by `QDuoFeatureSupport`.
    public static var systemLanguageProvider: () -> String? = { nil }

    private static let lock = NSLock()
    private static var tables: [String: [String: String]] = [:]
    private static var requested: String?

    /// The user's own override inside the QDuo page, nil for "follow Sadoyo".
    public static var requestedCode: String? {
        lock.lock(); defer { lock.unlock() }
        return requested
    }

    public static func setRequestedCode(_ code: String?) {
        lock.lock()
        requested = code
        lock.unlock()
        NotificationCenter.default.post(name: .appLanguageChanged, object: nil)
    }

    /// The table the popup and the pages read right now.
    public static var effectiveCode: String {
        tableCode(requestedCode ?? systemLanguageProvider() ?? "en")
    }

    /// The locale labels, dates and numbers are formatted in.
    public static var locale: Locale { Locale(identifier: effectiveCode) }

    /// One key, in the language QDuo is showing; the key itself when no table
    /// has it, which is what `NSLocalizedString` did for a missing entry.
    public static func string(for key: String) -> String {
        let code = effectiveCode
        if let value = table(code)[key], !value.isEmpty { return value }
        if code != "en", let value = table("en")[key], !value.isEmpty { return value }
        return key
    }

    /// Drop the loaded tables, after the language changed.
    public static func reload() {
        lock.lock()
        tables.removeAll()
        lock.unlock()
    }

    /// Map any Sadoyo language onto a table QDuo ships.
    public static func tableCode(_ code: String) -> String {
        if code.hasPrefix("zh") { return "zh-Hans" }
        return "en"
    }

    /// What a language calls itself, in its own words.
    public static func nativeName(for code: String) -> String {
        switch code {
        case "en", "en-US": return "English"
        case "zh-Hans", "zh-Hant", "zh-TW", "zh-HK": return "简体中文"
        default: return code
        }
    }

    private static func table(_ code: String) -> [String: String] {
        lock.lock(); defer { lock.unlock() }
        if let loaded = tables[code] { return loaded }
        let loaded = Self.loadTable(code)
        tables[code] = loaded
        return loaded
    }

    /// `Contents/Resources/QDuoL10n/<code>.lproj/QDuo.strings`, the table
    /// `build.sh` copies out of `Resources/QDuoL10n`.
    private static func loadTable(_ code: String) -> [String: String] {
        guard let resources = Bundle.main.resourceURL else { return [:] }
        let url = resources
            .appendingPathComponent("QDuoL10n")
            .appendingPathComponent(code + ".lproj")
            .appendingPathComponent("QDuo.strings")
        guard let data = try? Data(contentsOf: url),
              let parsed = try? PropertyListSerialization.propertyList(
                  from: data,
                  options: [],
                  format: nil) as? [String: String]
        else { return [:] }
        return parsed
    }
}

/// Shim for QDuo's `Core/LocalizationOverride.swift`.
///
/// The vendored pages and the root model read `activeCode` / `locale` and call
/// `apply(code:)`. The swizzle of `Bundle.main` is gone — Sadoyo owns the
/// language of its bundle — and `apply` only records the page's own override and
/// posts the notification the pages observe.
enum LocalizationOverride {

    /// The tables QDuo ships, which is what `supportedCodes` listed.
    static var supportedCodes: [String] { QDuoLocale.supportedCodes }

    /// The QDuo page's own override, nil for "follow Sadoyo".
    static var activeCode: String? { QDuoLocale.requestedCode }

    /// The locale the vendored text is in.
    static var locale: Locale { QDuoLocale.locale }

    /// What a code calls itself.
    static func nativeName(for code: String) -> String { QDuoLocale.nativeName(for: code) }

    /// Record the page's language override. Nothing in Sadoyo's bundle
    /// resolution changes.
    static func apply(code: String?) {
        QDuoLocale.setRequestedCode(code)
    }
}
