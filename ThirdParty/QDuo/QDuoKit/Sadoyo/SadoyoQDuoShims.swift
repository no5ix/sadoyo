// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

// Sadoyo build shims for the vendored QDuo sources.
//
// QDuo (https://github.com/XueshiQiao/qduo, commit 31607aeb, GPL-3.0-or-later)
// is vendored here as the self-contained `QDuoKit` module. Three of its
// dependencies belong to the QDuo app shell and are deliberately NOT part of
// Sadoyo, so this file supplies the same names with inert behaviour. Keeping the
// names means the vendored sources stay at their upstream call sites; every
// modification is recorded in docs/decisions/0031-qduo-text-selection-popup.md.
//
//  - `Analytics` — upstream `Core/Analytics.swift` sent Aptabase telemetry to
//    the author's own project key. Sadoyo has its own metrics and opt-out, so no
//    QDuo event is sent anywhere; the shim keeps the shapes (`ActionSource`) the
//    vendored action editor uses.
//  - `MoreAppsStore` — MoreAppsKit is the author's cross-app promotion page.
//    Sadoyo does not promote other apps, so the store exists only so the
//    vendored root model compiles.
//  - `UpdateController` — Sparkle lives in Sadoyo's app shell; the QDuo updater
//    is not built into Sadoyo.

import AppKit
import Foundation

// MARK: - Analytics

/// Inert stand-in for QDuo's Aptabase telemetry facade.
enum Analytics {

    /// Where an action entry came from. The vendored action editor keeps it in
    /// `@State`; upstream it became a telemetry property, and nothing is
    /// reported here.
    enum ActionSource: String {
        case template
        case custom
        case changed
    }

    static func start(launchProps: [String: String] = [:]) {}

    static func flush() {}

    static func trackPageOpened(_ pageID: String) {}

    static func trackPreferenceChanged(key: String, value: String) {}

    static func trackActionAdded(kind: String, from source: ActionSource) {}

    static func trackAISetup(_ step: String) {}

    static func trackMoreApps(_ event: MoreAppsEvent) {}
}

// MARK: - MoreAppsKit

/// The event type MoreAppsKit handed its store's `onEvent`. None is produced.
struct MoreAppsEvent: Equatable {}

/// Inert stand-in for `MoreAppsKit.MoreAppsStore`.
final class MoreAppsStore {

    struct Configuration {
        var language: String?

        init(language: String?) { self.language = language }
    }

    let configuration: Configuration
    var onEvent: ((MoreAppsEvent) -> Void)?
    var language: String?
    var nextViewSource: String?

    init(configuration: Configuration) { self.configuration = configuration }
}

// MARK: - Sparkle

/// Inert stand-in for QDuo's `App/UpdateController`. Sadoyo owns updates; the
/// vendored root model only holds the reference.
final class UpdateController: NSObject {
    /// The Sparkle feed check is a no-op inside Sadoyo.
    func checkForUpdates() {}

    /// The "last seen version" bookkeeping the QDuo app delegate drove.
    func noteLaunchedVersion(_ version: String) {}
}
