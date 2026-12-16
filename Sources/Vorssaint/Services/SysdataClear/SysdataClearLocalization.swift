// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Adapted from "System Data Unpacked" v0.3.7 (MIT License,
// Copyright (c) 2026 Yigit Can Polat); see ThirdPartyNotices.
//
// The upstream app resolved strings through SwiftPM's resource bundle. In
// this app the tables ship under Contents/Resources/SysdataClear/<lang>.lproj,
// so the lookup reads those tables and follows the app language picked in
// Settings, falling back to English (upstream v0.3.7 ships en + tr only).

import Foundation

/// Looks up one Sysdata Clear interface string in the current app language.
func SysdataClearL(_ key: String, _ arguments: CVarArg...) -> String {
    let format = SysdataClearLocalization.string(for: key)
    return arguments.isEmpty ? format : String(format: format, locale: .current, arguments: arguments)
}

enum SysdataClearLocalization {
    /// Table per language code, loaded once per code. The scan probes ask
    /// for titles off the main actor, so the cache sits behind a lock.
    private nonisolated(unsafe) static var tables: [String: [String: String]] = [:]
    private static let lock = NSLock()

    static func string(for key: String) -> String {
        if let value = table(for: currentCode)[key] { return value }
        if currentCode != "en", let value = table(for: "en")[key] { return value }
        return key
    }

    /// The language the app is running in, mapped to the table's .lproj name.
    private static var currentCode: String {
        switch L10n.shared.language {
        case .enUS: return "en"
        case .ptBR: return "pt-BR"
        case .tr: return "tr"
        case .ru: return "ru"
        case .es: return "es"
        case .sk: return "sk"
        case .de: return "de"
        case .fr: return "fr"
        case .it: return "it"
        case .ja: return "ja"
        case .ko: return "ko"
        case .uk: return "uk"
        case .zhHans: return "zh-Hans"
        case .zhTW: return "zh-TW"
        case .zhHK: return "zh-HK"
        }
    }

    private static func table(for code: String) -> [String: String] {
        lock.lock()
        defer { lock.unlock() }
        if let cached = tables[code] { return cached }
        var loaded: [String: String] = [:]
        if let url = Bundle.main.url(
            forResource: "Localizable", withExtension: "strings",
            subdirectory: "SysdataClear/\(code).lproj"
        ), let dictionary = NSDictionary(contentsOf: url) as? [String: String] {
            loaded = dictionary
        }
        tables[code] = loaded
        return loaded
    }
}
