// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import Foundation

/// Regression tests for the floating text-selection toolbar's enable rule.
/// The reported bug: with the "Floating text-selection toolbar" toggle off,
/// dragging to select text still showed the compact trigger, and the trigger
/// still worked. These assert the decision every arming path shares, and the
/// presence of that decision at each path, without booting the event tap,
/// granting Accessibility, or selecting text in a real app.
enum SelectionToolbarFeatureTests {
    static func run(_ suite: TestSuite) {
        startStopRuleChecks(suite)
        armingPathChecks(suite)
    }

    private static func startStopRuleChecks(_ suite: TestSuite) {
        // The rule is the feature gate AND the switch: an uninstalled feature
        // never arms the tap, and an installed feature with the switch off
        // never arms it. Only both-on may show the compact trigger.
        suite.expect(!SelectionToolbarService.wantsRunning(clipboardFeatureInstalled: false, enabled: false),
               "uninstalled and off: no compact trigger")
        suite.expect(!SelectionToolbarService.wantsRunning(clipboardFeatureInstalled: false, enabled: true),
               "uninstalled (a saved switch) must not arm the tap after a hub uninstall")
        suite.expect(!SelectionToolbarService.wantsRunning(clipboardFeatureInstalled: true, enabled: false),
               "installed and off: no compact trigger, this is the reported bug")
        suite.expect(SelectionToolbarService.wantsRunning(clipboardFeatureInstalled: true, enabled: true),
               "installed and on: the toolbar arms, at launch included")
        // The switch ships on, so the gate is the switch, not a missing key.
        suite.expect(Defaults.registeredDefaults[DefaultsKey.selectionToolbarEnabled] as? Bool == true,
               "the selection toolbar switch defaults on")
    }

    private static func armingPathChecks(_ suite: TestSuite) {
        // The reported symptom needs a compact trigger that arms while the
        // switch reads off. Every path that can arm it must consult the same
        // rule: the tap creation, the drag tracker inside the tap, the
        // Ctrl+V replacement watcher inside the tap, and the panel show.
        let serviceSource = (try? String(
            contentsOfFile: "Sources/Vorssaint/Services/SelectionToolbar/SelectionToolbarService.swift",
            encoding: .utf8)) ?? ""
        let serviceCode = serviceSource.components(separatedBy: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
        suite.expect(serviceCode.contains("guard Self.wantsRunning() else"),
               "start() refuses a disabled toggle, so no event tap is armed under it")
        let downBranch = serviceCode.components(separatedBy: "case .leftMouseDown:")
            .dropFirst().first?.components(separatedBy: "case .leftMouseDragged:").first ?? ""
        suite.expect(downBranch.contains("service.enabled"),
               "the drag tracker skips tracking while the switch is off, even for a tap that outlived stop()")
        let keyBranch = serviceCode.components(separatedBy: "if type == .keyDown,")
            .dropFirst().first?.components(separatedBy: "switch type {").first ?? ""
        suite.expect(keyBranch.contains("service.enabled"),
               "the Ctrl+V replacement watcher is gated by the same switch")
        let showBody = serviceCode.components(separatedBy: "private func showToolbar")
            .dropFirst().first?.components(separatedBy: "private func makeToolbarView").first ?? ""
        suite.expect(showBody.contains("guard enabled else { return }"),
               "showToolbar refuses to order the compact panel front while the switch is off")

        // The settings page and the hub binding both route the switch to the
        // single sync entry point.
        let settingsSource = (try? String(
            contentsOfFile: "Sources/Vorssaint/UI/Settings/ClipboardSettings.swift",
            encoding: .utf8)) ?? ""
        suite.expect(settingsSource.contains("Toggle(\"Floating text-selection toolbar\", isOn: $selectionToolbarEnabled)")
                && settingsSource.contains("SelectionToolbarService.shared.syncWithPreferences()"),
               "the settings toggle routes to the service's sync")
        let featureRuntimeSource = (try? String(
            contentsOfFile: "Sources/Vorssaint/App/FeatureRuntime.swift",
            encoding: .utf8)) ?? ""
        suite.expect(featureRuntimeSource.contains("SelectionToolbarService.shared.syncWithPreferences()"),
               "the Features hub owns the selection toolbar runtime lifecycle")
    }
}
