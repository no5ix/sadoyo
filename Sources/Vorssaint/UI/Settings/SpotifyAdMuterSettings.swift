// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import SwiftUI

/// The page for Spotify advertisement muting: the switch, the language rule,
/// and the list of advertisements the feature has been taught.
///
/// There is no rule to write here. An advertisement is muted by its exact
/// metadata, so the page shows what is muted, and the learn key adds what is
/// playing when the user calls it an advertisement. A page that asked the user
/// to describe Spotify's ad inventory in words would ship a feature that mutes
/// music.
struct SpotifyAdMuterSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = SpotifyAdMuterService.shared
    @AppStorage(DefaultsKey.spotifyAdMuterEnabled) private var enabled = false
    @AppStorage(DefaultsKey.spotifyAdMuterThaiRuleEnabled) private var thaiRuleEnabled = true

    private var text: SpotifyAdMuterStrings { FeatureStrings.spotifyAdMuter(l10n.language) }

    var body: some View {
        Form {
            Section(text.title) {
                Toggle(text.enable, isOn: $enabled)
                    .onChange(of: enabled) { _, _ in
                        SpotifyAdMuterService.shared.syncWithPreferences()
                    }
                Text(text.footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(text.thaiRuleTitle, isOn: $thaiRuleEnabled)
                    .onChange(of: thaiRuleEnabled) { _, _ in
                        SpotifyAdMuterService.shared.syncWithPreferences()
                    }
                Text(text.thaiRuleFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(!enabled)

            Section(text.knownAdsTitle) {
                if service.knownAds.isEmpty {
                    Text(text.knownAdsEmpty)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(service.knownAds) { record in
                        HStack {
                            Text(record.label)
                                .lineLimit(2)
                            Spacer()
                            Button {
                                service.removeKnownAd(record)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help(text.knownAdsRemove)
                            .accessibilityLabel(text.knownAdsRemove)
                        }
                    }
                }
                Text(text.knownAdsFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(text.knownAdsAdd) {
                    service.learnCurrentTrack()
                }
                .disabled(!enabled || service.nowPlaying == nil)
                // The localized field is a format string with one integer, as
                // the localization suite pins it: it is filled in, never shown
                // with its specifier in the page.
                Text(String(format: text.knownAdsCount, service.knownAds.count))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(!enabled)
        }
        .formStyle(.grouped)
        .accessibilityElement(children: .contain)
    }

    private var statusText: String {
        if !enabled { return text.footer }
        if !service.isRunning { return text.notRunningFooter }
        // The player answered the track and refused the volume, so the page says
        // that, rather than reading that Spotify is watched by a muter that can
        // write nothing.
        if service.volumeControlUnavailable { return text.accessibilityFooter }
        return text.runningFooter
    }
}
