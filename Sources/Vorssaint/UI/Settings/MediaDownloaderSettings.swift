// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The Media Downloader settings page: the switch that arms the ported
/// download window inside Sadoyo, the global show-window shortcut, the two
/// in-window shortcuts (recorder ported from the standalone app), the
/// download folder, the local history and the yt-dlp / ffmpeg status.
struct MediaDownloaderSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = MediaDownloaderService.shared

    @AppStorage(DefaultsKey.mediaDownloaderEnabled) private var enabled = false
    @AppStorage(DefaultsKey.mediaDownloaderShowShortcut) private var showShortcutRaw =
        GlobalShortcut.mediaDownloaderDefault.storageValue

    @State private var dependencies = MediaDownloaderDependencies.check()
    @State private var folderPath = MediaDownloaderPreferences().downloadFolder.path
    @State private var copyShortcut = MediaDownloaderPreferences().windowShortcut(for: .copy)
    @State private var trimShortcut = MediaDownloaderPreferences().windowShortcut(for: .openTrim)
    @State private var recordingShow = false
    @State private var showShortcutError: String?

    var body: some View {
        Form {
            masterSection
            if enabled {
                toolsSection
                shortcutSection
                folderSection
            }
        }
        .formStyle(.grouped)
        .navigationTitle(text.title)
        .onAppear(perform: refresh)
    }

    private var text: MediaDownloaderFeatureStrings {
        FeatureStrings.mediaDownloader(l10n.language)
    }

    private var showShortcut: GlobalShortcut {
        GlobalShortcut(storageValue: showShortcutRaw) ?? .mediaDownloaderDefault
    }

    private func refresh() {
        dependencies = MediaDownloaderDependencies.check()
        folderPath = MediaDownloaderPreferences().downloadFolder.path
        copyShortcut = MediaDownloaderPreferences().windowShortcut(for: .copy)
        trimShortcut = MediaDownloaderPreferences().windowShortcut(for: .openTrim)
    }

    // MARK: - Master switch

    @ViewBuilder private var masterSection: some View {
        Section(text.title) {
            Toggle(text.toggleName, isOn: $enabled)
                .onChange(of: enabled) { _, _ in
                    MediaDownloaderService.shared.syncWithPreferences()
                }
            Text(text.caption).font(.caption).foregroundStyle(.secondary)
            statusLine
            Button(text.openWindow) {
                MediaDownloaderService.shared.showWindow()
            }
            .disabled(!enabled)
        }
    }

    @ViewBuilder private var statusLine: some View {
        if enabled, service.isRunning {
            Label(text.runningNow, systemImage: "arrow.down.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else if enabled {
            Label(text.notRunning, systemImage: "pause.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - yt-dlp / ffmpeg

    @ViewBuilder private var toolsSection: some View {
        Section(text.toolsHeading) {
            if dependencies.isSatisfied {
                Label(text.toolsReady, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Label(
                    text.toolsMissingFormat.replacingOccurrences(
                        of: "%@", with: dependencies.missingTools.joined(separator: ", ")),
                    systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                HStack(spacing: 8) {
                    Button(text.copyInstallPrompt) {
                        MediaDownloaderService.shared.copyInstallPrompt()
                    }
                    Button(text.recheck) {
                        MediaDownloaderService.shared.checkDependenciesAgain()
                        refresh()
                    }
                }
            }
        }
    }

    // MARK: - Shortcuts

    @ViewBuilder private var shortcutSection: some View {
        Section {
            HStack(spacing: 8) {
                Text(text.showWindowLabel)
                Spacer()
                ShortcutRecorderButton(
                    shortcut: showShortcut,
                    isEnabled: enabled,
                    waitingTitle: l10n.s.shortcutPressKeys,
                    notCapturedAction: { showShortcutError = l10n.s.shortcutNotCaptured },
                    recordingChanged: { recording in
                        recordingShow = recording
                        if recording {
                            showShortcutError = nil
                        }
                    },
                    invalidAction: { showShortcutError = l10n.s.shortcutInvalid },
                    captureAction: saveShowShortcut
                )
                .frame(width: 108)
                .disabled(!enabled)
                Button(l10n.s.shortcutReset) {
                    let fallback = GlobalShortcut.mediaDownloaderDefault
                    showShortcutRaw = fallback.storageValue
                    showShortcutError = nil
                    // Write through the preferences setter so the live
                    // registration re-arms on the default immediately.
                    var prefs = MediaDownloaderPreferences()
                    prefs.setShowShortcut(fallback)
                }
                .disabled(!enabled || showShortcut == .mediaDownloaderDefault)
            }
            if let showShortcutError {
                Text(showShortcutError)
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else if recordingShow {
                Text(ShortcutRecordingCaption.text(l10n.s, canClear: false))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(text.shortcutHeading)
        }
        Section(text.windowShortcutsHeading) {
            HStack(spacing: 8) {
                Text(text.copyShortcutLabel)
                Spacer()
                MediaDownloaderShortcutRecorder(shortcut: copyShortcut) { shortcut in
                    MediaDownloaderPreferences().setWindowShortcut(shortcut, for: .copy)
                    copyShortcut = shortcut
                }
                .frame(width: 120, height: 24)
            }
            HStack(spacing: 8) {
                Text(text.trimShortcutLabel)
                Spacer()
                MediaDownloaderShortcutRecorder(shortcut: trimShortcut) { shortcut in
                    MediaDownloaderPreferences().setWindowShortcut(shortcut, for: .openTrim)
                    trimShortcut = shortcut
                }
                .frame(width: 120, height: 24)
            }
        }
    }

    private func saveShowShortcut(_ shortcut: GlobalShortcut) {
        showShortcutRaw = shortcut.storageValue
        // The setter posts the change notification the live registration
        // listens for, so the new combination is armed on the spot.
        var prefs = MediaDownloaderPreferences()
        prefs.setShowShortcut(shortcut)
    }

    // MARK: - Folder and history

    @ViewBuilder private var folderSection: some View {
        Section(text.folderHeading) {
            Text(folderPath)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(2)
            HStack(spacing: 8) {
                Button(text.chooseFolder) {
                    MediaDownloaderService.shared.chooseDownloadFolder()
                    folderPath = MediaDownloaderPreferences().downloadFolder.path
                }
                Button(text.clearHistory, role: .destructive) {
                    MediaDownloaderService.shared.clearHistory()
                }
            }
        }
    }
}

/// The in-window shortcut field, ported from the standalone MediaDownloader
/// app's settings card: click, press a combination, Escape cancels.
struct MediaDownloaderShortcutRecorder: NSViewRepresentable {
    let shortcut: MediaDownloaderKeyShortcut
    let onRecord: (MediaDownloaderKeyShortcut) -> Void

    func makeNSView(context: Context) -> Recorder {
        Recorder(shortcut: shortcut, onRecord: onRecord)
    }

    func updateNSView(_ nsView: Recorder, context: Context) {
        nsView.apply(shortcut: shortcut)
    }

    final class Recorder: NSButton {
        private var shortcut: MediaDownloaderKeyShortcut
        private let onRecord: (MediaDownloaderKeyShortcut) -> Void
        private var isRecordingShortcut = false
        private var keyMonitor: Any?
        private let shortcutLabel = NSTextField(labelWithString: "")
        private let closeImageView = NSImageView()

        private enum Style {
            static let fill = NSColor(calibratedWhite: 1, alpha: 0.22)
            static let border = NSColor(calibratedWhite: 1, alpha: 0.16)
        }

        init(shortcut: MediaDownloaderKeyShortcut,
             onRecord: @escaping (MediaDownloaderKeyShortcut) -> Void) {
            self.shortcut = shortcut
            self.onRecord = onRecord
            super.init(frame: .zero)
            title = ""
            attributedTitle = NSAttributedString(string: "")
            isBordered = false
            wantsLayer = true
            layer?.cornerRadius = 7
            layer?.masksToBounds = true
            focusRingType = .none
            setButtonType(.momentaryPushIn)
            target = self
            action = #selector(startRecording)
            setupContent()
            updateAppearance()
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        deinit {
            removeKeyMonitor()
        }

        override var acceptsFirstResponder: Bool {
            true
        }

        func apply(shortcut: MediaDownloaderKeyShortcut) {
            self.shortcut = shortcut
            updateAppearance()
        }

        private func setupContent() {
            shortcutLabel.alignment = .center
            shortcutLabel.translatesAutoresizingMaskIntoConstraints = false
            shortcutLabel.isEditable = false
            shortcutLabel.isSelectable = false
            shortcutLabel.backgroundColor = .clear

            let symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 12.5, weight: .regular)
            closeImageView.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?
                .withSymbolConfiguration(symbolConfiguration)
            closeImageView.contentTintColor = NSColor.labelColor.withAlphaComponent(0.82)
            closeImageView.imageScaling = .scaleProportionallyDown
            closeImageView.translatesAutoresizingMaskIntoConstraints = false

            addSubview(shortcutLabel)
            addSubview(closeImageView)

            NSLayoutConstraint.activate([
                shortcutLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
                shortcutLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
                shortcutLabel.widthAnchor.constraint(equalToConstant: 74),

                closeImageView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
                closeImageView.centerYAnchor.constraint(equalTo: centerYAnchor),
                closeImageView.widthAnchor.constraint(equalToConstant: 12),
                closeImageView.heightAnchor.constraint(equalToConstant: 12)
            ])
        }

        @objc private func startRecording() {
            isRecordingShortcut = true
            updateAppearance()
            window?.makeFirstResponder(self)
            installKeyMonitor()
        }

        override func keyDown(with event: NSEvent) {
            guard isRecordingShortcut else {
                super.keyDown(with: event)
                return
            }

            capture(event)
        }

        private func capture(_ event: NSEvent) {
            if event.keyCode == 53 {
                stopRecording()
                return
            }

            guard !Self.modifierOnlyKeyCodes.contains(event.keyCode) else {
                return
            }

            let recorded = MediaDownloaderKeyShortcut(keyCode: event.keyCode, modifiers: event.modifierFlags)
            stopRecording()
            onRecord(recorded)
        }

        private func updateAppearance() {
            let recordingText = L10n.shared.s.shortcutPressKeys
            let text = isRecordingShortcut ? recordingText : shortcut.displayText
            let font = NSFont.systemFont(ofSize: isRecordingShortcut ? 12 : 13, weight: .regular)
            let color = isRecordingShortcut
                ? NSColor.controlAccentColor
                : NSColor.labelColor.withAlphaComponent(0.88)
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center

            shortcutLabel.attributedStringValue = NSAttributedString(
                string: text,
                attributes: [
                    .font: font,
                    .foregroundColor: color,
                    .paragraphStyle: paragraph
                ]
            )
            closeImageView.isHidden = isRecordingShortcut
            layer?.backgroundColor = (isRecordingShortcut
                ? NSColor.controlAccentColor.withAlphaComponent(0.14)
                : Style.fill
            ).cgColor
            layer?.borderColor = (isRecordingShortcut
                ? NSColor.controlAccentColor.withAlphaComponent(0.48)
                : Style.border
            ).cgColor
            layer?.borderWidth = 1
        }

        private func stopRecording() {
            isRecordingShortcut = false
            removeKeyMonitor()
            updateAppearance()
        }

        private func installKeyMonitor() {
            removeKeyMonitor()
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, isRecordingShortcut else {
                    return event
                }

                capture(event)
                return nil
            }
        }

        private func removeKeyMonitor() {
            if let keyMonitor {
                NSEvent.removeMonitor(keyMonitor)
                self.keyMonitor = nil
            }
        }

        private static let modifierOnlyKeyCodes: Set<UInt16> = [
            54, 55, 56, 57, 58, 59, 60, 61, 62
        ]
    }
}
