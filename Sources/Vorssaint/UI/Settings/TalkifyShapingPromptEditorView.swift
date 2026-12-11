// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct TalkifyShapingPromptEditorView: View {
    @Binding var prompt: TalkifyShapingPrompt
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section("Prompt") {
                TextField("Name", text: $prompt.name)
                Text("The system framing that prevents the model from answering spoken questions stays fixed.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                TextEditor(text: $prompt.preInstruction)
                    .frame(minHeight: 90)
            }
            Section("Advanced") {
                TextField("Closing instruction", text: $prompt.postInstruction, axis: .vertical)
                    .lineLimit(2...4)
                TextField("Example input", text: $prompt.exampleInput, axis: .vertical)
                    .lineLimit(2...4)
                TextField("Example output", text: $prompt.exampleOutput, axis: .vertical)
                    .lineLimit(2...4)
            }
            Section {
                HStack {
                    Button("Delete Prompt", role: .destructive) {
                        onDelete()
                        dismiss()
                    }
                    Spacer()
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 520, minHeight: 480)
        .padding(12)
    }
}
