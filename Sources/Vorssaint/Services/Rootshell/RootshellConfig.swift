// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Sadoyo's managed ghostty-format config file for the rootshell terminal
/// feature. The vendored engine reads plain ghostty config syntax; Sadoyo's
/// settings page writes a small set of keys into this file, mirroring how the
/// TailRemote feature keeps the vendored host's own settings store.
enum RootshellConfig {
    /// ~/Library/Application Support/Sadoyo/rootshell
    static var directoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Sadoyo/rootshell", isDirectory: true)
    }

    static var fileURL: URL {
        directoryURL.appendingPathComponent("ghostty.config")
    }

    /// The config text implied by the feature's @AppStorage values. Empty
    /// choices are omitted so the engine's own defaults win.
    static func text(from defaults: UserDefaults = .standard) -> String {
        var lines: [String] = [
            "# Sadoyo rootshell terminal settings.",
            "# Sadoyo's Settings panel rewrites this file; edit Sadoyo's",
            "# settings page, not this file.",
        ]
        let font = defaults.string(forKey: DefaultsKey.rootshellFontFamily) ?? ""
        if !font.isEmpty { lines.append("font-family = \(font)") }
        let size = defaults.integer(forKey: DefaultsKey.rootshellFontSize)
        if size > 0 { lines.append("font-size = \(size)") }
        let theme = defaults.string(forKey: DefaultsKey.rootshellTheme) ?? ""
        if !theme.isEmpty { lines.append("theme = \(theme)") }
        let scrollback = defaults.integer(forKey: DefaultsKey.rootshellScrollback)
        if scrollback > 0 { lines.append("scrollback-limit = \(scrollback)") }
        let shell = defaults.string(forKey: DefaultsKey.rootshellShell) ?? ""
        if !shell.isEmpty { lines.append("command = \(shell)") }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Writes the config file when the rendered text differs from what is on
    /// disk. Returns true when the file changed (callers reload the engine).
    @discardableResult
    static func writeIfChanged(from defaults: UserDefaults = .standard) -> Bool {
        let desired = text(from: defaults)
        if let existing = try? String(contentsOf: fileURL, encoding: .utf8),
           existing == desired {
            return false
        }
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            try desired.write(to: fileURL, atomically: true, encoding: .utf8)
            return true
        } catch {
            NSLog("Sadoyo: failed to write rootshell terminal config: \(error)")
            return false
        }
    }
}
