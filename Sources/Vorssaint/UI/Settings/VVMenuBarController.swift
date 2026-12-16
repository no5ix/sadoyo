// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Builds VV's dropdown, the menu Sadoyo nests under the app's own menu bar
/// item as "VV Remote Control" when the feature is on. It is not a status item
/// of its own: `presentContextMenu` in `AppDelegate` asks this controller for
/// a submenu and shows it inside Sadoyo's existing menu.
///
/// The submenu is rebuilt every time it opens, so every checkmark and status
/// line reflects the live `VVService` state (running, port in use, paired
/// count) and the stored `HostConfig` knobs. A control writes its `DefaultsKey`
/// and hands the whole config to `VVService.applyConfigChange()`, the host's
/// single live path; the toggles that move a door (Direct Wireless, remote
/// access) rebind in place, exactly as the settings page drives them.
@MainActor
final class VVMenuBarController: NSObject, NSMenuDelegate {
    private weak var service: VVService?
    /// The action target for every item. It is the app delegate, the same
    /// target the app's own menu items use in this transient menu host, so the
    /// items fire exactly like the "Activate for…" submenu. The controller owns
    /// the per-item closures; AppDelegate just runs the carried `VVMenuAction`.
    private weak var actionTarget: AppDelegate?
    private let menu = NSMenu()

    init(service: VVService, app: AppDelegate) {
        self.service = service
        self.actionTarget = app
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
    }

    /// The submenu for the app menu's "VV Remote Control" item. The delegate
    /// rebuilds its contents on open, so the returned menu is always current.
    func makeSubmenu(title: String) -> NSMenu {
        menu.title = title
        return menu
    }

    // MARK: - Menu building

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let text = FeatureStrings.vv(L10n.shared.language)
        let d = UserDefaults.standard

        // Header: what to do next and how this Mac is named on the network.
        add(text.menuWaitingTitle,
            subtitle: String(format: text.menuWaitingCaption, addressName),
            enabled: false)
        if portInUse {
            add(text.menuRemoteCantStart,
                subtitle: String(format: text.menuPortInUseShort, d.integer(forKey: DefaultsKey.vvRemotePort)),
                enabled: false)
        }
        menu.addItem(.separator())

        addToggle(text.virtualDisplayLabel, subtitle: text.streamVirtualCaption,
                  key: DefaultsKey.vvVirtualDisplay, def: true)
        addToggle(text.vdHeading, subtitle: text.menuVirtualDesktopCaption,
                  key: DefaultsKey.vvVirtualDesktop, def: false)
        addSubmenu(text.frameRateLabel) { sub in
            self.addCheck(sub, text.opt60fps, value: 60, key: DefaultsKey.vvMaxFPS)
            self.addCheck(sub, text.opt120fps, value: 120, key: DefaultsKey.vvMaxFPS)
        }
        addSubmenu(text.qualityLabel, subtitle: text.menuQualityCaption) { sub in
            self.addCheck(sub, text.qLow, value: 4, key: DefaultsKey.vvBitrateMbps)
            self.addCheck(sub, text.qEfficient, value: 8, key: DefaultsKey.vvBitrateMbps)
            self.addCheck(sub, text.qBalanced, value: 15, key: DefaultsKey.vvBitrateMbps)
            self.addCheck(sub, text.qHigh, value: 25, key: DefaultsKey.vvBitrateMbps)
            self.addCheck(sub, text.qPro, value: 40, key: DefaultsKey.vvBitrateMbps)
            self.addCheck(sub, text.qUltra, value: 80, key: DefaultsKey.vvBitrateMbps)
            self.addCheck(sub, text.qExtreme, value: 150, key: DefaultsKey.vvBitrateMbps)
        }
        addSubmenu(text.resolutionLabel) { sub in
            self.addCheck(sub, text.optStandard, value: 1, key: DefaultsKey.vvCaptureScale)
            self.addCheck(sub, text.optRetina, value: 2, key: DefaultsKey.vvCaptureScale)
        }
        addToggle(text.menuSendAudio, subtitle: text.audioCaption,
                  key: DefaultsKey.vvSendAudio, def: true)
        menu.addItem(.separator())

        addToggle(text.directWirelessLabel, subtitle: text.menuDirectWirelessCaption,
                  key: DefaultsKey.vvDirectWireless, def: false)
        addToggle(text.remoteAccessLabel,
                  subtitle: portInUse ? String(format: text.menuPortInUseShort, d.integer(forKey: DefaultsKey.vvRemotePort)) : text.remoteAccessCaption,
                  key: DefaultsKey.vvRemoteAccess, def: false)
        addToggle(text.menuLaunchAtLogin, key: nil, def: LaunchAtLogin.isEnabled) { [weak self] on in
            LaunchAtLogin.setEnabled(on) { _, _ in self?.refresh() }
        }
        addSubmenu(text.permissionsHeading) { sub in
            let p = Permissions.shared
            self.addPermission(sub, text.screenPermission, granted: p.screenRecording) { p.requestScreenRecording() }
            self.addPermission(sub, text.accessibilityPermission, granted: p.accessibility) { p.requestAccessibility() }
            self.addPermission(sub, text.microphonePermission, granted: p.microphone == .granted) {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
            }
            sub.addItem(.separator())
            self.add(text.menuOpenPrivacy, action: {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security")!)
            })
        }
        menu.addItem(.separator())

