// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import DefiConfig
import SwiftUI

/// The Defi settings page: the master switch for the vendored Defi helper
/// app, plus an editor for the shared `~/.config/defi/config.toml`. Form
/// edits read and validate through the vendored DefiConfig model and write
/// through `DefiConfigEditor`, so comments, `[[rules]]` and hand-written
/// keybindings survive. The helper's own menu bar item carries Defi's full
/// settings UI (workspaces, app rules, keyboard/mouse bindings); this page
/// covers the everyday knobs and the raw file.
struct DefiSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = DefiService.shared
    @AppStorage(DefaultsKey.defiEnabled) private var enabled = false
    @State private var config: Config?
    @State private var rawText = ""
    @State private var message: String?

    private var strings: DefiFeatureStrings { FeatureStrings.defi(l10n.language) }

    var body: some View {
        Form {
            Section {
                Toggle(strings.enableLabel, isOn: $enabled)
                    .onChange(of: enabled) { _, _ in DefiService.shared.syncWithPreferences() }
                Text(service.isRunning ? strings.runningLabel : strings.stoppedLabel)
                    .foregroundStyle(.secondary)
                if let statusMessage = service.statusMessage {
                    Text(statusMessage).foregroundStyle(.red)
                }
                Text(strings.permissionNote).foregroundStyle(.secondary)
            }
            Section {
                LabeledContent(strings.configPathLabel) {
                    Text(DefiService.configURL.path).font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                }
                HStack {
                    Button(strings.revealConfig) { NSWorkspace.shared.activateFileViewerSelecting([DefiService.configURL]) }
                    Button(strings.openDefiMenuBar) { DefiService.shared.start() }
                }
            }
            if let config {
                Section(strings.layoutSection) {
                    Stepper(value: Binding(get: { config.layout.gaps }, set: { write(section: "layout", key: "gaps", value: DefiConfigEditor.tomlNumber($0)) }), in: 0...32) {
                        Text("\(strings.gapsLabel): \(Int(config.layout.gaps))")
                    }
                    Stepper(value: Binding(get: { config.layout.defaultColumnWidth }, set: { write(section: "layout", key: "default_column_width", value: DefiConfigEditor.tomlNumber($0)) }), in: 0.1...1.0, step: 0.05) {
                        Text("\(strings.defaultColumnWidthLabel): \(String(format: "%.2f", config.layout.defaultColumnWidth))")
                    }
                }
                Section(strings.inputSection) {
                    Toggle(strings.focusFollowsMouseLabel, isOn: Binding(get: { config.input.focusFollowsMouse }, set: { write(section: "input", key: "focus_follows_mouse", value: DefiConfigEditor.tomlBool($0)) }))
                    Toggle(strings.mouseFollowsFocusLabel, isOn: Binding(get: { config.input.mouseFollowsFocus }, set: { write(section: "input", key: "mouse_follows_focus", value: DefiConfigEditor.tomlBool($0)) }))
                    Toggle(strings.scrollGesturesLabel, isOn: Binding(get: { config.input.scrollGestures }, set: { write(section: "input", key: "scroll_gestures", value: DefiConfigEditor.tomlBool($0)) }))
                    TextField(strings.modKeyLabel, text: Binding(get: { config.mod }, set: { write(section: nil, key: "mod", value: DefiConfigEditor.tomlString($0)) }))
                }
                Section(strings.animationSection) {
                    Toggle(strings.animationEnabledLabel, isOn: Binding(get: { config.animation.enabled }, set: { write(section: "animation", key: "enabled", value: DefiConfigEditor.tomlBool($0)) }))
                }
            }
            Section(strings.rawConfigLabel) {
                TextEditor(text: $rawText).font(.system(.body, design: .monospaced)).frame(minHeight: 260)
                Button(strings.saveRawConfig) { saveRaw() }
                if let message { Text(message).foregroundStyle(.secondary) }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(strings.title)
        .onAppear(perform: reload)
    }

    private func reload() {
        do {
            config = try Config.load(from: DefiService.configURL)
            rawText = (try? String(contentsOf: DefiService.configURL, encoding: .utf8)) ?? ""
            message = nil
        } catch {
            config = nil
            message = error.localizedDescription
        }
    }

    private func write(section: String?, key: String, value: String) {
        var text = (try? String(contentsOf: DefiService.configURL, encoding: .utf8)) ?? ""
        text = DefiConfigEditor.setValue(in: text, section: section, key: key, value: value)
        do {
            try FileManager.default.createDirectory(at: DefiService.configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: DefiService.configURL, atomically: true, encoding: .utf8)
        } catch {
            message = error.localizedDescription
            return
        }
        reload()
    }

    private func saveRaw() {
        do {
            _ = try Config.decode(Data(rawText.utf8))
            try rawText.write(to: DefiService.configURL, atomically: true, encoding: .utf8)
            message = strings.configSaved
            config = try Config.load(from: DefiService.configURL)
        } catch {
            message = strings.invalidConfig
        }
    }
}
