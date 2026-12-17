// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import QDuoKit

/// Sadoyo's QDuo feature: it runs the vendored QDuo text-selection popup
/// (`ThirdParty/QDuo`, built as the `QDuoKit` module) inside this app, so
/// selecting text in another app opens QDuo's ring of actions at the cursor.
///
/// Like every Sadoyo feature it follows the one-binding-per-feature rule:
/// `FeatureRuntime` calls `syncWithPreferences()` at launch and whenever the
/// feature's availability, its switch, or a permission it needs changes. Only
/// that binding makes the singleton, so nothing of the popup exists before the
/// feature is installed, and `qduoEnabled` alone starts and stops it.
///
/// QDuo upstream was a whole app: `App/main.swift` built its root model at
/// launch, asked for Accessibility there, and owned a status item. Sadoyo owns
/// the process, the menu bar and the permission portal, so the seam
/// (`QDuoKit`'s `QDuoFeature`) is called from here: start, stop, and the
/// language the vendored pages read. The Accessibility request is never sent on
/// the user's behalf; the settings page explains it and its button asks for it,
/// which is what QDuo's own first-run guide did before its prompt.
@MainActor
final class QDuoService: ObservableObject {
    static let shared = QDuoService()

    /// True while the popup is monitoring selections.
    @Published private(set) var isRunning = false
    /// The Accessibility grant the selection reading needs. QDuo's pages poll
    /// the same answer because the grant happens in System Settings, in another
    /// process; this page does the same while the feature is on.
    @Published private(set) var accessibilityGranted = false

    private var trustPoll: AnyCancellable?
    /// Sadoyo's language is the language QDuo's vendored words render in, and
    /// `L(_:)` reads it when a popup draws. Following `L10n` here keeps the popup
    /// and its pages in step with a language change made anywhere in the app, not
    /// only while the QDuo page happens to be open.
    private var languageCancellable: AnyCancellable?

    private init() {
        accessibilityGranted = QDuoFeature.isAccessibilityTrusted
        languageCancellable = L10n.shared.$language
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.syncLanguage() }
    }

    /// Start or stop the popup to match the feature's availability and switch.
    func syncWithPreferences() {
        QDuoFeature.setLanguage(L10n.shared.language.rawValue)
        accessibilityGranted = QDuoFeature.isAccessibilityTrusted
        let wantsRunning = AppFeature.qduo.isAvailable
            && UserDefaults.standard.bool(forKey: DefaultsKey.qduoEnabled)
        if wantsRunning {
            // No prompt here: the launch path must not open a permission dialog
            // nobody asked for. The page's button asks, with its reason.
            if !isRunning {
                QDuoFeature.start(promptForAccessibility: false)
                isRunning = true
                startTrustPoll()
            }
        } else {
            stop()
        }
    }

    /// Re-read the language the vendored pages render in, when Sadoyo's
    /// language changed while the feature was open.
    func syncLanguage() {
        QDuoFeature.setLanguage(L10n.shared.language.rawValue)
    }

    /// Ask macOS for the Accessibility grant, through QDuo's own authorizer,
    /// and remember that this feature asked, so the grant list is not spammed.
    func requestAccessibility() {
        QDuoFeature.promptForAccessibility()
        UserDefaults.standard.set(true, forKey: DefaultsKey.qduoAccessibilityPrompted)
        refreshAccessibilityStatus()
    }

    /// The Accessibility pane in System Settings.
    func openAccessibilitySettings() {
        QDuoFeature.openAccessibilitySettings()
    }

    func refreshAccessibilityStatus() {
        accessibilityGranted = QDuoFeature.isAccessibilityTrusted
    }

    /// The config file QDuo reads and writes, for the page to name.
    var configurationFilePath: String { QDuoFeature.configurationFileURL.path }

    private func stop() {
        guard isRunning else { return }
        QDuoFeature.stop()
        isRunning = false
        trustPoll?.cancel()
        trustPoll = nil
    }

    /// Two seconds is QDuo's own cadence: fast enough to feel immediate after a
    /// grant in System Settings, not busy work.
    private func startTrustPoll() {
        guard trustPoll == nil else { return }
        trustPoll = Timer.publish(every: 2, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.refreshAccessibilityStatus() }
    }
}
