// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import QDuoKit
import SwiftUI

/// The QDuo settings page: the switch that runs the vendored popup, the
/// Accessibility notice in front of it, the privacy line that says what leaves
/// the Mac, and below them QDuo's own configuration pages (popup style,
/// actions, hotkey, selection reading, OCR, history, models, voices, AI setup).
///
/// The switch is Sadoyo's (`DefaultsKey.qduoEnabled`), and turning it on starts
/// the monitors, the popup hotkey and the OCR hotkey. Everything the pages
/// beneath change is QDuo's own: they write QDuo's config file
/// (`~/.config/` + the app's slug) through the vendored `ConfigStore`, the same
/// file the upstream app used, so a config carried from QDuo arrives intact.
/// Sadoyo keeps no copy of those settings.
///
/// QDuo upstream drew its own sidebar in a window it owned. Sadoyo's sidebar
/// already names the feature, so the pages come as a tab row (see
/// `QDuoKit`'s `QDuoConfigurationView`), and Sadoyo's language is what the
/// vendored words are read in.
struct QDuoSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = QDuoService.shared

    @AppStorage(DefaultsKey.qduoEnabled) private var enabled = false

    private var text: QDuoFeatureStrings { FeatureStrings.qduo(l10n.language) }

    var body: some View {
        Form {
            masterSection
            if enabled && !service.accessibilityGranted {
                accessibilitySection
            }
            privacySection
            if service.isRunning {
                pagesSection
            }
            fileSection
        }
        .formStyle(.grouped)
        .navigationTitle(text.title)
        .onAppear { service.syncLanguage() }
        .onChange(of: l10n.language) { _, _ in service.syncLanguage() }
    }

    // MARK: - Master

    @ViewBuilder private var masterSection: some View {
        Section(text.title) {
            Toggle(text.toggleName, isOn: $enabled)
                .onChange(of: enabled) { _, _ in
                    // FeatureRuntime is the only route into the feature's
                    // lifecycle, and it reads the key this toggle just wrote.
                    QDuoService.shared.syncWithPreferences()
                }
            Text(text.caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Circle()
                    .fill(service.isRunning ? Color.green : Color.secondary.opacity(0.5))
                    .frame(width: 7, height: 7)
                Text(service.isRunning ? text.runningNow : text.notRunning)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Accessibility

    /// The permission that stands between the switch being on and a popup
    /// appearing: the selection is read through Accessibility. QDuo's own pages
    /// repeat the same notice inside the tab row, the way upstream's General
    /// page did.
    @ViewBuilder private var accessibilitySection: some View {
        Section {
            HStack(spacing: 10) {
                Image(systemName: "lock.shield").font(.system(size: 18)).foregroundStyle(.orange)
                Text(text.accessibilityNeeded)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button(text.grantAccessibility) { service.requestAccessibility() }
                Button(text.openAccessibilitySettings) { service.openAccessibilitySettings() }
                    .buttonStyle(.borderless)
            }
        }
    }

    // MARK: - Privacy

    @ViewBuilder private var privacySection: some View {
        Section(text.privacyHeading) {
            Text(text.privacyBody)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - QDuo's own pages

    @ViewBuilder private var pagesSection: some View {
        Section(text.pagesHeading) {
            QDuoConfigurationView(language: l10n.language.rawValue)
                .frame(minHeight: 420)
        }
    }

    // MARK: - Config file, provenance

    @ViewBuilder private var fileSection: some View {
        Section {
            LabeledContent(text.configFileLabel) {
                HStack(spacing: 8) {
                    Text(service.configurationFilePath)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                    Button(action: {
                        NSWorkspace.shared.activateFileViewerSelecting([QDuoFeature.configurationFileURL])
                    }) { Text(l10n.s.cleanerRevealInFinder) }
                    .buttonStyle(.borderless)
                }
            }
            Text(text.attribution)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}
