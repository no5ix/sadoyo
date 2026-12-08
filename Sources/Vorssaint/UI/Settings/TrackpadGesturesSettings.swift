// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The page for trackpad gestures: a two-finger Look Up remapping, the master
/// switch for app-owned gestures, and the shortcut each finger-count double tap sends.
///
/// The gestures are on one page because they are read from one place. The
/// system-stream gestures need one event tap on the trackpad's gesture stream;
/// spread across the Mouse page, the feature would need a tap per section and
/// an order between them, which is exactly what makes a gesture fire twice or
/// not at all. The three- and four-finger double taps read the contact stream
/// the app opens once for every consumer (MultitouchContactRelay), for the same
/// reason: two listeners of that private framework would stop each other.
struct TrackpadGesturesSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var service = TrackpadGestureService.shared
    @ObservedObject private var middleClick = MiddleClickService.shared
    @ObservedObject private var contacts = MultitouchContactRelay.shared
    @AppStorage(DefaultsKey.trackpadGesturesEnabled) private var enabled = false
    // Keep the existing preference key so the user's previous gesture choice
    // survives the change from middle-click to Look Up.
    @AppStorage(DefaultsKey.trackpadGesturesMiddleClickEnabled) private var lookUpEnabled = false
    @AppStorage(DefaultsKey.trackpadGesturesCloseWindowEnabled) private var closeWindowEnabled = false
    @AppStorage(DefaultsKey.trackpadGesturesQuitAppEnabled) private var quitAppEnabled = false
    @AppStorage(DefaultsKey.trackpadGesturesThreeFingerDoubleTapEnabled) private var threeFingerDoubleTapEnabled = false
    @AppStorage(DefaultsKey.trackpadGesturesFourFingerDoubleTapEnabled) private var fourFingerDoubleTapEnabled = false

    private var text: TrackpadGestureStrings { FeatureStrings.trackpadGestures(l10n.language) }

    var body: some View {
        Form {
            Section(text.section) {
                Toggle(text.enable, isOn: $enabled)
                    .onChange(of: enabled) { _, value in
                        TrackpadGestureService.shared.syncWithPreferences()
                        if value, !permissions.accessibility {
                            permissions.requestAccessibility()
                        }
                    }
                Text(text.footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if enabled, !permissions.accessibility {
                    Text(text.accessibilityPrompt)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            // The two-finger double tap normally means Smart Zoom. This
            // option remaps it to macOS's standard Look Up keyboard shortcut.
            Section {
                Toggle(text.lookUp, isOn: $lookUpEnabled)
                    .onChange(of: lookUpEnabled) { _, _ in
                        TrackpadGestureService.shared.syncWithPreferences()
                    }
                Text(text.lookUpCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(!enabled)

            // Every app-owned gesture is opt-in. A circle that closes windows
            // and a circle that quits applications are destructive, so neither
            // is enabled until the user explicitly turns it on.
            Section {
                Toggle(text.closeWindow, isOn: $closeWindowEnabled)
                    .onChange(of: closeWindowEnabled) { _, _ in
                        TrackpadGestureService.shared.syncWithPreferences()
                    }

                Toggle(text.quitApp, isOn: $quitAppEnabled)
                    .onChange(of: quitAppEnabled) { _, _ in
                        TrackpadGestureService.shared.syncWithPreferences()
                    }
            }
            .disabled(!enabled)

            // The finger-count double taps live on the same page for the same
            // reason as the rest, and their shortcut is only ever typed by the
            // gesture: nothing is registered as a hot key, so a recorded ⌘W
            // stays the frontmost application's own Close.
            Section {
                Toggle(text.threeFingerDoubleTap, isOn: $threeFingerDoubleTapEnabled)
                    .onChange(of: threeFingerDoubleTapEnabled) { _, _ in
                        TrackpadGestureService.shared.syncWithPreferences()
                    }
                Text(text.threeFingerDoubleTapCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if threeFingerDoubleTapEnabled {
                    TrackpadGestureShortcutRow(storageKey: DefaultsKey.trackpadGesturesThreeFingerDoubleTapShortcut,
                                               label: text.shortcutLabel,
                                               unsetTitle: text.shortcutUnset,
                                               caption: text.shortcutCaption,
                                               isEnabled: enabled)
                    if middleClick.tapYieldedFingers.contains(3) {
                        Text(text.singleTapYields)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                Toggle(text.fourFingerDoubleTap, isOn: $fourFingerDoubleTapEnabled)
                    .onChange(of: fourFingerDoubleTapEnabled) { _, _ in
                        TrackpadGestureService.shared.syncWithPreferences()
                    }
                Text(text.fourFingerDoubleTapCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if fourFingerDoubleTapEnabled {
                    TrackpadGestureShortcutRow(storageKey: DefaultsKey.trackpadGesturesFourFingerDoubleTapShortcut,
                                               label: text.shortcutLabel,
                                               unsetTitle: text.shortcutUnset,
                                               caption: text.shortcutCaption,
                                               isEnabled: enabled)
                    if middleClick.tapYieldedFingers.contains(4) {
                        Text(text.singleTapYields)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                // The contacts, not the gesture stream, are what these two
                // gestures read, so a machine with no touch device has to be
                // told the gestures cannot see the pad.
                if enabled, (threeFingerDoubleTapEnabled || fourFingerDoubleTapEnabled),
                   contacts.touchDeviceMissing {
                    Text(text.noTouchDevice)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            .disabled(!enabled)
        }
        .formStyle(.grouped)
        .accessibilityElement(children: .contain)
    }
}

/// One double tap's shortcut: a recorder, a clear button, and the sentence
/// that says what the keys do.
///
/// The combination is stored as a plain preference, not as a global shortcut
/// role, and recorded with `requiresModifier: false`: the gesture types it and
/// nothing is registered, so a bare key is a legitimate thing to type on a
/// double tap. The service reads the same key when the gesture fires.
struct TrackpadGestureShortcutRow: View {
    @ObservedObject private var l10n = L10n.shared
    private let label: String
    private let unsetTitle: String
    private let caption: String
    private let isEnabled: Bool
    @AppStorage private var rawValue: String
    @State private var errorText: String?
    @State private var isRecording = false

    init(storageKey: String,
         label: String,
         unsetTitle: String,
         caption: String,
         isEnabled: Bool) {
        self.label = label
        self.unsetTitle = unsetTitle
        self.caption = caption
        self.isEnabled = isEnabled
        _rawValue = AppStorage(wrappedValue: "", storageKey)
    }

    private var shortcut: GlobalShortcut? {
        GlobalShortcut(storageValue: rawValue, requiringModifier: false)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Text(label)
                Spacer()
                ShortcutRecorderButton(shortcut: shortcut ?? GlobalShortcut.keepAwakeDefault,
                                       isEnabled: isEnabled,
                                       waitingTitle: l10n.s.shortcutPressKeys,
                                       requiresModifier: false,
                                       emptyTitle: shortcut == nil ? unsetTitle : nil,
                                       clearAction: clear,
                                       notCapturedAction: { errorText = l10n.s.shortcutNotCaptured },
                                       recordingChanged: { recording in
                                           isRecording = recording
                                           if recording { errorText = nil }
                                       },
                                       invalidAction: { errorText = l10n.s.shortcutInvalid },
                                       captureAction: { rawValue = $0.storageValue })
                    .frame(width: 108)
                    .disabled(!isEnabled)
                Button(action: clear) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .disabled(!isEnabled || shortcut == nil)
            }
            if let errorText {
                Text(errorText)
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else if isRecording {
                Text(ShortcutRecordingCaption.text(l10n.s, canClear: true))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func clear() {
        rawValue = ""
        errorText = nil
    }
}
