// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Builds OpenClip's dropdown, the menu Sadoyo nests under the app's own menu
/// bar item as "OpenClip" when the feature is on. It is not a status item of
/// its own: `presentContextMenu` in `AppDelegate` asks this controller for a
/// submenu and shows it inside Sadoyo's existing menu.
///
/// The submenu is rebuilt every time it opens, so the status line reflects the
/// live engine state. Its items open the OpenClip settings page directly (the
/// SettingsRouter request lands on the page and opens the window) and summon
/// the action popup at the frontmost app, the same path as ⌥⌘C.
@MainActor
final class OpenClipMenuBarController: NSObject, NSMenuDelegate {
    private weak var service: OpenClipService?
    /// The action target for every item. It is the app delegate, the same
    /// target the app's own menu items use in this transient menu host, so the
    /// items fire exactly like the VV submenu. The controller owns the
    /// per-item closures; AppDelegate just runs the carried OpenClipMenuAction.
    private weak var actionTarget: AppDelegate?
    private let menu = NSMenu()

    init(service: OpenClipService, app: AppDelegate) {
        self.service = service
        self.actionTarget = app
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
    }

    /// The submenu for the app menu's "OpenClip" item. The delegate rebuilds
    /// its contents on open, so the returned menu is always current.
    func makeSubmenu(title: String) -> NSMenu {
        menu.title = title
        return menu
    }

    // MARK: - Menu building

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let text = FeatureStrings.openClip(L10n.shared.language)

        add(text.runningNow, subtitle: nil, enabled: false)

        menu.addItem(.separator())

        addAction(text.openSettings) { [weak self] in self?.openSettings() }
        addAction(text.showPopup) { [weak self] in self?.service?.triggerPopup() }
    }

    // MARK: - Items

    private func add(_ title: String, subtitle: String?, enabled: Bool) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = enabled
        if let subtitle {
            item.toolTip = subtitle
        }
        menu.addItem(item)
    }

    private func addAction(_ title: String, _ run: @escaping () -> Void) {
        let item = NSMenuItem(title: title, action: #selector(AppDelegate.openClipMenuAction(_:)), keyEquivalent: "")
        item.target = actionTarget
        item.representedObject = OpenClipMenuAction(run)
        menu.addItem(item)
    }

    // MARK: - Actions

    private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        SettingsRouter.shared.request(FeatureSettingsDestination(.openClip), sidebarFeature: .openClip)
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }
}

/// A closure carried as an `NSMenuItem.representedObject`, so the menu's
/// target/action can run type-erased per-item handlers. `AppDelegate.openClipMenuAction`
/// runs it, keeping the app delegate as the single action target for the menu.
final class OpenClipMenuAction: NSObject {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
}
