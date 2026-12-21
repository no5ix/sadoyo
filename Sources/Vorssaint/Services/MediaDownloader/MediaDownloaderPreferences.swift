// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Carbon.HIToolbox
import Foundation

/// The feature's persisted choices: the download folder and the three
/// shortcuts. The storage keys are Sadoyo's own DefaultsKey entries; the
/// shapes are the ported app's PreferencesStore (the window shortcuts keep
/// the standalone app's JSON encoding).
struct MediaDownloaderPreferences {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Whether the feature should be running: installed in the hub AND its
    /// switch is on. Pure, so the rule is testable without the app.
    static func shouldRun(
        featureInstalled: Bool = AppFeature.mediaDownloader.isAvailable,
        enabled: Bool = UserDefaults.standard.bool(forKey: DefaultsKey.mediaDownloaderEnabled)) -> Bool {
        featureInstalled && enabled
    }

    var downloadFolder: URL {
        get {
            if let path = defaults.string(forKey: DefaultsKey.mediaDownloaderDownloadFolder),
               !path.isEmpty {
                return URL(fileURLWithPath: path, isDirectory: true)
            }

            let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            return downloads
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads", isDirectory: true)
        }
        set {
            defaults.set(newValue.path, forKey: DefaultsKey.mediaDownloaderDownloadFolder)
        }
    }

    func windowShortcut(for shortcut: MediaDownloaderWindowShortcut) -> MediaDownloaderKeyShortcut {
        guard let data = defaults.data(forKey: shortcut.defaultsKey),
              let stored = try? JSONDecoder().decode(MediaDownloaderKeyShortcut.self, from: data) else {
            return shortcut.defaultShortcut
        }

        return stored
    }

    func setWindowShortcut(_ shortcut: MediaDownloaderKeyShortcut,
                           for action: MediaDownloaderWindowShortcut) {
        guard let data = try? JSONEncoder().encode(shortcut) else { return }
        defaults.set(data, forKey: action.defaultsKey)
        NotificationCenter.default.post(name: .mediaDownloaderShortcutsDidChange, object: action)
    }

    var showShortcut: GlobalShortcut {
        get {
            // Read from the same store the setter writes: the app's copy is
            // standard, a test's copy is its own suite.
            let raw = defaults.string(forKey: DefaultsKey.mediaDownloaderShowShortcut)
            if let raw, let stored = GlobalShortcut(storageValue: raw) {
                return stored
            }
            return .mediaDownloaderDefault
        }
    }

    /// The one write path for the show-window shortcut: store it, then post
    /// the change notification the live registration listens for.
    mutating func setShowShortcut(_ shortcut: GlobalShortcut) {
        defaults.set(shortcut.storageValue, forKey: DefaultsKey.mediaDownloaderShowShortcut)
        NotificationCenter.default.post(name: .mediaDownloaderShortcutsDidChange, object: nil)
    }
}

extension GlobalShortcut {
    /// The show-window default, beside the screenshot layer: ⌘⇧6.
    static let mediaDownloaderDefault = GlobalShortcut(keyCode: Int64(kVK_ANSI_6),
                                                       modifiers: [.command, .shift])
}
