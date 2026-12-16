// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import SwiftUI

/// Editor sheet for one prompt in the engine's shared library, modeled on
/// Talkify's shaping prompt editor: a name, an icon and the prompt body,
/// with a live "Try it" run through the engine's answering provider. No
/// validation and no limits, the way the Talkify editor works.
struct AISelectionPromptEditorView: View {
    @Binding var prompt: AISelectionPrompt
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var engine = AIEngine.shared
    @State private var sample = "um so the meeting tomorrow starts at ten right"
    @State private var result: String?
    @State private var failure: String?
    @State private var isTrying = false

    private var text: AISettingsStrings { FeatureStrings.aiSettings(l10n.language) }

    var body: some View {
        Form {
            Section(text.promptPickerLabel) {
                TextField(text.nameField, text: $prompt.name)
                TextField(text.iconField, text: $prompt.icon)
                TextEditor(text: $prompt.prompt)
                    .frame(minHeight: 140)
                Text(text.editorFootnote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section(text.editorTryTitle) {
                TextField(text.editorSampleTitle, text: $sample, axis: .vertical)
                    .lineLimit(2...4)
                HStack {
                    Button(isTrying ? text.editorTryingButton : text.editorTryButton) { tryPrompt() }
                        .disabled(isTrying)
                }
                if let result {
                    Text(result)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let failure {
                    Text(failure)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Section {
                HStack {
                    Button(text.editorDeleteButton, role: .destructive) {
                        onDelete()
                        dismiss()
                    }
                    Spacer()
                    Button(text.done) { dismiss() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 520, minHeight: 480)
        .padding(12)
    }

    /// Runs the filled prompt through the engine's answering provider, the
    /// same path the replacement picker takes. An answer that repeats the
    /// sample reads as the passthrough note, a thrown error shows inline.
    private func tryPrompt() {
        isTrying = true
        result = nil
        failure = nil
        let filled = prompt.filled(with: sample)
        let input = sample
        Task {
            do {
                let answer = try await engine.complete(user: filled)
                result = answer == input ? text.editorUnchanged : answer
            } catch {
                failure = error.localizedDescription
            }
            isTrying = false
        }
    }
}
