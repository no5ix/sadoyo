// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Line-based editor for Defi's TOML config (~/\.config/defi/config.toml).
///
/// The Settings page edits a handful of scalar options through the vendored
/// DefiConfig model for validation, but writes go through here so the rest
/// of the file - comments, [[rules]] tables, keybindings the user wrote by
/// hand - survives untouched. Array-of-tables headers ([[rules]]) are
/// never treated as the plain [rules] section.
enum DefiConfigEditor {
    /// Sets key = value inside [section] (or at the top level when section
    /// is nil), replacing the existing assignment or inserting a new one at
    /// the end of the section. Creates the section when missing.
    static func setValue(in text: String, section: String?, key: String, value: String) -> String {
        var lines = text.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        let header = section.map { "[\($0)]" }
        var sectionStart: Int?
        var sectionEnd = lines.count
        for (index, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if header == nil {
                if trimmed.hasPrefix("[") { sectionEnd = index; break }
            } else if sectionStart == nil {
                if trimmed == header { sectionStart = index }
            } else if trimmed.hasPrefix("[") {
                sectionEnd = index
                break
            }
        }
        if let header, sectionStart == nil {
            var result = lines
            if !result.isEmpty && result.last != "" { result.append("") }
            result.append(header)
            result.append("\(key) = \(value)")
            return result.joined(separator: "\n") + "\n"
        }
        let start = (sectionStart.map { $0 + 1 }) ?? 0
        for index in start..<sectionEnd {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#"),
                  let equals = trimmed.firstIndex(of: "=") else { continue }
            let existingKey = trimmed[..<equals].trimmingCharacters(in: .whitespaces)
            if existingKey == key {
                let indent = line.prefix(while: { $0 == " " || $0 == "\t" })
                lines[index] = "\(indent)\(key) = \(value)"
                return lines.joined(separator: "\n") + "\n"
            }
        }
        lines.insert("\(key) = \(value)", at: sectionEnd)
        return lines.joined(separator: "\n") + "\n"
    }

    /// The raw right-hand side of key in [section], unparsed, or nil.
    static func value(in text: String, section: String?, key: String) -> String? {
        var inSection = section == nil
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[") {
                inSection = section.map { trimmed == "[\($0)]" } ?? false
                continue
            }
            guard inSection, !trimmed.isEmpty, !trimmed.hasPrefix("#"),
                  let equals = trimmed.firstIndex(of: "=") else { continue }
            if trimmed[..<equals].trimmingCharacters(in: .whitespaces) == key {
                return trimmed[trimmed.index(after: equals)...]
                    .trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    static func tomlBool(_ value: Bool) -> String { value ? "true" : "false" }

    static func tomlNumber(_ value: Double) -> String {
        value == value.rounded() && value.isFinite ? String(Int(value)) : String(value)
    }

    static func tomlString(_ value: String) -> String {
        "\"" + value.replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}
