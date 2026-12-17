// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Builds TailRemote's dropdown, the menu Sadoyo nests under the app's own
/// menu bar item as "TailRemote" when the feature is on. It is not a status
/// item of its own: `presentContextMenu` in `AppDelegate` asks this
/// controller for a submenu and shows it inside Sadoyo's existing menu.
///
/// The submenu is rebuilt every time it opens, so the status line reflects
/// the live host state. Its items open the TailRemote settings page directly
/// (the SettingsRouter request lands on the page and opens the window), open
/// TailRemote's own hub window, and re-run the Tailscale sync.
@MainActor
final class TailRemoteMenuBarController: NSObject, NSMenuDelegate {
    private weak var service: TailRemoteService?
    /// The action target for every item. It is the app delegate, the same
    /// target the app's own menu items use in this transient menu host, so
    /// the items fire exactly like the OpenClip submenu.
    private weak var actionTarget: AppDelegate?
    private let menu = NSMenu()

    init(service: TailRemoteService, app: AppDelegate) {
        self.service = service
        self.actionTarget = app
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
    }

    /// The submenu for the app menu's "TailRemote" item. The delegate rebuilds
    /// its contents on open, so the returned menu is always current.
    func makeSubmenu(title: String) -> NSMenu {
        menu.title = title
        return menu
    }

    // MARK: - Menu building

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let text = FeatureStrings.tailRemote(L10n.shared.language)

        let status: String
        if service?.isRunning == true {
            status = service?.statusTitle.isEmpty == false
                ? (service?.statusTitle ?? text.statusLocal)
                : text.statusLocal
        } else {
            status = text.notRunning
        }
        add(status, subtitle: nil, enabled: false)

        menu.addItem(.separator())

        addAction(text.openSettings) { [weak self] in self?.openSettings() }
        addAction(text.openHub) { [weak self] in self?.service?.openHubWindow() }
        if service?.tailnetConnected == false {
            addAction(text.syncTailnet) { [weak self] in self?.service?.syncTailnet() }
        }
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
        let item = NSMenuItem(title: title, action: #selector(AppDelegate.tailRemoteMenuAction(_:)), keyEquivalent: "")
        item.target = actionTarget
        item.representedObject = TailRemoteMenuAction(run)
        menu.addItem(item)
    }

    // MARK: - Actions

    private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        SettingsRouter.shared.request(FeatureSettingsDestination(.tailRemote), sidebarFeature: .tailRemote)
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }
}

/// A closure carried as an `NSMenuItem.representedObject`, so the menu's
/// target/action can run type-erased per-item handlers. `AppDelegate.tailRemoteMenuAction`
/// runs it, keeping the app delegate as the single action target for the menu.
final class TailRemoteMenuAction: NSObject {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
}
