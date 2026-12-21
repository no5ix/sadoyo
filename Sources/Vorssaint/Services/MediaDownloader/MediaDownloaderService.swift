// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Sadoyo's Media Downloader feature: the download window, its model and its
/// shortcuts, ported from the standalone MediaDownloader app
/// (github.com/pixel-point/media-downloader) and run inside this app.
///
/// It follows the repository's one-binding-per-feature rule: FeatureRuntime
/// calls `syncWithPreferences()` at launch and whenever the feature's
/// availability, its switch, or its shortcuts move. Installing the feature in
/// the hub and turning its switch on arms the show-window shortcut; the
/// download window, the dependency panel, the history and the trim panel
/// then behave the way the standalone app behaves. While the feature is off
/// the shortcut is not registered, its windows are closed, and nothing about
/// it runs: each download, trim and thumbnail is a plain per-use process, and
/// the history is a plain file.
@MainActor
final class MediaDownloaderService: ObservableObject {
    static let shared = MediaDownloaderService()

    /// The window's model state, as in the standalone app's AppModel.
    @Published var inputText = ""
    @Published private(set) var history: [MediaDownloaderItem] = []
    @Published private(set) var isDownloading = false
    @Published var statusMessage: String?
    @Published var activeTrimSession: MediaDownloaderTrimSession?
    /// True while the show-window shortcut is armed.
    @Published private(set) var isRunning = false
    /// Live `yt-dlp` / `ffmpeg` presence, re-checked when windows appear.
    @Published private(set) var dependencyStatus = MediaDownloaderDependencyStatus(missingTools: [])

    private var preferences = MediaDownloaderPreferences()
    private let historyStore = MediaDownloaderHistoryStore()
    private let engine = MediaDownloaderEngine()
    private let thumbnailGenerator = MediaDownloaderThumbnailGenerator()
    private let trimExporter = MediaDownloaderTrimExporter()
    private var pasteTask: Task<Void, Never>?
    private var didLoadHistory = false

    /// The focused window's key routing, installed by the root view and fed
    /// by the spotlight window's `sendEvent`. The standalone app kept this in
    /// a process-wide singleton; Sadoyo scopes it to this service.
    let keyboardRouter = MediaDownloaderKeyboardRouter()

    private var activationHotKey: MediaDownloaderGlobalHotKey?
    private var shortcutsObserver: NSObjectProtocol?
    private var resignObserver: NSObjectProtocol?
    private var window: MediaDownloaderSpotlightWindow?
    private var setupWindow: MediaDownloaderSpotlightWindow?

