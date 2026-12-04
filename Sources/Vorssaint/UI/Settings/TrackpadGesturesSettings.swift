// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The page for the trackpad gestures: the master switch and one switch per
/// gesture.
///
/// The gestures are on one page because they are read from one event tap on
/// the trackpad's gesture stream. Spread across the Mouse page, the feature
/// would need a tap per section and an order between them, which is exactly
/// what makes a gesture fire twice or not at all.
struct TrackpadGesturesSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var service = TrackpadGestureService.shared
    @AppStorage(DefaultsKey.trackpadGesturesEnabled) private var enabled = false
    @AppStorage(DefaultsKey.trackpadGesturesMiddleClickEnabled) private var middleClickEnabled = false
    @AppStorage(DefaultsKey.trackpadGesturesCloseWindowEnabled) private var closeWindowEnabled = false
    @AppStorage(DefaultsKey.trackpadGesturesQuitAppEnabled) private var quitAppEnabled = false

    private var text: TrackpadGestureStrings { FeatureStrings.trackpadGestures(l10n.language) }

    var body: some View {
        Form {
            Section(text.section) {
                Toggle(text.enable, isOn: $enabled)
                    .onChange(of: enabled) { _, value in
                        TrackpadGestureService.shared.syncWithPreferences()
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

            // Every gesture is opt-in. A circle that closes windows and a
            // circle that quits applications are two of the most destructive
            // things a trackpad can be asked to do, so neither is on for
            // anybody until they put it on.
            Section {
                Toggle(text.middleClick, isOn: $middleClickEnabled)
                    .onChange(of: middleClickEnabled) { _, _ in
                        TrackpadGestureService.shared.syncWithPreferences()
                    }
                Text(text.middleClickCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle(text.closeWindow, isOn: $closeWindowEnabled)
                    .onChange(of: closeWindowEnabled) { _, _ in
                        TrackpadGestureService.shared.syncWithPreferences()
                    }

                Toggle(text.quitApp, isOn: $quitAppEnabled)
                    .onChange(of: quitAppEnabled) { _, _ in
                        TrackpadGestureService.shared.syncWithPreferences()
                    }
            }
            .disabled(!enabled)
        }
        .formStyle(.grouped)
        .accessibilityElement(children: .contain)
    }
}
