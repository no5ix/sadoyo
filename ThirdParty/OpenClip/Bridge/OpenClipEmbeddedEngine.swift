// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Sadoyo: OpenClip's own app entry (OpenClipApp, AppDelegate, StatusBarController)
// is excluded from the vendored build — Sadoyo owns the process, the menu bar,
// the main menu, the updater, and the permission flow. This is the composition
// root that replaces OpenClip's AppDelegate: it boots the same runtime (popup,
// selection monitor, capture, hotkeys, actions, extensions) inside Sadoyo and
// exposes start/stop/trigger/preferences to Sadoyo's OpenClipService.
//
// The wiring mirrors OpenClip's applicationDidFinishLaunching. Onboarding,
// coach marks, the support prompt, the star prompt, the CLI dump modes, the
// status-bar item, and the app main menu are deliberately not part of it.
import AppKit
import SwiftUI
import Combine
import Core
import KeyboardShortcuts

@MainActor
public final class OpenClipEmbeddedEngine {
    public static let shared = OpenClipEmbeddedEngine()

    private var popupController: PopupWindowController?
    private var selectionMonitor: (any SelectionMonitoring)?
    private var doubleTapMonitor: DoubleTapModifierMonitor?
    private var captureTextController: CaptureTextController?
    private var aiActionSync: AIActionSync?
    private var extensionsWatcher: ExtensionsDirectoryWatcher?
    private var observers: [NSObjectProtocol] = []

    /// Boot wiring runs once per process; the enable switch only starts and
    /// stops the monitors and hotkeys on top of it.
    private var booted = false

    /// Called when an OpenClip flow (deep link, extension install) asks to open
    /// the preferences; Sadoyo routes that to its own settings page.
    public var onOpenPreferences: (@MainActor @Sendable () -> Void)?

    public private(set) var isRunning = false

    private init() {}

    /// Boots the runtime (once) and starts the monitors. Called on the main
    /// actor by Sadoyo's OpenClipService when the feature is enabled.
    public func startup() {
        if !booted {
            booted = true
            bootstrap()
        }
        startMonitors()
    }

    /// Stops the monitors and the hotkeys. The boot wiring (singletons, popup
    /// window, action registry) stays alive so re-enabling does not re-register
    /// KeyboardShortcuts handlers or rebuild the action coordinator.
    public func shutdown() {
        stopMonitors()
    }

    /// ⌥⌘C's path, exposed for Sadoyo's menu: show the popup (search mode)
    /// for the frontmost app under the same pause/exclusion/rule gates.
    public func triggerPopup() {
        HotkeyManager.shared.handleTogglePopup()
    }

    /// OpenClip's full preferences window content, embedded in Sadoyo's
    /// settings page.
    public var preferencesRootView: AnyView {
        AnyView(PreferencesView(initialTab: .general))
    }

    public var accessibilityGranted: Bool { PermissionManager.shared.isAccessibilityGranted }
    public var screenRecordingGranted: Bool { PermissionManager.shared.isScreenRecordingGranted }

    // MARK: - Boot (mirrors OpenClip's applicationDidFinishLaunching)

