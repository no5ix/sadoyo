// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

// The door from Sadoyo into the vendored QDuo popup.
//
// QDuo (https://github.com/XueshiQiao/qduo) is a whole menu-bar app upstream:
// `App/main.swift` + `AppDelegate` own its process, its status item and its
// settings window. Sadoyo owns all of that for its own process, so the vendored
// module keeps the popup machinery, the pages, the stores and the config file,
// and this file is the seam: it turns QDuo on and off inside Sadoyo, hands the
// configuration pages to Sadoyo's settings panel, and translates Sadoyo's
// language into the language QDuo's words are read in.
//
// Everything the seam exposes is public; the types behind it keep upstream's
// access level, so the vendored sources need no visibility rewrite. `state`
// stays module-internal because `AppState` is internal upstream.

import AppKit
import SwiftUI

/// The QDuo text-selection popup, as Sadoyo runs it.
///
/// Main-actor only: `AppState`, the popup's panels and the stores are
/// main-thread by design, exactly as upstream.
@MainActor
public enum QDuoFeature {

    /// The running feature, nil while the feature is off. Internal to QDuoKit;
    /// Sadoyo sees `isRunning`.
    private(set) static var state: AppState?

    /// Whether the popup is monitoring selections right now.
    public static var isRunning: Bool { state != nil }

    /// Turn the feature on: build QDuo's root model, start the popup, its popup
    /// hotkey and the screenshot-OCR hotkey, as upstream's app delegate did at
    /// launch.
    ///
    /// `promptForAccessibility` asks macOS for the permission selection reading
    /// needs. Sadoyo drives that from its own permission flow, matching
    /// upstream's rule that the prompt is asked for once the user has been told.
    public static func start(promptForAccessibility: Bool) {
        guard state == nil else { return }
        let built = AppState(updateController: UpdateController())
        state = built
        built.activate(promptForAccessibility: promptForAccessibility)
    }

    /// Turn the feature off: stop the monitors, unregister the hotkeys, let the
    /// queued history records land. Safe to call when the feature is off.
    public static func stop() {
        state?.shutdown()
        state = nil
    }

    /// Whether Accessibility has been granted to this install, the same answer
    /// QDuo's own pages show.
    public static var isAccessibilityTrusted: Bool { AccessibilityAuthorizer.isTrusted }

    /// The Accessibility pane, through QDuo's own authorizer.
    public static func openAccessibilitySettings() { AccessibilityAuthorizer.openSettings() }

    /// Ask macOS for the Accessibility grant, through QDuo's own authorizer.
    public static func promptForAccessibility() { AccessibilityAuthorizer.prompt() }

    /// Sadoyo's language, as an `AppLanguage` raw value. QDuo reads the two
    /// tables it ships through `QDuoLocale`, so a change is a table reload plus
    /// the notification the vendored pages observe.
    public static func setLanguage(_ code: String?) {
        QDuoLocale.systemLanguageProvider = { code }
        QDuoLocale.reload()
        NotificationCenter.default.post(name: .appLanguageChanged, object: nil)
    }

    /// The config file QDuo reads and writes, so Sadoyo's page can name it.
    public static var configurationFileURL: URL { ConfigStore.shared.fileURL }
}

/// The QDuo configuration pages, as Sadoyo shows them inside its own settings
/// detail.
///
/// Upstream kept a sidebar of its own in a window it owned. Sadoyo's sidebar
/// already lists the feature, so the pages arrive as a tab row. `language` is
/// Sadoyo's language: changing it rebuilds the pages, so every vendored `L()`
/// lookup runs again.
public struct QDuoConfigurationView: View {
    let language: String

    public init(language: String) {
        self.language = language
    }

    public var body: some View {
        Group {
            if let state = QDuoFeature.state {
                QDuoPages(state: state)
            } else {
                QDuoPagesPlaceholder()
            }
        }
        .id(language)
        .onAppear { QDuoLocale.reload() }
    }
}

/// QDuo's pages in upstream's grouping, minus the pages that belonged to QDuo as
/// an app of its own (About, and the author's other apps).
private struct QDuoPages: View {
    let state: AppState

    var body: some View {
        TabView {
            GeneralPage(store: state.store, openOnboarding: state.showOnboarding)
                .tabItem { Label(L("page.general"), systemImage: "rectangle.grid.1x2") }
            ActionsPage(actions: state.actions, llm: state.llm,
                        openAISetup: { QDuoPageFocus.shared.selection = .aiSetup })
                .tabItem { Label(L("page.actions"), systemImage: "sparkles") }
            AdvancedPage(store: state.store)
                .tabItem { Label(L("page.advanced"), systemImage: "gearshape.2") }
            OCRPage(store: state.store)
                .tabItem { Label(L("page.ocr"), systemImage: "text.viewfinder") }
            HistoryPage()
                .tabItem { Label(L("page.history"), systemImage: "clock.arrow.circlepath") }
            ModelsPage(llm: state.llm)
                .tabItem { Label(L("page.models"), systemImage: "brain") }
            SpeechSettingsView()
                .tabItem { Label(L("page.speech"), systemImage: "speaker.wave.2") }
            AISetupPage()
                .tabItem { Label(L("page.aiSetup"), systemImage: "wrench.and.screwdriver") }
        }
        .frame(minWidth: 560, minHeight: 380)
    }
}

/// The pages before the feature is on: the popup needs to be running for the
/// stores the pages configure to exist.
private struct QDuoPagesPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("qd.sadoyo.needFeature"))
                .font(.system(size: 13, weight: .semibold))
            Text(L("qd.sadoyo.needFeature.info"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
    }
}

/// Which QDuo page a cross-page request lands on. Upstream wrote
/// `AppState.selection`, the selection of its own window's sidebar; Sadoyo has
/// one such route (the Actions page's AI setup tip), so it lives beside the
/// feature rather than on a window Sadoyo does not have.
final class QDuoPageFocus: ObservableObject {
    static let shared = QDuoPageFocus()

    @Published var selection: SettingsPage = .general
}
