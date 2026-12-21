// SPDX-License-Identifier: GPL-3.0-or-later

import AppCore
import AppKit
import Config
import ServiceManagement
import SwiftUI

struct GeneralPane: View {
    @Environment(AppModel.self) private var model
    /// While a slider is dragged; written to the config when it is let go, not on every step.
    @ViewState private var precision: Double?
    @ViewState private var corner: Double?

    var body: some View {
        Form {
            Section {
                Toggle(isOn: setting(\.enabled)) {
                    Text("Gestures on")
                    Text("Pause every gesture at once. The menu bar icon has the same switch.")
                }
                Toggle("Launch at login", isOn: launchAtLogin)
                if let login = model.loginItem {
                    if let error = login.error {
                        Text("Couldn’t change launch at login: \(error)").foregroundStyle(.red)
                    }
                    if login.status == .requiresApproval {
                        LabeledContent {
                            Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                        } label: {
                            Text("Requires approval in System Settings › General › Login Items.").foregroundStyle(.orange)
                        }
                    }
                }
                // Sadoyo: "Show menu bar icon" is removed: Sadoyo owns the menu
                // bar, and OpenGestures' own status item is excluded here.
            }
            Section("Feel") {
                LabeledContent {
                    Slider(value: .init(get: { precision ?? 1 - model.config.settings.sensitivity }, set: { precision = $0 }), in: 0...1) {
                        Text("Sensitivity")
                    } minimumValueLabel: { Text("Easy") } maximumValueLabel: { Text("Precise") } onEditingChanged: { editing in
                        guard !editing, let p = precision else { return }
                        model.update { $0.settings.sensitivity = 1 - p }
                        precision = nil
                    }
                    .labelsHidden()
                    .frame(maxWidth: 260)
                } label: {
                    Text("Sensitivity")
                    Text("Easy reacts to small movements; Precise needs deliberate ones.")
                }
                LabeledContent {
                    Slider(value: .init(get: { corner ?? model.config.settings.cornerSize }, set: { corner = $0 }),
                           in: Settings.cornerSizes) {
                        Text("Corner size")
                    } minimumValueLabel: { Text("Small") } maximumValueLabel: { Text("Large") } onEditingChanged: { editing in
                        guard !editing, let c = corner else { return }
                        model.update { $0.settings.cornerSize = c }
                        corner = nil
                    }
                    .labelsHidden()
                    .frame(maxWidth: 260)
                } label: {
                    Text("Corner size")
                    Text("How far into the trackpad a corner tap or corner force click reaches.")
                }
                Toggle(isOn: setting(\.showFeedback)) {
                    Text("Show what ran")
                    Text("A small label near the pointer names the action, then fades.")
                }
            }
            Section("Behavior") {
                Toggle(isOn: setting(\.blockAppResponses)) {
                    Text("Keep apps from reacting to gestures")
                    Text("While a gesture of three or more fingers is on the trackpad, apps don’t also scroll or go back a page.")
                }
                Toggle(isOn: setting(\.ignoreTapsWhileTyping)) {
                    Text("Ignore taps while typing")
                    Text("Taps right after a key press are skipped, so a resting hand doesn’t trigger them.")
                }
                Toggle(isOn: setting(\.alwaysShowDetails)) {
                    Text("Always show details in the gesture editor")
                    Text("Every gesture opens with all its settings, not just the sentence.")
                }
            }
            // Sadoyo: the Updates section is removed: Sadoyo owns app updates,
            // and the OpenGestures updater is excluded from the vendored build.
            Section {
                LabeledContent {
                    HStack {
                        // Sadoyo: the standalone app's AppDelegate is excluded;
                        // the embedded bridge wires these through the model.
                        Button("Reveal") { model.onRevealConfig?() }
                        Button("Open") { model.onOpenConfig?() }
                    }
                } label: {
                    Text("Config file")
                    Text((model.store.url.path as NSString).abbreviatingWithTildeInPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            } header: {
                Text("Your gestures")
            } footer: {
                Text("All your gestures and settings are saved in this file. To use the same gestures on another Mac, copy it there, or keep it in a synced folder and link to it from here.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .disabled(!model.canEdit)
        .navigationTitle("General")
        .task { model.refreshLoginItem() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.refreshLoginItem() }
    }

    /// Shows the real login item state, not just the setting.
    private var launchAtLogin: Binding<Bool> {
        .init(get: { model.loginItem.map { $0.status != .notRegistered } ?? model.config.settings.launchAtLogin },
              set: { model.setLaunchAtLogin($0) })
    }

    private func setting(_ key: WritableKeyPath<Config.Settings, Bool>) -> Binding<Bool> {
        .init(get: { model.config.settings[keyPath: key] }, set: { value in model.update { $0.settings[keyPath: key] = value } })
    }
}




/// Live Accessibility status; polls once a second while on screen as a backup to the change notification.
struct AccessibilityStatus: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let granted = model.accessibilityGranted
        Group {
            if granted {
                Label("On", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Label("Off", systemImage: "exclamationmark.circle.fill").foregroundStyle(.orange)
            }
        }
        .labelStyle(.titleAndIcon)
        .fixedSize()
        .animation(Design.stateChange, value: granted)
        .task {
            while !Task.isCancelled {
                model.refreshAccessibility()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

struct PermissionsPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let granted = model.accessibilityGranted
        Form {
            Section {
                HStack(alignment: .top, spacing: Design.spacing * 1.5) {
                    Image(systemName: "accessibility")
                        .font(.title)
                        .foregroundStyle(.tint)
                        .frame(width: 32)
                    VStack(alignment: .leading, spacing: Design.spacing / 2) {
                        Text("Accessibility").font(.headline)
                        Text("Lets OpenGestures arrange and switch windows, and press the keys and clicks your gestures ask for.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: Design.spacing)
                    AccessibilityStatus()
                }
                .padding(.vertical, Design.spacing / 2)
                if !granted {
                    HStack {
                        Spacer()
                        Button("Open Accessibility Settings…", action: System.requestAccessibility)
                            .buttonStyle(.borderedProminent)
                    }
                }
            } footer: {
                // Sadoyo: the "Show How to Fix It" regrant flow (an AppDelegate
                // window) is excluded; the same fix is described in Sadoyo's
                // permission guide.
                Text("Switch is on, but gestures do nothing? Remove Sadoyo from the Accessibility list and add it again.")
                    .foregroundStyle(.secondary)
                    .font(.callout)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Permissions")
    }
}

struct AboutPane: View {
    var body: some View {
        VStack(spacing: Design.spacing) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: Design.aboutIcon, height: Design.aboutIcon)
            Text("OpenGestures").font(.title2).bold()
            Text("Version \(System.version) · Free software under GPL-3.0-or-later").foregroundStyle(.secondary)
            Link("github.com/01wil/OpenGestures", destination: System.repository)
            // Sadoyo: the onboarding window (an AppDelegate flow) is excluded;
            // Sadoyo owns first-run experiences.
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("About")
    }
}