    private init() {
        shortcutsObserver = NotificationCenter.default.addObserver(
            forName: .mediaDownloaderShortcutsDidChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            // A window-shortcut record only matters to the live window; the
            // show-window record re-arms the global registration.
            guard notification.object == nil else { return }
            Task { @MainActor [weak self] in
                self?.updateActivationHotKey()
            }
        }
        // The spotlight window follows the standalone app: it is visible only
        // while Sadoyo is the frontmost app.
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.hideWindows()
            }
        }
    }

    var downloadFolderPath: String {
        preferences.downloadFolder.path
    }

    func windowShortcut(for shortcut: MediaDownloaderWindowShortcut) -> MediaDownloaderKeyShortcut {
        preferences.windowShortcut(for: shortcut)
    }

    var showShortcut: GlobalShortcut {
        preferences.showShortcut
    }

    /// Whether the feature should be running: installed in the hub AND its
    /// switch is on. The rule lives with the preferences layer, where the
    /// test harness can reach it.
    nonisolated static func shouldRun(
        featureInstalled: Bool = AppFeature.mediaDownloader.isAvailable,
        enabled: Bool = UserDefaults.standard.bool(forKey: DefaultsKey.mediaDownloaderEnabled)) -> Bool {
        MediaDownloaderPreferences.shouldRun(featureInstalled: featureInstalled,
                                             enabled: enabled)
    }

    /// The single start/stop decision the binding and the settings page
    /// share: arm the shortcut and be ready to show, or take the shortcut off
    /// and close the windows.
    func syncWithPreferences() {
        let wanted = Self.shouldRun()
        guard wanted != isRunning || (wanted && activationHotKey == nil) else { return }
        if wanted {
            ensureHotKey()
            updateActivationHotKey()
            isRunning = true
        } else {
            pasteTask?.cancel()
            pasteTask = nil
            activationHotKey?.unregister()
            activationHotKey = nil
            hideWindows()
            isRunning = false
        }
    }

    // MARK: - Windows

    /// Shows the download window, or the dependency setup window when
    /// yt-dlp/ffmpeg are missing, centered on the display holding the mouse.
    func showWindow(activate: Bool = true) {
        guard isRunning else { return }

        dependencyStatus = MediaDownloaderDependencies.check()

        if dependencyStatus.isSatisfied {
            setupWindow?.orderOut(nil)
            presentWindow(activate: activate)
        } else {
            window?.orderOut(nil)
            presentSetupWindow(activate: activate)
        }
    }

    func hideWindows() {
        window?.orderOut(nil)
        setupWindow?.orderOut(nil)
    }

    /// The settings page's "Check again": re-read the tools and move the
    /// visible window from setup to download once they arrive.
    func checkDependenciesAgain() {
        dependencyStatus = MediaDownloaderDependencies.check()

        if dependencyStatus.isSatisfied {
            setupWindow?.orderOut(nil)
            presentWindow(activate: true)
        } else {
            presentSetupWindow(activate: true)
        }
    }

    func copyInstallPrompt() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(
            FeatureStrings.mediaDownloader(L10n.shared.language).installPrompt,
            forType: .string)
    }

    /// The feature page in Sadoyo's Settings, the way every embedded feature
    /// opens it: route, then ask the app delegate for the window.
    func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        SettingsRouter.shared.request(FeatureSettingsDestination(.mediaDownloader),
                                      sidebarFeature: .mediaDownloader)
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }

    // MARK: - Model actions (ported from the standalone app's AppModel)

    func chooseDownloadFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = preferences.downloadFolder
        panel.prompt = "Choose"

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        preferences.downloadFolder = url
    }

    func handlePasteCandidate() {
        pasteTask?.cancel()

        let candidate = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard MediaDownloaderURLValidator.looksLikeWebURL(candidate) else {
            return
        }

        pasteTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            await self?.startDownloadIfNeeded(candidate)
        }
    }

    func submitInput() {
        pasteTask?.cancel()
        Task { [weak self] in
            guard let self else { return }
            await self.startDownloadIfNeeded(self.inputText)
        }
    }

    func copyFile(_ item: MediaDownloaderItem) {
        MediaDownloaderClipboard.copyFile(URL(fileURLWithPath: item.filePath))
        statusMessage = FeatureStrings.mediaDownloader(L10n.shared.language)
            .statusCopiedFormat.replacingOccurrences(of: "%@", with: item.displayName)
    }

    func revealInFinder(_ item: MediaDownloaderItem) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.filePath)])
    }

    func openSourceURL(_ item: MediaDownloaderItem) {
        guard let url = URL(string: item.sourceURL) else { return }
        NSWorkspace.shared.open(url)
    }

    func deleteHistoryItem(_ item: MediaDownloaderItem) {
        history.removeAll { $0.id == item.id }
        historyStore.save(history)

        if activeTrimSession?.item.id == item.id {
            activeTrimSession = nil
        }
    }

    func clearHistory() {
        history.removeAll()
        historyStore.save(history)
        activeTrimSession = nil
    }

    func editTrim(_ item: MediaDownloaderItem) {
        activeTrimSession = MediaDownloaderTrimSession(item: item)
    }

    func closeTrim() {
        activeTrimSession = nil
    }

    func saveActiveTrim(_ selection: MediaDownloaderTrimSelection) async throws -> URL {
        guard let session = activeTrimSession else {
            throw MediaDownloaderTrimExportError.invalidRange
        }

        let outputURL = await trimExporter.saveURL(for: session.fileURL, selection: selection)
        return try await trimExporter.exportTrim(
            sourceURL: session.fileURL,
            selection: selection,
            to: outputURL
        )
    }

    func copyActiveTrim(_ selection: MediaDownloaderTrimSelection) async throws {
        guard let session = activeTrimSession else {
            throw MediaDownloaderTrimExportError.invalidRange
        }

        let outputURL = try await trimExporter.temporaryURL(for: session.fileURL)
        let trimmedURL = try await trimExporter.exportTrim(
            sourceURL: session.fileURL,
            selection: selection,
            to: outputURL
        )
        MediaDownloaderClipboard.copyFile(trimmedURL)
    }

    private func startDownloadIfNeeded(_ rawURL: String) async {
        let sourceURL = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isDownloading else { return }
        let text = FeatureStrings.mediaDownloader(L10n.shared.language)
        guard MediaDownloaderURLValidator.looksLikeWebURL(sourceURL) else {
            statusMessage = text.statusInvalidURL
            return
        }

        isDownloading = true
        statusMessage = text.statusDownloading

        do {
            let result = try await engine.download(sourceURL: sourceURL, destinationFolder: preferences.downloadFolder)
            let thumbnailPath = try? await thumbnailGenerator.thumbnailPath(for: result.fileURL)
            let item = MediaDownloaderItem(
                sourceURL: sourceURL,
                title: result.title,
                filePath: result.fileURL.path,
                thumbnailPath: thumbnailPath?.path,
                createdAt: Date()
            )

            loadHistoryIfNeeded()
            history.insert(item, at: 0)
            historyStore.save(history)
            MediaDownloaderClipboard.copyFile(result.fileURL)
            activeTrimSession = MediaDownloaderTrimSession(item: item)
            inputText = ""
            statusMessage = text.statusDownloadedCopied
        } catch {
            statusMessage = error.localizedDescription
        }

        isDownloading = false
    }

    // MARK: - Windows plumbing (ported from the standalone app's AppDelegate)

    private func loadHistoryIfNeeded() {
        guard !didLoadHistory else { return }
        didLoadHistory = true
        if history.isEmpty {
            history = historyStore.load()
        }
    }

    private func ensureHotKey() {
        guard activationHotKey == nil else { return }
        activationHotKey = MediaDownloaderGlobalHotKey { [weak self] in
            self?.showWindow(activate: true)
        }
    }

    private func updateActivationHotKey() {
        guard isRunning, let activationHotKey else { return }
        activationHotKey.register(preferences.showShortcut)
    }

    private func presentWindow(activate: Bool) {
        loadHistoryIfNeeded()
        let window = makeWindowIfNeeded()
        centerWindowOnCurrentDisplay(window)
        window.makeKeyAndOrderFront(nil)

        if activate {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func presentSetupWindow(activate: Bool) {
        let window = makeSetupWindowIfNeeded()
        window.contentView = makeSetupContentView()
        centerWindowOnCurrentDisplay(window)
        window.makeKeyAndOrderFront(nil)

        if activate {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func makeWindowIfNeeded() -> MediaDownloaderSpotlightWindow {
        if let window {
            return window
        }

        let windowSize = preferredWindowSize(for: currentDisplayVisibleFrame())

        let contentView = NSHostingView(
            rootView: MediaDownloaderRootView(service: self)
                .frame(width: windowSize.width, height: windowSize.height)
        )

        let window = MediaDownloaderSpotlightWindow(
            contentRect: NSRect(origin: .zero, size: windowSize),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false,
            keyboardRouter: keyboardRouter
        )

        window.contentView = contentView
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isMovableByWindowBackground = false
        window.level = .normal
        window.collectionBehavior = [.moveToActiveSpace]
        window.title = FeatureStrings.mediaDownloader(L10n.shared.language).windowTitle
        centerWindowOnCurrentDisplay(window)

        self.window = window
        return window
    }

    private func makeSetupWindowIfNeeded() -> MediaDownloaderSpotlightWindow {
        if let window = setupWindow {
            return window
        }

        let window = MediaDownloaderSpotlightWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 360),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false,
            keyboardRouter: keyboardRouter
        )

        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isMovableByWindowBackground = true
        window.level = .normal
        window.collectionBehavior = [.moveToActiveSpace]
        window.title = FeatureStrings.mediaDownloader(L10n.shared.language).windowTitle

        setupWindow = window
        return window
    }

    private func makeSetupContentView() -> NSView {
        NSHostingView(
            rootView: MediaDownloaderSetupView(
                status: dependencyStatus,
                onCopyPrompt: { [weak self] in self?.copyInstallPrompt() },
                onCheckAgain: { [weak self] in self?.checkDependenciesAgain() }
            )
            .frame(width: 520, height: 360)
        )
    }

    private func centerWindowOnCurrentDisplay(_ window: NSWindow) {
        let visibleFrame = currentDisplayVisibleFrame()
        let windowSize = window.frame.size
        window.setFrameOrigin(NSPoint(
            x: visibleFrame.midX - windowSize.width / 2,
            y: visibleFrame.midY - windowSize.height / 2
        ))
    }

    private func currentDisplayVisibleFrame() -> NSRect {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouseLocation) } ?? NSScreen.main
        return screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 900, height: 1060)
    }

    private func preferredWindowSize(for visibleFrame: NSRect) -> NSSize {
        NSSize(
            width: min(860, max(760, visibleFrame.width - 32)),
            height: min(1060, max(760, visibleFrame.height - 24))
        )
    }
}
