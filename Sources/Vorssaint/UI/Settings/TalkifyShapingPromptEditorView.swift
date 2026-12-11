// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct TalkifyShapingPromptEditorView: View {
    @Binding var prompt: TalkifyShapingPrompt
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var sample = "um what time does does the meeting start you know tomorrow"
    @State private var result: String?
    @State private var isTrying = false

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
            Section("Try it") {
                Text("Run the selected prompt against a sample transcript. This uses the same on-device shaping service as dictation.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                TextEditor(text: $sample)
                    .frame(minHeight: 64)
                HStack {
                    Button(isTrying ? "Trying…" : "Try Prompt") { tryPrompt() }
                        .disabled(isTrying || !TalkifyRuntime.canEnable)
                    if let result {
                        Text(result)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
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

    private func tryPrompt() {
        guard #available(macOS 26.0, *), TalkifyRuntime.canEnable else { return }
        isTrying = true
        result = nil
        let service = TalkifyPromptShapingService(client: .live)
        let currentPrompt = prompt
        let currentSample = sample
        Task {
            let shaped = await service.shape(currentSample, with: currentPrompt)
            result = shaped == currentSample ? "The transcript was returned unchanged." : shaped
            isTrying = false
        }
    }
}