    private func bootstrap() {
        let rotatingSink = RotatingFileLogSink()
        RotatingFileLogSink.shared = rotatingSink
        Log.addSink(rotatingSink)
        _ = DebugLogStore.shared
        ActionSound.prepareIfEnabled()

        DiagnosticsHub.shared.install(OpenClipDiagnosticsSink())
        DiagnosticsHub.shared.setReportMode(.onFailureOrSlow)

        // Remove temp calendar .ics files left by a previous session.
        DefaultActionResultHandler.purgeStaleCalendarTempFiles()

        // Deep links and local extension installs ask Sadoyo to open the page.
        DeepLinkRouter.shared.configure { [weak self] in
            Task { @MainActor in self?.onOpenPreferences?() }
        }
        LocalExtensionInstaller.shared.configure { [weak self] in
            Task { @MainActor in self?.onOpenPreferences?() }
        }

        // Seed the page tracker at boot, not on first use of the Rules tab.
        _ = CurrentBrowserPage.shared

        let controller = PopupWindowController()
        popupController = controller

        let macMonitor = MacSelectionMonitor()
        controller.selectionIsCurrent = { [weak macMonitor] context in
            guard let generation = context.selectionGeneration else { return true }
            return macMonitor?.selectionGeneration == generation
        }
        // Presentation gate only: Appear Automatically is checked on the
        // passive path, not here, so the hold gesture and ⌥⌘C still summon
        // the popup.
        macMonitor.onSelection = { [weak self] context, canPaste in
            let isPaused = DefaultSettingsStore.shared.get(.pauseUntilTimestamp) > Date().timeIntervalSince1970
            if isPaused || self?.popupController == nil {
                Log.selection.debug("[Trace#\(context.traceID ?? 0, privacy: .public)] popup delivery blocked paused=\(isPaused, privacy: .public) controllerAvailable=\(self?.popupController != nil, privacy: .public)")
            }
            if !isPaused {
                self?.popupController?.show(for: context, pasteAvailable: canPaste)
            }
        }
        let captureController = CaptureTextController(popupController: controller)
        captureTextController = captureController
        macMonitor.isSuppressed = { [weak self, weak captureController] in
            captureController?.isCapturing == true || self?.popupController?.modeStore.mode == .search
        }
        macMonitor.preparePasteProbe = { [weak self] app, policy in
            self?.popupController?.preparePasteProbe(for: app, policy: policy)
        }
        macMonitor.onPasteboardAccessDenied = { [weak controller] in
            controller?.showToast(
                StatusFeedback(
                    message: String(localized: "Allow Clipboard Access in System Settings to read selections in copy-only apps."),
                    style: .info,
                    symbolName: "doc.on.clipboard"
                ),
                at: NSEvent.mouseLocation
            )
        }
        // Don't re-open the action bar over a dragged-aside result card from
        // the same source app.
        macMonitor.isSuppressedForApp = { [weak self] bundleID in
            guard let self, let popup = self.popupController, popup.cardIsModal,
                  let source = popup.sourceAppBundleID, let bundleID else { return false }
            return bundleID == source
        }
        selectionMonitor = macMonitor

        let doubleTap = DoubleTapModifierMonitor(
            popupController: controller,
            selectionMonitor: macMonitor,
            captureTextController: captureController
        )
        doubleTapMonitor = doubleTap

        HotkeyManager.shared.setup(
            popupController: controller,
            selectionMonitor: macMonitor,
            captureTextController: captureController
        )

        let optionStore = SecretActionOptionStore()
        ExtensionManager.shared.actionFactory = DefaultActionFactory(
            optionStore: optionStore,
            isSelectionCurrent: { [weak self] selection in
                self?.popupController?.selectionIsCurrent(selection) == true
            }
        )
        ExtensionManager.shared.optionWriter = optionStore
        ExtensionManager.shared.optionReader = optionStore
        ExtensionManager.shared.settingsStore = DefaultSettingsStore.shared
        ExtensionManager.shared.onReloaded = { Self.invalidateCachesAfterExtensionReload() }
        CustomActionJSRunnerRegistry.runner = DefaultCustomActionJSRunner()
        TextSpellCheckerRegistry.checker = SystemTextSpellChecker.shared

        Task {
            await ActionCoordinator.shared.loadInitialState(
                dictionaryLookup: DictionaryLookupFactory.systemLookup
            )
            ActionCoordinator.shared.register(action: OpenURLAction())
            ActionCoordinator.shared.register(action: RevealInFinderAction())
            ActionCoordinator.shared.register(action: CompletionAction())
            ActionCoordinator.shared.register(action: AIToolsAction())
            aiActionSync = AIActionSync.shared

            // Watch ~/.openclip/extensions so outside edits hot-reload.
            startExtensionWatcher()
            ExtensionUpdateManager.shared.startAutomaticUpdates()
        }

        if PermissionManager.shared.isScreenRecordingGranted {
            Task { @MainActor in
                // Let startup settle before loading the on-device OCR model.
                try? await Task.sleep(for: .seconds(3))
                VisionTextRecognizer.shared.warmUpIfStale()
            }
        }

        observers.append(NotificationCenter.default.addObserver(
            forName: .openClipAccessibilityChanged,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let notificationGrant = notification.object as? Bool
            Task { @MainActor in
                let granted = notificationGrant ?? PermissionManager.shared.isAccessibilityGranted
                if granted {
                    self?.selectionMonitor?.start()
                    self?.doubleTapMonitor?.start()
                } else {
                    self?.selectionMonitor?.stop()
                    self?.doubleTapMonitor?.stop()
                }
            }
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: .openClipShowSandboxPopup,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let context = notification.object as? SelectionContext else { return }
            Task { @MainActor in
                self?.popupController?.show(for: context, pasteAvailable: false)
            }
        })
    }

