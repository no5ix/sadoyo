// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import Foundation

/// Regression tests for the Media Downloader feature: its place in the
/// feature catalog, the one start/stop rule, the ported download window's
/// pure logic (URL validation, the history keyboard viewport, shortcut
/// persistence, the accurate trim export arguments, the timeline drag
/// geometry) and the completeness of its localized words.
///
/// These do not open a window, install a global hotkey, run yt-dlp/ffmpeg,
/// or ask for a permission. They assert the decisions that route a feature
/// switch to a running shortcut and the ported window's testable logic.
enum MediaDownloaderFeatureTests {
    static func run(_ suite: TestSuite) {
        catalogChecks(suite)
        startStopRuleChecks(suite)
        urlValidationChecks(suite)
        shortcutChecks(suite)
        trimChecks(suite)
        historyItemChecks(suite)
        viewportChecks(suite)
        dependencyChecks(suite)
        timelineChecks(suite)
        localizationChecks(suite)
    }

    // MARK: - Catalog and start/stop

    private static func catalogChecks(_ suite: TestSuite) {
        suite.expect(AppFeature.mediaDownloader.group == .tools,
               "Media Downloader lives in the tools group")
        suite.expect(!AppFeature.mediaDownloader.installedByDefault,
               "Media Downloader is opt-in: an update never arms a new global shortcut by itself")
        suite.expect(AppFeature.mediaDownloader.enabledKeys == [DefaultsKey.mediaDownloaderEnabled],
               "Media Downloader has one master switch")
        suite.expect(AppFeature.mediaDownloader.permissions.contains(.filesAndFolders),
               "Media Downloader declares the Downloads-folder permission it uses")
        suite.expect(AppFeature.mediaDownloader.settingsDestination.page == .mediaDownloader,
               "the hub tile opens Media Downloader's own settings page")
        suite.expect(AppFeature.mediaDownloader.availabilityKey
                       == DefaultsKey.featureAvailable("mediaDownloader"),
               "availability key is derived from the stable raw value")
        suite.expect(AppFeature.allCases.contains(.mediaDownloader)
                && AppFeature.features(in: .tools).contains(.mediaDownloader),
               "Media Downloader is installed by the tools group's feature list")
        suite.expect(Defaults.registeredDefaults[DefaultsKey.mediaDownloaderEnabled] as? Bool == false,
               "the master switch ships off in the registered defaults")
        suite.expect(!AppFeature.mediaDownloader.monitorsPermissionChanges,
               "Media Downloader asks for Downloads access at download time, never by polling")
        // The Settings page is reachable through the visibility gate, so
        // uninstalling the feature takes the page away with it.
        suite.expect(FeatureVisibilitySupport.features(for: .mediaDownloader) == [.mediaDownloader],
               "the settings page is gated on the feature alone")
    }

    private static func startStopRuleChecks(_ suite: TestSuite) {
        suite.expect(MediaDownloaderPreferences.shouldRun(featureInstalled: true, enabled: true),
               "installed and on runs")
        suite.expect(!MediaDownloaderPreferences.shouldRun(featureInstalled: true, enabled: false),
               "installed but off is quiet")
        suite.expect(!MediaDownloaderPreferences.shouldRun(featureInstalled: false, enabled: true),
               "uninstalled never runs, even with a stale enable key")
        suite.expect(!MediaDownloaderPreferences.shouldRun(featureInstalled: false, enabled: false),
               "uninstalled and off is quiet")
    }

    // MARK: - URL validation (ported from the standalone app)

    private static func urlValidationChecks(_ suite: TestSuite) {
        suite.expect(MediaDownloaderURLValidator.looksLikeWebURL("https://youtube.com/watch?v=1"),
               "https URLs are accepted")
        suite.expect(MediaDownloaderURLValidator.looksLikeWebURL("  http://example.com/x  "),
               "surrounding whitespace is tolerated")
        suite.expect(!MediaDownloaderURLValidator.looksLikeWebURL("ftp://example.com"),
               "ftp is rejected")
        suite.expect(!MediaDownloaderURLValidator.looksLikeWebURL("example.com"),
               "a scheme-less host is rejected")
        suite.expect(!MediaDownloaderURLValidator.looksLikeWebURL("https://"),
               "a scheme without a host is rejected")
        suite.expect(!MediaDownloaderURLValidator.looksLikeWebURL(""),
               "empty input is rejected")
    }

