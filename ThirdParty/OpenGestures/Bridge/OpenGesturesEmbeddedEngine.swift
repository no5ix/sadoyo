// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Sadoyo: OpenGestures' own app entry (main, AppDelegate, StatusMenu,
// Onboarding, WhatsNew, Updater, Snapshot, WindowPresence) is excluded from
// the vendored build — Sadoyo owns the process, the menu bar, the main menu,
// the updater, the first-run flow, and the permission flow. This is the
// composition root that replaces OpenGestures' AppDelegate: it boots the same
// runtime (config store + watcher, per-device recognizers, binding resolver,
// action runner, approvals, window tracker) inside Sadoyo and exposes
// start/stop/settings to Sadoyo's OpenGesturesService.
import AppKit
import CMultitouch
import Model
import MultitouchBridge
import SwiftUI

@MainActor
public final class OpenGesturesEmbeddedEngine {
    public static let shared = OpenGesturesEmbeddedEngine()

    /// The live configuration and everything the embedded pages show. Owned
    /// here (not by the vendored AppDelegate, which is excluded).
    private let model = AppModel()
    /// Stable navigation state for the embedded SettingsRoot sidebar, so the
    /// page's selection survives Sadoyo's settings view being re-created.
    private let navigation = SettingsNavigation()
    private var booted = false

    private init() {}

    public var accessibilityGranted: Bool { model.accessibilityGranted }
    public var isRunning: Bool { model.engine.isRunning }

    /// Boots the runtime (once) and starts the engine. The frames come from
    /// the host's single MultitouchSupport listener through `frameSource`,
    /// never from the vendored bridge opening the devices itself (ADR 0017).
    public func startup(frameSource: TouchFrameSource) {
        if !booted {
            booted = true
            model.onRevealConfig = { [weak self] in
                guard let self else { return }
                NSWorkspace.shared.activateFileViewerSelecting([self.model.store.url])
            }
            model.onOpenConfig = { [weak self] in
                guard let self else { return }
                NSWorkspace.shared.open(self.model.store.url)
            }
            model.engine.frameSource = frameSource
            model.start()
        } else {
            // Re-enable: AppModel.start() registered its watchers and observers
            // at first boot; the switch only re-arms the engine.
            model.engine.start()
        }
    }

    /// Stops the engine: the relay subscription and the pressure tap are
    /// released. The config watcher and the approval store stay alive,
    /// mirroring the OpenClip bridge, which keeps its boot wiring alive
    /// across the enable switch.
    public func shutdown() {
        model.engine.stop()
    }

    /// Pick up an Accessibility grant/revoke for Sadoyo's page.
    public func refreshAccessibility() {
        model.refreshAccessibility()
    }

    /// OpenGestures' full settings content (its sidebar, gesture lists,
    /// editors, general/permissions/about panes — the standalone app's window
    /// content) for embedding in Sadoyo's settings page.
    public var settingsRootView: AnyView {
        AnyView(SettingsRoot().environment(model).environment(navigation))
    }
}

/// Sadoyo: bridge the vendored frame conversion for the host's relay-backed
/// TouchFrameSource, so the raw MultitouchSupport contact array becomes
/// `Model.Touch` values with upstream's exact rules (non-finite values
/// dropped, contact count capped). Lives in the vendored module so the host
/// never references the vendored `MultitouchBridge` type by its plain name
/// (Sadoyo has its own `MultitouchBridge` symbol).
public enum OGFrameConversion {
    public static var maxTouches: Int { MultitouchBridge.maxTouches }

    public static func touches(from touches: UnsafePointer<MTTouch>?, count: Int32) -> [Touch] {
        MultitouchBridge.touches(from: touches, count: count)
    }
}