    /// A typed, versioned snapshot of OpenClip's settings for Sadoyo's
    /// unified settings backup. Secret action options are stored separately
    /// by SecretStore and never enter UserDefaults or this snapshot.
    public func settingsBackupSnapshot() -> Data? {
        let defaults = UserDefaults.standard
        let dynamicKeys = defaults.dictionaryRepresentation().compactMap { name, value -> AnySettingKey? in
            let isActionOption = Self.isDynamicActionOptionKey(name) && value is String
            let isActionHotkey = name.hasPrefix("KeyboardShortcuts_actionHotkey.")
                && (value is String || value is Bool)
            guard isActionOption || isActionHotkey else { return nil }
            return AnySettingKey.stringOrBoolKey(named: name)
        }
        let keys = Self.portableSettingsKeys(dynamicKeys)
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        let snapshot = SettingsSnapshotter.capture(
            store: DefaultSettingsStore.shared,
            keys: keys,
            appVersion: version
        )
        return try? snapshot.encoded()
    }

    /// Restores only this build's catalog settings plus well-formed dynamic
    /// extension-option and action-hotkey keys. Secret options remain in OpenClip's local secret store and are
    /// deliberately neither exported nor overwritten.
    @discardableResult
    public func restoreSettingsBackupSnapshot(_ data: Data) -> Bool {
        guard let snapshot = try? SettingsSnapshot.decode(data),
              snapshot.schemaVersion == SettingsSnapshot.currentSchemaVersion else { return false }
        let dynamicKeys = snapshot.values.keys.compactMap { name -> AnySettingKey? in
            let isActionOption = Self.isDynamicActionOptionKey(name)
            let isActionHotkey = name.hasPrefix("KeyboardShortcuts_actionHotkey.")
            guard isActionOption || isActionHotkey else { return nil }
            return AnySettingKey.stringOrBoolKey(named: name)
        }
        let keys = Self.portableSettingsKeys(dynamicKeys)
        _ = SettingsSnapshotter.apply(snapshot, to: DefaultSettingsStore.shared, keys: keys)
        return true
    }

    private static func isDynamicActionOptionKey(_ name: String) -> Bool {
        name.range(of: "^action\\..+\\.option\\.[^.]+$", options: .regularExpression) != nil
    }

    /// OpenClip's catalog also contains machine state, security trust
    /// decisions, onboarding history and local filesystem destinations. Those
    /// must not move to another Mac as part of a preferences backup.
    private static let nonPortableSettingNames: Set<String> = [
        "extension.trust",
        "extension.trustHashes",
        "extension.trustMigrated",
        "extension.trustHashSchemes",
        "pauseUntilTimestamp",
        "onboardingCompletedAt",
        "lastRunVersion",
        "lastRunBuild",
        "hasCompletedOnboarding",
        "hasDismissedPostOnboardingCoachMark",
        "hasDismissedStarPrompt",
        "startAtLogin",
        "fileSaveLocation",
        "actionUsageRecency",
        "lastAppUpdateNotificationIdentifier",
        "lastAnnouncedAppUpdateVersion"
    ]

    private static func portableSettingsKeys(_ dynamicKeys: [AnySettingKey]) -> [AnySettingKey] {
        let catalog = SettingsCatalog.all().filter {
            !nonPortableSettingNames.contains($0.name)
        }
        return uniqueSettingsKeys(catalog + dynamicKeys)
    }

    private static func uniqueSettingsKeys(_ keys: [AnySettingKey]) -> [AnySettingKey] {
        var seen = Set<String>()
        return keys.filter { seen.insert($0.name).inserted }
    }

    private func startExtensionWatcher() {
        let watcher = ExtensionsDirectoryWatcher {
            await ExtensionManager.shared.loadExtensions(from: Constants.extensionsDirectory)
        }
        watcher.start(watching: Constants.extensionsDirectory)
        extensionsWatcher = watcher
    }

    private static func invalidateCachesAfterExtensionReload() {
        VisibilityPredicateRuntime.shared.invalidate()
        LocalIconCache.shared.clear()
    }

    // MARK: - Start / stop (the enable switch)

    private func startMonitors() {
        // Re-arm the names shutdown() disabled; .cancelCaptureText stays off
        // until a capture begins (HotkeyManager enables it then).
        KeyboardShortcuts.enable(.togglePopup, .captureText)
        KeyboardShortcuts.isEnabled = true
        if PermissionManager.shared.isAccessibilityGranted {
            selectionMonitor?.start()
            doubleTapMonitor?.start()
        }
        isRunning = true
    }

    private func stopMonitors() {
        selectionMonitor?.stop()
        doubleTapMonitor?.stop()
        captureTextController?.cancel()
        KeyboardShortcuts.disable(.togglePopup)
        KeyboardShortcuts.disable(.captureText)
        KeyboardShortcuts.disable(.cancelCaptureText)
        KeyboardShortcuts.isEnabled = false
        extensionsWatcher?.stop()
        ExtensionUpdateManager.shared.stopAutomaticUpdates()
        popupController?.hide()
        isRunning = false
    }
}
