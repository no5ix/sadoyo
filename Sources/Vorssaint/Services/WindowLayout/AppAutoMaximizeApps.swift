// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The applications that get a maximized window as they launch.
///
/// A small store of its own, in the shape the other Window Management lists
/// use, so the page, the launch watcher and the settings backup all read one
/// sanitized list of bundle identifiers. Bundle identifiers, not display
/// names: the list has to survive a renamed app, a system language change, and
/// an app that ships a different name per region.
final class AppAutoMaximizeApps: ObservableObject {
    static let shared = AppAutoMaximizeApps()

    @Published private(set) var apps: [String]

    private init() {
        apps = Self.current()
    }

    static func current(defaults: UserDefaults = .standard) -> [String] {
        AppAutoMaximizeSupport.sanitizedBundleIDs(
            defaults.stringArray(forKey: DefaultsKey.appAutoMaximizeApps)
                ?? AppAutoMaximizeSupport.defaultBundleIDs)
    }

    func add(_ bundleID: String) {
        write(apps + [bundleID])
    }

    func remove(_ bundleID: String) {
        write(apps.filter { $0 != bundleID })
    }

    /// Sanitized on the way in, so a hand-edited preference file cannot put a
    /// blank entry, a duplicate, or a path in the list.
    private func write(_ raw: [String]) {
        let updated = AppAutoMaximizeSupport.sanitizedBundleIDs(raw)
        guard updated != apps else { return }
        UserDefaults.standard.set(updated, forKey: DefaultsKey.appAutoMaximizeApps)
        apps = updated
    }
}