        add(text.menuPair, action: { [weak self] in self?.openPairing() })
        add(text.menuShowLog, action: { self.showLog() })
        add(text.menuSettings, keyEquivalent: ",") { self.openSettings() }
        add(text.menuQuit, keyEquivalent: "q") { NSApp.terminate(nil) }
    }

    // MARK: - Item builders

    private func add(_ title: String, subtitle: String? = nil, keyEquivalent: String = "",
                     enabled: Bool = true, action: (() -> Void)? = nil) {
        let item = NSMenuItem(title: title, action: action == nil ? nil : #selector(AppDelegate.vvMenuAction(_:)),
                              keyEquivalent: keyEquivalent)
        if let subtitle, #available(macOS 14.4, *) { item.subtitle = subtitle }
        item.isEnabled = enabled
        item.target = actionTarget
        if let action { item.representedObject = VVMenuAction(action) }
        menu.addItem(item)
    }

    private func addToggle(_ title: String, subtitle: String? = nil,
                           key: String, def: Bool) {
        let item = NSMenuItem(title: title, action: #selector(AppDelegate.vvMenuAction(_:)), keyEquivalent: "")
        if let subtitle, #available(macOS 14.4, *) { item.subtitle = subtitle }
        item.target = actionTarget
        item.state = UserDefaults.standard.object(forKey: key) as? Bool ?? def ? .on : .off
        item.representedObject = VVMenuAction { [weak self] in
            let d = UserDefaults.standard
            let on = !(d.object(forKey: key) as? Bool ?? def)
            d.set(on, forKey: key)
            self?.service?.applyConfigChange()
            self?.refresh()
        }
        menu.addItem(item)
    }

    private func addToggle(_ title: String, key: String?, def: Bool, set: @escaping (Bool) -> Void) {
        let item = NSMenuItem(title: title, action: #selector(AppDelegate.vvMenuAction(_:)), keyEquivalent: "")
        item.target = actionTarget
        item.state = def ? .on : .off
        item.representedObject = VVMenuAction { set(!def) }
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

    private func addCheck(_ sub: NSMenu, _ title: String, value: Int, key: String) {
        let item = NSMenuItem(title: title, action: #selector(AppDelegate.vvMenuAction(_:)), keyEquivalent: "")
        item.target = actionTarget
        item.state = UserDefaults.standard.integer(forKey: key) == value ? .on : .off
        item.representedObject = VVMenuAction { [weak self] in
            UserDefaults.standard.set(value, forKey: key)
            self?.service?.applyConfigChange()
            self?.refresh()
        }
        sub.addItem(item)
    }

    private func addPermission(_ sub: NSMenu, _ title: String, granted: Bool,
                               request: @escaping () -> Void) {
        let item = NSMenuItem(title: title, action: #selector(AppDelegate.vvMenuAction(_:)), keyEquivalent: "")
        item.target = actionTarget
        item.state = granted ? .on : .off
        item.representedObject = VVMenuAction { request() }
        sub.addItem(item)
    }

    private func refresh() {
        // Redraw the menu on the next turn of the run loop, after the config
        // write lands, so a reopened menu shows the new state.
        DispatchQueue.main.async { [menu] in menu.update() }
    }

    // MARK: - Actions

    private func openPairing() {
        // Sadoyo shows the pairing code on the VV settings page (published
        // through the host's pairing offer), not as a floating window, so open
        // that page and make sure a code exists (start the host if it is off).
        NSApp.activate(ignoringOtherApps: true)
        service?.requestPairing()
        SettingsRouter.shared.request(FeatureSettingsDestination(.vv), sidebarFeature: .vv)
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }

    private func showLog() {
        let console = URL(fileURLWithPath: "/System/Applications/Utilities/Console.app")
        NSWorkspace.shared.open(console)
    }

    private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        SettingsRouter.shared.request(FeatureSettingsDestination(.vv), sidebarFeature: .vv)
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }

    // MARK: - Live state

    private var addressName: String {
        service?.hostStatus?.snapshot.remote?.addressName
            ?? Host.current().localizedName ?? ""
    }

    private var portInUse: Bool {
        guard let listener = service?.hostStatus?.snapshot.remote?.listener else { return false }
        return String(reflecting: listener).contains("portInUse")
    }
}

/// A closure carried as an `NSMenuItem.representedObject`, so the menu's
/// target/action can run type-erased per-item handlers. `AppDelegate.vvMenuAction`
/// runs it, keeping the app delegate as the single action target for the menu.
final class VVMenuAction: NSObject {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
}
