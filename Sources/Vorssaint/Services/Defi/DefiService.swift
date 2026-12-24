// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import DefiConfig
import Foundation

/// Sadoyo's Defi feature: the vendored qeude/Defi scrolling tiling window
/// manager (ThirdParty/Defi), run as its own helper app bundle
/// (`Contents/Helpers/DefiDaemon.app`) so its window management, event taps
/// and Accessibility/Input Monitoring grants stay separate from the main
/// app. The Settings page edits the shared `~/.config/defi/config.toml`
/// through the vendored DefiConfig model; this service only owns the
/// helper's lifecycle, following the one-binding-per-feature rule:
/// `FeatureRuntime` calls `syncWithPreferences()` at launch and whenever
/// the feature's availability or switch changes.
@MainActor
final class DefiService: ObservableObject {
    static let shared = DefiService()

    @Published private(set) var isRunning = false
    @Published private(set) var statusMessage: String?

    private init() {
        let helperID = Self.helperBundleIdentifier
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil, queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == helperID else { return }
            Task { @MainActor in self?.isRunning = false }
        }
    }

    /// The helper's bundle identifier: the main app's identifier plus
    /// `.defi`, matching the staging in build.sh.
    static var helperBundleIdentifier: String {
        "\(Bundle.main.bundleIdentifier ?? "com.sadoyo.app").defi"
    }

    static var helperAppURL: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/DefiDaemon.app")
    }

    /// The live config the helper watches; identical to upstream Defi's
    /// default, so an existing Defi install keeps working.
    static var configURL: URL { Config.defaultURL }

    static func shouldRun() -> Bool {
        AppFeature.defi.isAvailable
            && UserDefaults.standard.bool(forKey: DefaultsKey.defiEnabled)
    }

    func syncWithPreferences() {
        if Self.shouldRun() { start() } else { stop() }
    }

    func start() {
        if isRunning || Self.runningHelper() != nil { isRunning = true; return }
        ensureConfigFile()
        let url = Self.helperAppURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            statusMessage = "Defi helper app is missing from this build."
            isRunning = false
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { [weak self] app, error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.statusMessage = error.localizedDescription
                    self.isRunning = false
                } else {
                    self.statusMessage = nil
                    self.isRunning = app != nil || Self.runningHelper() != nil
                }
            }
        }
    }

    func stop() {
        for app in NSWorkspace.shared.runningApplications where app.bundleIdentifier == Self.helperBundleIdentifier {
            app.terminate()
        }
        isRunning = false
    }

    private static func runningHelper() -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == helperBundleIdentifier }
    }

    /// Seeds `~/.config/defi/config.toml` from the bundled upstream example
    /// the first time the feature starts. An existing file is never touched.
    private func ensureConfigFile() {
        let url = Self.configURL
        guard !FileManager.default.fileExists(atPath: url.path),
              let resource = Bundle.main.url(forResource: "defi-config.example", withExtension: "toml") else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: resource, to: url)
        } catch {
            statusMessage = "Could not seed Defi config: \(error.localizedDescription)"
        }
    }
}
