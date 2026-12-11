// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The permanent Settings entry for Talkify. It remains discoverable on
/// unsupported systems, but preferences cannot activate services unless the
/// platform policy and the integrated runtime both report readiness.
struct TalkifySettingsView: View {
    @AppStorage("talkify.enabled") private var isEnabled = false

    private var canEnable: Bool {
        TalkifyRuntime.canEnable
    }

    var body: some View {
        Form {
            Section {
                Toggle("Enable Talkify", isOn: $isEnabled)
                    .disabled(!canEnable)
                    .onChange(of: isEnabled) { _, enabled in
                        if enabled && !canEnable {
                            isEnabled = false
                        }
                    }
            } header: {
                Text("General")
            } footer: {
                Text("Talkify provides on-device dictation and related speech tools.")
            }

            if !TalkifyAvailability.isSupported {
                Section {
                    Label {
                        Text(TalkifyAvailability.requirementMessage)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                } header: {
                    Text("System Requirements")
                }
            } else if !TalkifyRuntime.isReady {
                Section {
                    Label("Talkify's services are not connected yet.", systemImage: "hourglass")
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Setup")
                }
            }
        }
        .formStyle(.grouped)
        .padding(20)
        .onAppear {
            if !TalkifyAvailability.isSupported || !TalkifyRuntime.isReady {
                isEnabled = false
            }
        }
    }
}
