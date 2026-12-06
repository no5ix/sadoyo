// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The page for the selection toolbar: the master switch, the switches for the
/// groups of buttons, the provider table, the request timeout, and the
/// replace-mode switch.
///
/// The providers are on this page because the toolbar is the only thing that
/// asks them. A provider is a name, a server address, a model, a key, an
/// on/off switch and a timeout, and a test button that sends one request to
/// exactly that combination. The key is typed here, at runtime, into the row it
/// belongs to: the footer of the table says where it is kept and where it is
/// never written, and the page shows the outcome of a test in the words of
/// `SelectionToolbarSupport.failureReason(_:)`, which quotes no part of a
/// request.
struct SelectionToolbarSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var service = SelectionToolbarService.shared

    @AppStorage(DefaultsKey.selectionToolbarEnabled) private var enabled = false
    @AppStorage(DefaultsKey.selectionToolbarCutEnabled) private var cutEnabled = true
    @AppStorage(DefaultsKey.selectionToolbarOpenLinkEnabled) private var openLinkEnabled = true
    @AppStorage(DefaultsKey.selectionToolbarAIMenuEnabled) private var aiMenuEnabled = true
    @AppStorage(DefaultsKey.selectionToolbarCustomAIEnabled) private var customAIEnabled = true
    @AppStorage(DefaultsKey.selectionToolbarWebSearchEnabled) private var webSearchEnabled = true
    @AppStorage(DefaultsKey.selectionToolbarReplaceModeEnabled) private var replaceModeEnabled = false
    @AppStorage(DefaultsKey.selectionToolbarProviders) private var savedProviders = ""
    @AppStorage(DefaultsKey.selectionToolbarWebFallbackEnabled) private var webFallbackEnabled = true
    @AppStorage(DefaultsKey.selectionToolbarWebFallbackURL)
    private var webFallbackURL = SelectionToolbarSupport.defaultWebFallbackURL
    @AppStorage(DefaultsKey.selectionToolbarProviderTimeoutSeconds)
    private var defaultTimeout = SelectionToolbarSupport.defaultTimeoutSeconds

    private var text: SelectionToolbarStrings { FeatureStrings.selectionToolbar(l10n.language) }
    private var providers: [SelectionToolbarSupport.Provider] {
        SelectionToolbarSupport.providers(json: savedProviders)
    }

    var body: some View {
        Form {
            Section {
                Toggle(text.enable, isOn: $enabled)
                    .onChange(of: enabled) { _, value in
                        SelectionToolbarService.shared.syncWithPreferences()
                        if value, !permissions.accessibility {
                            permissions.requestAccessibility()
                        }
                    }
                Text(text.footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(text.dragThresholdFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(text.panelFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                status
            }

            Section(text.actionsTitle) {
                Toggle(text.cut, isOn: $cutEnabled)
                    .onChange(of: cutEnabled) { _, _ in
                        SelectionToolbarService.shared.syncWithPreferences()
                    }
                Toggle(text.openLink, isOn: $openLinkEnabled)
                    .onChange(of: openLinkEnabled) { _, _ in
                        SelectionToolbarService.shared.syncWithPreferences()
                    }
                Toggle(text.aiMenu, isOn: $aiMenuEnabled)
                    .onChange(of: aiMenuEnabled) { _, _ in
                        SelectionToolbarService.shared.syncWithPreferences()
                    }
                Toggle(text.customAIMenu, isOn: $customAIEnabled)
                    .onChange(of: customAIEnabled) { _, _ in
                        SelectionToolbarService.shared.syncWithPreferences()
                    }
                    .disabled(!aiMenuEnabled)
                Toggle(text.webSearchMenu, isOn: $webSearchEnabled)
                    .onChange(of: webSearchEnabled) { _, _ in
                        SelectionToolbarService.shared.syncWithPreferences()
                    }
                Text(text.modelFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(text.privacyFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(!enabled)

            providersSection

            // The rule for a provider that is missing or failing: the prompt
            // goes to a chat page in the user's own browser. Only an address
            // is stored here. The page's own sign-in, and any key for it, are
            // the browser's business and never this app's.
            Section(text.webFallbackTitle) {
                Toggle(text.webFallbackEnable, isOn: $webFallbackEnabled)
                HStack {
                    TextField(text.webFallbackURLTitle, text: $webFallbackURL)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 320)
                        .disabled(!webFallbackEnabled)
                    Button("Doubao") {
                        webFallbackURL = SelectionToolbarSupport.defaultWebFallbackURL
                    }
                    .disabled(!webFallbackEnabled)
                    Button("ChatGPT") {
                        webFallbackURL = SelectionToolbarSupport.chatGPTWebFallbackURL
                    }
                    .disabled(!webFallbackEnabled)
                }
                Text(text.webFallbackFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(!enabled)

            Section {
                Toggle(text.replaceModeEnable, isOn: $replaceModeEnabled)
                    .onChange(of: replaceModeEnabled) { _, _ in
                        SelectionToolbarService.shared.syncWithPreferences()
                    }
                Text(text.replaceModeFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(text.secureInputFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(!enabled)
        }
        .formStyle(.grouped)
        .accessibilityElement(children: .contain)
        .onAppear {
            SelectionToolbarService.shared.syncWithPreferences()
        }
        .onDisappear {
            // A test is a request. Leaving the page ends it.
            SelectionToolbarService.shared.cancelTest()
        }
    }

    // MARK: - State lines

    @ViewBuilder
    private var status: some View {
        if enabled, !permissions.accessibility {
            VStack(alignment: .leading, spacing: 6) {
                Text(text.accessibility)
                    .font(.caption)
                    .foregroundStyle(.orange)
                Button(text.openAccessibility) {
                    permissions.requestAccessibility()
                }
            }
        } else if enabled, service.isRunning {
            Text(text.runningFooter)
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if enabled {
            Text(text.accessibility)
                .font(.caption)
                .foregroundStyle(.orange)
        } else {
            Text(text.offFooter)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        if service.refusal != .none {
            Text(service.refusal == .secureInput ? text.secureInputFooter : text.panelFooter)
                .font(.caption)
                .foregroundStyle(.orange)
        }
        if !service.captureNote.isEmpty {
            Text(service.captureNote)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Providers

    @ViewBuilder
    private var providersSection: some View {
        Section(text.providersTitle) {
            if providers.isEmpty {
                Text(text.noSelectionText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(providers) { provider in
                providerRow(provider)
            }
            HStack {
                Button(text.addProvider) { addProvider() }
                    .disabled(providers.count >= SelectionToolbarSupport.maxProviders)
                Spacer(minLength: 8)
            }
            Text(text.providerKeyFooter)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(text.timeoutFooter)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .disabled(!enabled)
    }

    @ViewBuilder
    private func providerRow(_ provider: SelectionToolbarSupport.Provider) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Toggle(text.providerEnable, isOn: bool(\SelectionToolbarSupport.Provider.enabled, provider))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .accessibilityLabel(text.providerEnable + ": " + provider.name)
                TextField(text.providerName, text: string(\SelectionToolbarSupport.Provider.name, provider))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 160)
                    .accessibilityLabel(text.providerName)
                Spacer(minLength: 4)
                Button(text.removeProvider) { remove(provider) }
                    .buttonStyle(.borderless)
                    .help(text.removeProvider)
                    .accessibilityLabel(text.removeProvider)
            }
            TextField(text.providerEndpoint, text: string(\SelectionToolbarSupport.Provider.endpoint, provider))
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(text.providerEndpoint)
            HStack(spacing: 8) {
                TextField(text.modelTitle, text: string(\SelectionToolbarSupport.Provider.model, provider))
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel(text.providerModel)
                SecureField(text.providerAPIKey, text: string(\SelectionToolbarSupport.Provider.key, provider))
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel(text.providerAPIKey)
                Stepper(value: int(\SelectionToolbarSupport.Provider.timeoutSeconds, provider),
                        in: SelectionToolbarSupport.minTimeoutSeconds...SelectionToolbarSupport.maxTimeoutSeconds,
                        step: 5) {
                    Text("\(text.providerTimeout): \(provider.timeoutSeconds)s")
                        .font(.caption)
                }
                .accessibilityLabel(text.timeoutTitle)
            }
            HStack(spacing: 8) {
                Button(text.testProvider) {
                    SelectionToolbarService.shared.test(provider: provider)
                }
                .disabled(!provider.enabled)
                testLine(provider)
                Spacer(minLength: 4)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func testLine(_ provider: SelectionToolbarSupport.Provider) -> some View {
        switch service.testState[provider.id] {
        case .running:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(text.testRunning).font(.caption).foregroundStyle(.secondary)
            }
        case .succeeded(let answer):
            Text(text.testSucceeded + " " + answer)
                .font(.caption)
                .lineLimit(2)
                .foregroundStyle(.secondary)
        case .failed(let reason):
            Text(text.testFailed + " " + reason)
                .font(.caption)
                .foregroundStyle(.orange)
                .lineLimit(2)
        case nil:
            EmptyView()
        }
    }

    // MARK: - Editing

    /// One field of one row. The key path is the field, so typing in the
    /// address box changes the address and nothing else: a row is written
    /// through `SelectionToolbarSupport.sanitized(provider:)`, which trims,
    /// clamps each field to its own limit and bounds the timeout. An address
    /// that is not http(s) is kept as typed and refused when a request is
    /// built from it, because a half-typed address is a thing people type, and
    /// deleting it under their fingers is not.
    private func string(_ keyPath: WritableKeyPath<SelectionToolbarSupport.Provider, String>,
                        _ provider: SelectionToolbarSupport.Provider) -> Binding<String> {
        Binding<String>(
            get: { provider[keyPath: keyPath] },
            set: { value in update(provider) { row in row[keyPath: keyPath] = value } }
        )
    }

    private func int(_ keyPath: WritableKeyPath<SelectionToolbarSupport.Provider, Int>,
                     _ provider: SelectionToolbarSupport.Provider) -> Binding<Int> {
        Binding<Int>(
            get: { provider[keyPath: keyPath] },
            set: { value in update(provider) { row in row[keyPath: keyPath] = value } }
        )
    }

    private func bool(_ keyPath: WritableKeyPath<SelectionToolbarSupport.Provider, Bool>,
                      _ provider: SelectionToolbarSupport.Provider) -> Binding<Bool> {
        Binding<Bool>(
            get: { provider[keyPath: keyPath] },
            set: { value in update(provider) { row in row[keyPath: keyPath] = value } }
        )
    }

    /// Writes one row back through the stored list and re-bounds every field.
    private func update(_ provider: SelectionToolbarSupport.Provider,
                        _ change: (inout SelectionToolbarSupport.Provider) -> Void) {
        var rows = providers
        guard let index = rows.firstIndex(where: { $0.id == provider.id }) else { return }
        change(&rows[index])
        rows[index] = SelectionToolbarSupport.sanitized(provider: rows[index])
        savedProviders = SelectionToolbarSupport.json(providers: rows)
        SelectionToolbarService.shared.syncWithPreferences()
    }

    private func remove(_ provider: SelectionToolbarSupport.Provider) {
        SelectionToolbarService.shared.clearTest(provider.id)
        savedProviders = SelectionToolbarSupport.json(providers: providers.filter { $0.id != provider.id })
        SelectionToolbarService.shared.syncWithPreferences()
    }

    private func addProvider() {
        var rows = providers
        guard rows.count < SelectionToolbarSupport.maxProviders else { return }
        let timeout = SelectionToolbarSupport.clampedTimeout(defaultTimeout)
        let fresh = SelectionToolbarSupport.Provider(id: UUID(),
                                                     name: "Provider \(rows.count + 1)",
                                                     endpoint: SelectionToolbarSupport.defaultEndpoint,
                                                     model: SelectionToolbarSupport.defaultModel,
                                                     key: "",
                                                     enabled: false,
                                                     timeoutSeconds: timeout)
        rows.append(SelectionToolbarSupport.sanitized(provider: fresh))
        savedProviders = SelectionToolbarSupport.json(providers: rows)
        SelectionToolbarService.shared.syncWithPreferences()
    }
}
