// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
//
// Sadoyo integration bridge. This file is Sadoyo's addition to the vendored
// OmniWM module: OmniWM upstream is a standalone app whose engine entry
// points are internal to its module. This bridge exposes the public surface
// the Sadoyo feature runtime uses and mirrors AppDelegate.finishBootstrap()
// minus the app chrome Sadoyo owns (status item, updater, launch overlay,
// welcome window, launch-conflict gate). All engine behaviour is upstream
// code; nothing here reimplements window management.

import AppKit
import OmniWMIPC

/// Owns one running instance of the OmniWM window-manager engine inside the
/// Sadoyo process. Start/stop follow Sadoyo's feature-enable lifecycle;
/// `showSettings()` opens upstream's own settings window unchanged.
@MainActor
public final class OmniWMFeatureEngine {
    public static let shared = OmniWMFeatureEngine()

    /// Kept alive and published through AppDelegate.sharedBootstrap so the
    /// upstream views that read the bootstrap state keep working.
    private let bootstrap = AppBootstrapState()
    private var settings: SettingsStore?
    private var controller: WMController?
    private var runtimeStateStore: RuntimeStateStore?
    private var hiddenBarController: HiddenBarController?
    private var ipcServer: IPCServer?
    private var workspaceObserverTokens: [NSObjectProtocol] = []

    public init() {}

    public private(set) var isRunning = false

    public func start() {
        guard !isRunning else { return }

        let storagePaths = OmniWMStoragePaths.live
        let runtimeState = RuntimeStateStore(directory: storagePaths.stateDirectory)
        runtimeStateStore = runtimeState
        InactiveWindowDimmer.recover(runtimeState)

        let settings = TOMLImportLaunch.loadSettings(
            configDirectory: storagePaths.configDirectory,
            runtimeState: runtimeState
        )
        self.settings = settings

        let menuBarHold = MenuBarAutohideHold(runtimeState: runtimeState)
        let hiddenBar = HiddenBarController.live(
            settings: settings,
            menuBarHold: menuBarHold,
            stateDirectory: storagePaths.stateDirectory
        )
        hiddenBarController = hiddenBar

        let controller = WMController(
            settings: settings,
            hiddenBarController: hiddenBar,
            clipboardHistoryDirectory: storagePaths.stateDirectory
        )
        controller.workspaceBarManager.menuBarHold = menuBarHold
        controller.workspaceBarManager.installNativeObservers()
        controller.applyPersistedSettings(settings)
        controller.surfaceReconciler.replayInactiveDimmingRecords()
        controller.shellAppCatalog.startObserving()
        startSystemPreferenceObservation(controller)

        let configDirectory = settings.settingsFileURL.deletingLastPathComponent()
        ConfigAuthoringFiles.install(in: configDirectory)
        controller.startConfigScript(at: configDirectory.appendingPathComponent(ConfigScriptController.fileName))
        controller.commandHandler.openWelcome = {}
        settings.onIPCEnabledChanged = { [weak self] isEnabled in
            self?.setIPCEnabled(isEnabled, controller: controller)
        }
        settings.onExternalSettingsReloaded = { [weak controller] in
            guard let controller else { return }
            controller.applyPersistedSettings(settings)
            controller.shellAppCatalog.requestRefresh()
        }
        controller.observeConfirmedSettingsEdits()
        setIPCEnabled(settings.ipcEnabled, controller: controller)

        self.controller = controller
        bootstrap.settings = settings
        bootstrap.controller = controller
        AppDelegate.sharedBootstrap = bootstrap
        isRunning = true
    }

    public func stop() {
        guard isRunning else { return }
        settings?.onIPCEnabledChanged = nil
        settings?.onExternalSettingsReloaded = nil
        if let controller {
            controller.commandHandler.openWelcome = nil
            stopIPCServer()
            controller.stopConfigScript()
            controller.serviceLifecycleManager.stop()
            controller.workspaceManager.flushPersistedWindowRestoreCatalogNow()
        }
        settings?.flushNow()
        hiddenBarController?.cleanup()
        hiddenBarController = nil
        runtimeStateStore?.flushNow()
        runtimeStateStore = nil
        for token in workspaceObserverTokens {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
        }
        workspaceObserverTokens = []
        if AppDelegate.sharedBootstrap === bootstrap {
            AppDelegate.sharedBootstrap = nil
        }
        settings = nil
        controller = nil
        isRunning = false
    }

    /// Opens upstream's settings window; requires `start()` first.
    public func showSettings() {
        bootstrap.showSettings()
    }

    private func setIPCEnabled(_ enabled: Bool, controller: WMController) {
        if enabled {
            startIPCServer(controller: controller)
        } else {
            stopIPCServer()
        }
    }

    private func startIPCServer(controller: WMController) {
        stopIPCServer()
        let server = IPCServer(controller: controller)
        try? server.start()
        ipcServer = server
    }

    private func stopIPCServer() {
        ipcServer?.stop()
        ipcServer = nil
    }

    private func startSystemPreferenceObservation(_ controller: WMController) {
        controller.motionPolicy.systemReducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceObserverTokens.append(
            workspaceCenter.addObserver(
                forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
            ) { [weak controller] _ in
                Task { @MainActor [weak controller] in
                    controller?.motionPolicy.systemReducesMotion =
                        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                }
            }
        )
        for name in [
            Notification.Name("NSWorkspaceIconAppearanceConfigurationDidChangeNotification"),
            Notification.Name("NSWorkspaceMenuBarAppearanceDidChangeNotification")
        ] {
            workspaceObserverTokens.append(
                workspaceCenter.addObserver(
                    forName: name, object: nil, queue: .main
                ) { [weak controller] _ in
                    Task { @MainActor [weak controller] in
                        guard let controller else { return }
                        LauncherIconStore.shared.clear()
                        controller.workspaceBarManager.refreshShellIcons()
                    }
                }
            )
        }
    }
}