    // MARK: - Shortcuts

    private static func shortcutChecks(_ suite: TestSuite) {
        suite.expect(MediaDownloaderWindowShortcut.copy.defaultShortcut.displayText == "↩"
                && MediaDownloaderWindowShortcut.openTrim.defaultShortcut.displayText == "⌘ ↩",
               "the window shortcuts display their default caps")
        suite.expect(GlobalShortcut.mediaDownloaderDefault.keyCode == Int64(kVK_ANSI_6)
                && GlobalShortcut.mediaDownloaderDefault.modifiers == [.command, .shift],
               "the show-window default is Command-Shift-6")
        suite.expect(GlobalShortcutRole.mediaDownloader.storageKey
                       == DefaultsKey.mediaDownloaderShowShortcut
                && GlobalShortcutRole.mediaDownloader.feature == .mediaDownloader
                && GlobalShortcutRole.mediaDownloader.requiredEnableKeys
                    == [DefaultsKey.mediaDownloaderEnabled],
               "the show-window shortcut is a first-class role behind the feature switch")

        let suiteName = "vorss.tests.MediaDownloaderFeatureTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var prefs = MediaDownloaderPreferences(defaults: defaults)
        let recorded = MediaDownloaderKeyShortcut(keyCode: 8, modifiers: [.command, .option])
        prefs.setWindowShortcut(recorded, for: .copy)
        suite.expect(prefs.windowShortcut(for: .copy) == recorded,
               "a recorded window shortcut round-trips through the defaults")
        suite.expect(prefs.windowShortcut(for: .openTrim)
                       == MediaDownloaderWindowShortcut.openTrim.defaultShortcut,
               "recording one window shortcut leaves the other at its default")

        prefs.setShowShortcut(recorded.asGlobalShortcut)
        suite.expect(prefs.showShortcut == recorded.asGlobalShortcut,
               "the show-window shortcut persists")

        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads", isDirectory: true)
        suite.expect(prefs.downloadFolder.standardizedFileURL.path
                       == downloads.standardizedFileURL.path,
               "the default download folder is the system Downloads folder")
        let custom = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("MediaDownloaderCustom-\(UUID().uuidString)", isDirectory: true)
        prefs.downloadFolder = custom
        suite.expect(prefs.downloadFolder.standardizedFileURL.path
                       == custom.standardizedFileURL.path,
               "a chosen download folder persists")

        // Modifier flags beyond the shortcut's own (Caps Lock) must not break
        // the in-window match, as in the standalone app.
        let trim = MediaDownloaderKeyShortcut(keyCode: 36, modifiers: [.command])
        let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command, .capsLock],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "\r",
            charactersIgnoringModifiers: "\r",
            isARepeat: false,
            keyCode: 36
        )!
        suite.expect(trim.matches(event),
               "non-shortcut modifier flags are ignored when matching")
    }

    // MARK: - Trim (ported from the standalone app)

    private static func trimChecks(_ suite: TestSuite) {
        let sourceURL = URL(fileURLWithPath: "/tmp/source.mp4")
        let outputURL = URL(fileURLWithPath: "/tmp/output.mp4")
        let arguments = MediaDownloaderTrimExporter.exportArguments(
            sourceURL: sourceURL,
            selection: MediaDownloaderTrimSelection(start: 1.234, end: 3.456),
            outputURL: outputURL
        )

        suite.expect(arguments.first == "ffmpeg", "the exporter runs ffmpeg")
        suite.expect(arguments.last == outputURL.path, "the output path is last")
        suite.expect(containsSequence(arguments, ["-i", sourceURL.path, "-ss", "1.234"]),
               "the trim starts at the chosen time")
        suite.expect(containsSequence(arguments, ["-t", "2.222"]),
               "the trim lasts the chosen span")
        suite.expect(containsSequence(arguments, ["-c:v", "libx264"]),
               "the video is re-encoded, not stream-copied")
        suite.expect(containsSequence(arguments, ["-pix_fmt", "yuv420p"]),
               "the re-encode stays broadly compatible")

        let selection = MediaDownloaderTrimSelection(start: 30, end: 5)
        let clamped = selection.clamped(to: 60)
        suite.expect(clamped == MediaDownloaderTrimSelection(start: 30, end: 30.25),
               "an inverted range is clamped to the legal minimum")
        suite.expect(MediaDownloaderTrimSelection(start: 90, end: 120).clamped(to: 60)
                       == MediaDownloaderTrimSelection(start: 60, end: 60),
               "a range past the end is clamped into the video")
        suite.expect(MediaDownloaderTrimSelection(start: 3, end: 4).clamped(to: 0)
                       == MediaDownloaderTrimSelection(start: 0, end: 0),
               "an unknown duration yields an empty selection")
    }

    private static func containsSequence(_ arguments: [String], _ expected: [String]) -> Bool {
        guard !expected.isEmpty, expected.count <= arguments.count else { return false }
        return arguments.indices.contains { index in
            let end = index + expected.count
            guard end <= arguments.count else { return false }
            return Array(arguments[index..<end]) == expected
        }
    }

    // MARK: - History items (ported from the standalone app)

    private static func historyItemChecks(_ suite: TestSuite) {
        func item(_ sourceURL: String) -> MediaDownloaderItem {
            MediaDownloaderItem(sourceURL: sourceURL, title: "", filePath: "/tmp/clip.mp4",
                                thumbnailPath: nil, createdAt: Date())
        }

        suite.expect(item("https://www.youtube.com/watch?v=1").sourceName == "YouTube",
               "YouTube hosts name the source")
        suite.expect(item("https://twitter.com/x/status/1").sourceName == "X",
               "twitter.com is X")
        suite.expect(item("https://www.instagram.com/reel/1").sourceName == "Instagram",
               "Instagram is Instagram with www stripped")
        suite.expect(item("https://vimeo.com/1").sourceName == "Vimeo",
               "Vimeo is capitalized")
        suite.expect(item("https://example.com/video").sourceName == "Example",
               "other hosts are title-cased")
        suite.expect(item("clip.mp4").sourceName == "Web",
               "a source without a host reads as Web")
        suite.expect(item("https://example.com/video").displayName == "clip.mp4",
               "an untitled download shows its file name")

        let historyURL = MediaDownloaderLayout.layoutDirectory()
            .appendingPathComponent("history.json")
        suite.expect(historyURL.pathComponents.suffix(2).map { $0 } == ["MediaDownloader", "history.json"],
               "the history lives in the feature's Application Support folder")
    }

    // MARK: - Keyboard viewport (ported from the standalone app)

    private static func viewportChecks(_ suite: TestSuite) {
        var viewport = MediaDownloaderHistoryViewport(visibleRowLimit: 4)

        for index in 0...3 {
            suite.expect(viewport.scrollTarget(for: index, itemCount: 9) == nil,
                   "the first four selections do not scroll")
        }
        suite.expect(viewport.visibleStartIndex == 0, "the list stays at the top")

        suite.expect(viewport.scrollTarget(for: 4, itemCount: 9)
                       == MediaDownloaderScrollTarget(index: 4, edge: .bottom),
               "leaving the bottom of the window scrolls down")
        suite.expect(viewport.visibleStartIndex == 1, "the window follows the selection")

        for index in 5...6 {
            _ = viewport.scrollTarget(for: index, itemCount: 9)
        }
        suite.expect(viewport.visibleStartIndex == 3, "walking further down keeps scrolling")
        suite.expect(viewport.scrollTarget(for: 2, itemCount: 9)
                       == MediaDownloaderScrollTarget(index: 2, edge: .top),
               "leaving the top of the window scrolls up")

        viewport.clamp(itemCount: 2)
        suite.expect(viewport.visibleStartIndex == 0, "a shrinking list clamps the window back to the top")
    }

    // MARK: - Dependencies (ported from the standalone app)

    private static func dependencyChecks(_ suite: TestSuite) {
        suite.expect(MediaDownloaderDependencies.executablePath(named: "sh") != nil,
               "a tool that is on every Mac is found")
        suite.expect(MediaDownloaderDependencies.executablePath(named: "definitely-not-a-tool-\(UUID().uuidString)") == nil,
               "a missing tool is reported missing")
        let path = MediaDownloaderDependencies.processEnvironment["PATH"] ?? ""
        suite.expect(path.contains("/opt/homebrew/bin") && path.contains("/usr/local/bin"),
               "the tool environment searches the Homebrew locations")
    }

    // MARK: - Timeline drag (ported from the standalone app)

    private static func timelineChecks(_ suite: TestSuite) {
        let control = MediaDownloaderTrimTimelineControl(
            frame: NSRect(x: 0, y: 0, width: 640, height: 60))
        control.duration = 100
        control.selection = MediaDownloaderTrimSelection(start: 10, end: 40)
        control.playheadTime = 10

        // Clicking the start handle previews the selection edge without
        // moving the selection itself.
        var changes: [(MediaDownloaderTrimSelection, Double)] = []
        control.selectionDidChange = { selection, previewTime in
            changes.append((selection, previewTime))
        }
        let handlePoint = CGPoint(x: 0.5 + 639 * 0.10, y: 30).moved(dx: 6, dy: 0)
        control.mouseDown(with: mouseEvent(type: .leftMouseDown, at: handlePoint))
        control.mouseUp(with: mouseEvent(type: .leftMouseUp, at: handlePoint))
        suite.expect(control.selection == MediaDownloaderTrimSelection(start: 10, end: 40),
               "a click on the start handle does not move it")
        suite.expect(abs(control.playheadTime - 10) < 0.001,
               "the click previews the selection start")
        suite.expect(changes.count == 1 && abs((changes.first?.1 ?? -1) - 10) < 0.001,
               "the preview is reported once")

        // Dragging past the activation threshold preserves the grab offset.
        var latest = control.selection
        control.selectionDidChange = { selection, _ in latest = selection }
        control.mouseDown(with: mouseEvent(type: .leftMouseDown, at: handlePoint))
        control.mouseDragged(with: mouseEvent(type: .leftMouseDragged,
                                              at: handlePoint.moved(dx: 20, dy: 0)))
        control.mouseUp(with: mouseEvent(type: .leftMouseUp,
                                         at: handlePoint.moved(dx: 20, dy: 0)))
        let expectedStart = 10.0 + (20.0 / 639.0) * 100.0
        suite.expect(abs(latest.start - expectedStart) < 0.01,
               "the drag keeps the offset grabbed inside the handle")
        suite.expect(abs(latest.end - 40) < 0.001, "the end handle stays put")
    }

    private static func mouseEvent(type: NSEvent.EventType, at point: CGPoint) -> NSEvent {
        NSEvent.mouseEvent(
            with: type,
            location: point,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        )!
    }

    // MARK: - Localization

    private static func localizationChecks(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            let values = LocalizationTests.fields(FeatureStrings.mediaDownloader(language))
            suite.expect(!values.isEmpty, "Media Downloader words exist in \(language.rawValue)")
            suite.expect(values.values.allSatisfy {
                !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }, "no empty Media Downloader text in \(language.rawValue)")
            suite.expect(values.values.allSatisfy { !$0.contains("\u{2014}") },
                         "no em-dash in Media Downloader words (\(language.rawValue))")
        }
        let english = LocalizationTests.fields(FeatureStrings.mediaDownloader(.enUS))
        suite.expect(english["statusCopiedFormat"]?.contains("%@") == true
                && LocalizationTests.fields(FeatureStrings.mediaDownloader(.ja))["statusCopiedFormat"]?
                    .contains("%@") == true,
               "the copied-file format keeps its placeholder in every language")
    }
}

private extension CGPoint {
    /// Local name for the point shift: the SDK exposes a package-scoped
    /// `offsetBy(dx:dy:)` on CGPoint, so the ported test helper is renamed.
    func moved(dx: CGFloat, dy: CGFloat) -> CGPoint {
        CGPoint(x: x + dx, y: y + dy)
    }
}

private extension MediaDownloaderKeyShortcut {
    /// The same combination as the app-wide GlobalShortcut model, for
    /// showing that the show-window shortcut persists through the shared
    /// storage shape.
    var asGlobalShortcut: GlobalShortcut {
        GlobalShortcut(keyCode: Int64(keyCode),
                       modifiers: GlobalShortcutModifiers(eventFlags: modifiers))
    }
}
