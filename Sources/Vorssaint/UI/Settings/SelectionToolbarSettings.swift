// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The page for the floating text-selection toolbar: the switch, and the AI
/// endpoint, model and key the AI actions talk to.
///
/// The endpoint defaults to a local OpenAI-compatible server, the same one the
/// original used, so the AI actions work against a local model with no
/// configuration; a key is only needed by providers that require one.
struct SelectionToolbarSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @AppStorage(DefaultsKey.selectionToolbarEnabled) private var enabled = false
    @AppStorage(DefaultsKey.selectionToolbarAIEndpoint) private var endpoint = SelectionToolbarDefaults.defaultEndpoint
    @AppStorage(DefaultsKey.selectionToolbarAIModel) private var model = SelectionToolbarDefaults.defaultModel
    @AppStorage(DefaultsKey.selectionToolbarAIAPIKey) private var apiKey = ""

    private var text: SelectionToolbarStrings { FeatureStrings.selectionToolbar(l10n.language) }

    var body: some View {
        Form {
            Section(text.section) {
                Toggle(text.enable, isOn: $enabled)
                    .onChange(of: enabled) { _, value in
                        SelectionToolbarService.shared.syncWithPreferences()
                        if value, !permissions.accessibility {
                            permissions.requestAccessibility()
                        }
                    }
                Text(text.footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if enabled, !permissions.accessibility {
                    Text(text.accessibilityPrompt)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section {
                TextField(text.aiEndpoint, text: $endpoint)
                    .onChange(of: endpoint) { _, _ in
                        SelectionToolbarService.shared.syncWithPreferences()
                    }
                TextField(text.aiModel, text: $model)
                    .onChange(of: model) { _, _ in
                        SelectionToolbarService.shared.syncWithPreferences()
                    }
                SecureField(text.aiAPIKey, text: $apiKey)
                    .onChange(of: apiKey) { _, _ in
                        SelectionToolbarService.shared.syncWithPreferences()
                    }
                Text(text.aiFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(!enabled)
        }
        .formStyle(.grouped)
        .accessibilityElement(children: .contain)
    }
}
