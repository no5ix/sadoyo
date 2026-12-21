// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import OmniWM

/// Drives the vendored OmniWM tiling-window-manager engine inside Sadoyo.
/// The engine itself lives in ThirdParty/OmniWM; its OmniWMFeatureEngine
/// bridge mirrors OmniWM's own AppDelegate bootstrap minus the app chrome
/// Sadoyo owns (status item, updater, launch overlay). This service applies
/// the standing rule — installed in the hub AND switched on — and forwards
/// start/stop to the engine. The engine requires macOS 26; on older systems
/// the feature never boots regardless of the switch.
@MainActor
final class OmniwmFeatureService: ObservableObject {
    static let shared = OmniwmFeatureService()

    @Published private(set) var isRunning = false

    private init() {}

    /// True when this macOS can run the engine (macOS 26+, OmniWM's floor).
    nonisolated static var osSupportsEngine: Bool {
        if #available(macOS 26.0, *) { return true }
        return false
    }

    /// The pure decision, shared by the runtime, the settings page, and the
    /// permission sinks: an unavailable feature never boots even with a
    /// saved switch; an unsupported macOS never boots at all.
    nonisolated static func shouldRun(featureInstalled: Bool, enabled: Bool,
                          systemSupported: Bool = osSupportsEngine) -> Bool {
        featureInstalled && enabled && systemSupported
    }

    func syncWithPreferences() {
        let shouldBoot = Self.shouldRun(
            featureInstalled: AppFeature.omniwm.isAvailable,
            enabled: UserDefaults.standard.bool(forKey: DefaultsKey.omniwmEnabled)
        )
        if shouldBoot {
            startEngine()
        } else {
            stopEngine()
        }
    }

    /// Opens OmniWM's own settings window (upstream's full window: hotkeys,
    /// layout, rules, workspace bar, diagnostics). Requires the engine.
    func openSettings() {
        guard #available(macOS 26.0, *) else { return }
        OmniWMFeatureEngine.shared.showSettings()
    }

    private func startEngine() {
        guard !isRunning, #available(macOS 26.0, *) else { return }
        OmniWMFeatureEngine.shared.start()
        isRunning = OmniWMFeatureEngine.shared.isRunning
    }

    private func stopEngine() {
        guard isRunning, #available(macOS 26.0, *) else {
            isRunning = false
            return
        }
        OmniWMFeatureEngine.shared.stop()
        isRunning = OmniWMFeatureEngine.shared.isRunning
    }
}
