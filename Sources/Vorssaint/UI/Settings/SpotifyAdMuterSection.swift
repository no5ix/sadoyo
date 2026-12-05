// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The "Spotify ad muter" section of the General page: the switch, the Thai
/// rule, and the one thing the user has to grant before a mute can land.
///
/// The learned-advertisement list is managed by teaching tracks with the
/// shortcut rather than by tending a table here, the same way the original
/// worked; the count is shown only to explain a silent feature.
struct SpotifyAdMuterSection: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = SpotifyAdMuterService.shared
    @AppStorage(DefaultsKey.spotifyAdMuterEnabled) private var enabled = false
    @AppStorage(DefaultsKey.spotifyAdMuterThaiRuleEnabled) private var thaiRuleEnabled = true

    private var text: SpotifyAdMuterStrings { FeatureStrings.spotifyAdMuter(l10n.language) }

    var body: some View {
        SettingsCard(title: text.section) {
            SettingsRow(symbol: "speaker.slash", title: text.enable, caption: text.footer) {
                Toggle(text.enable, isOn: $enabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .onChange(of: enabled) { _, _ in
                        SpotifyAdMuterService.shared.syncWithPreferences()
                    }
            }

            if enabled {
                Toggle(isOn: $thaiRuleEnabled) {
                    Text(text.thaiRule)
                }
                .toggleStyle(.switch)
                .onChange(of: thaiRuleEnabled) { _, _ in
                    SpotifyAdMuterService.shared.syncWithPreferences()
                }
                .padding(.leading, settingsRowTextInset)

                Text(text.thaiRuleCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, settingsRowTextInset)

                Text(text.learnCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, settingsRowTextInset)

                if service.needsAutomationConsent {
                    // The mute moves Spotify's own volume, and that one Apple
                    // Event needs consent the first time. Nothing is muted until
                    // it is granted, so say so plainly instead of failing quietly.
                    Text(text.automationPrompt)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, settingsRowTextInset)
                }

                if let feedback = service.learnFeedback {
                    Text(feedbackText(feedback))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.leading, settingsRowTextInset)
                }
            }
        }
    }

    private func feedbackText(_ feedback: String) -> String {
        switch feedback {
        case "notPlaying": return text.notPlaying
        case "learned": return text.learned
        case "alreadyKnown": return text.alreadyKnown
        default: return feedback
        }
    }
}
