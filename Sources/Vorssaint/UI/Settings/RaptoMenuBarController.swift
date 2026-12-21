// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Builds Rapto's dropdown, the menu Sadoyo nests under the app's own menu
/// bar item as "Rapto" when the feature is on. It is not a status item of
/// its own: `presentContextMenu` in `AppDelegate` asks this controller for a
/// submenu and shows it inside Sadoyo's existing menu.
///
/// The submenu is rebuilt every time it opens, so the status line reflects
/// the live runtime state. Its items open the Rapto settings page directly
/// (the SettingsRouter request lands on the page and opens the window, the
/// same routing shape as the OpenClip and TailRemote submenus) and run
/// Rapto's own Pause/Resume without touching the feature switch.
@MainActor
final class RaptoMenuBarController: NSObject, NSMenuDelegate {
    private weak var service: RaptoService?
    /// The action target for every item. It is the app delegate, the same
    /// target the app's own menu items use in this transient menu host, so
    /// the items fire exactly like the OpenClip submenu. The controller owns
    /// the per-item closures; AppDelegate just runs the carried RaptoMenuAction.
    private weak var actionTarget: AppDelegate?
    private let menu = NSMenu()

    init(service: RaptoService, app: AppDelegate) {
        self.service = service
        self.actionTarget = app
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
    }

    /// The submenu for the app menu's "Rapto" item. The delegate rebuilds
    /// its contents on open, so the returned menu is always current.
    func makeSubmenu(title: String) -> NSMenu {
        menu.title = title
        return menu
    }

    // MARK: - Menu building

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let text = FeatureStrings.rapto(L10n.shared.language)

        add(statusLine(text), subtitle: nil, enabled: false)

        menu.addItem(.separator())

        addAction(text.openSettings) { [weak self] in self?.openSettings() }
        if service?.isRunning == true {
            if service?.isPaused == true {
                addAction(text.resumeTiling) { [weak self] in self?.service?.setPaused(false) }
            } else {
                addAction(text.pauseTiling) { [weak self] in self?.service?.setPaused(true) }
            }
        }
    }

    private func statusLine(_ text: RaptoFeatureStrings) -> String {
        guard let service else { return text.notRunning }
        if service.isRunning, !service.isPaused { return text.runningNow }
        if service.isRunning { return text.pausedNow }
        return text.notRunning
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
        let item = NSMenuItem(title: title, action: #selector(AppDelegate.openRaptoMenuAction(_:)), keyEquivalent: "")
        item.target = actionTarget
        item.representedObject = RaptoMenuAction(run)
        menu.addItem(item)
    }

    // MARK: - Actions

    private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        SettingsRouter.shared.request(FeatureSettingsDestination(.rapto), sidebarFeature: .rapto)
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }
}

/// A closure carried as an `NSMenuItem.representedObject`, so the menu's
/// target/action can run type-erased per-item handlers. `AppDelegate.openRaptoMenuAction`
/// runs it, keeping the app delegate as the single action target for the menu.
final class RaptoMenuAction: NSObject {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
}
