// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Builds Thaw's dropdown, the menu Sadoyo nests under the app's own menu bar
/// item as "Thaw Window Manager" when the feature is on. It is not a status
/// item of its own: `presentContextMenu` in `AppDelegate` asks this controller
/// for a submenu and shows it inside Sadoyo's existing menu.
///
/// The submenu is rebuilt every time it opens, so its checkmark and status
/// lines reflect the live `ThawService` state. The master toggle writes
/// `DefaultsKey.thawEnabled` and runs `ThawService.syncWithPreferences()`, the
/// single start/stop decision the settings page shares. The dropdown states
/// that the window-management engine is not enabled in this build: Thaw's
/// snapping, tiling and Space switching do not run here, and the menu says so
/// instead of offering controls that would do nothing.
@MainActor
final class ThawMenuBarController: NSObject, NSMenuDelegate {
    private weak var service: ThawService?
    /// The action target for every item. It is the app delegate, the same
    /// target the app's own menu items use in this transient menu host, so the
    /// items fire exactly like the app's own items. The controller owns the
    /// per-item closures; AppDelegate just runs the carried `ThawMenuAction`.
    private weak var actionTarget: AppDelegate?
    private let menu = NSMenu()

    init(service: ThawService, app: AppDelegate) {
        self.service = service
        self.actionTarget = app
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
    }

    /// The submenu for the app menu's "Thaw Window Manager" item. The delegate
    /// rebuilds its contents on open, so the returned menu is always current.
    func makeSubmenu(title: String) -> NSMenu {
        menu.title = title
        return menu
    }

    // MARK: - Menu building

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let text = FeatureStrings.thaw(L10n.shared.language)

        // Header: what the switch does, and the engine's real state.
        add(text.title, subtitle: text.menuMasterCaption, enabled: false)
        add(text.menuEngineNotice, enabled: false)
        menu.addItem(.separator())

        addToggle(text.toggleName, subtitle: text.menuMasterCaption,
                  key: DefaultsKey.thawEnabled, def: false)
        addSubmenu(text.menuPermissionsHeading) { sub in
            let p = Permissions.shared
            self.addPermission(sub, text.accessibilityPermission, granted: p.accessibility) {
                p.requestAccessibility()
            }
            self.addPermission(sub, text.screenRecordingPermission, granted: p.screenRecording) {
                p.requestScreenRecording()
            }
            sub.addItem(.separator())
            self.add(text.menuOpenPrivacy, action: {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security")!)
            })
        }
        menu.addItem(.separator())

        add(text.menuSettings, keyEquivalent: ",") { self.openSettings() }
        add(text.menuQuit, keyEquivalent: "q") { NSApp.terminate(nil) }
    }

    // MARK: - Item builders

    private func add(_ title: String, subtitle: String? = nil, keyEquivalent: String = "",
                     enabled: Bool = true, action: (() -> Void)? = nil) {
        let item = NSMenuItem(title: title, action: action == nil ? nil : #selector(AppDelegate.thawMenuAction(_:)),
                              keyEquivalent: keyEquivalent)
        if let subtitle, #available(macOS 14.4, *) { item.subtitle = subtitle }
        item.isEnabled = enabled
        item.target = actionTarget
        if let action { item.representedObject = ThawMenuAction(action) }
        menu.addItem(item)
    }

    private func addToggle(_ title: String, subtitle: String? = nil,
                           key: String, def: Bool) {
        let item = NSMenuItem(title: title, action: #selector(AppDelegate.thawMenuAction(_:)), keyEquivalent: "")
        if let subtitle, #available(macOS 14.4, *) { item.subtitle = subtitle }
        item.target = actionTarget
        item.state = UserDefaults.standard.object(forKey: key) as? Bool ?? def ? .on : .off
        item.representedObject = ThawMenuAction { [weak self] in
            let d = UserDefaults.standard
            let on = !(d.object(forKey: key) as? Bool ?? def)
            d.set(on, forKey: key)
            // The one decision the settings page shares: start the spine, or
            // tear it down.
            self?.service?.syncWithPreferences()
            self?.refresh()
        }
        menu.addItem(item)
    }

    private func addSubmenu(_ title: String, subtitle: String? = nil,
                            _ fill: (NSMenu) -> Void) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        if let subtitle, #available(macOS 14.4, *) { item.subtitle = subtitle }
        item.isEnabled = true
        let sub = NSMenu(title: title)
        sub.autoenablesItems = false
        fill(sub)
        item.submenu = sub
        menu.addItem(item)
    }

    private func addPermission(_ sub: NSMenu, _ title: String, granted: Bool,
                               request: @escaping () -> Void) {
        let item = NSMenuItem(title: title, action: #selector(AppDelegate.thawMenuAction(_:)), keyEquivalent: "")
        item.target = actionTarget
        item.state = granted ? .on : .off
        item.representedObject = ThawMenuAction { request() }
        sub.addItem(item)
    }

    private func refresh() {
        // Redraw the menu on the next turn of the run loop, after the switch
        // write lands, so a reopened menu shows the new state.
        DispatchQueue.main.async { [menu] in menu.update() }
    }

    // MARK: - Actions

    /// Thaw has no window of its own in this build, so "Thaw's configuration"
    /// is its Settings page: open it with Thaw's sidebar row selected.
    private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        SettingsRouter.shared.request(FeatureSettingsDestination(.thaw), sidebarFeature: .thaw)
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }
}

/// A closure carried as an `NSMenuItem.representedObject`, so the menu's
/// target/action can run type-erased per-item handlers. `AppDelegate.thawMenuAction`
/// runs it, keeping the app delegate as the single action target for the menu.
final class ThawMenuAction: NSObject {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
}
