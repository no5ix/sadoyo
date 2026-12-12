// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Records a custom key + modifier chord while the Settings window is active.
/// The local monitor is installed only for the short recording interval.
struct TalkifyShortcutRecorder: View {
    @Binding var shortcut: TalkifyActionShortcut
    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        Button(isRecording ? "Press a shortcut…" : shortcut.title) {
            if isRecording { stopRecording() } else { startRecording() }
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(isRecording ? "Press a key and modifier combination" : "Record shortcut, current value \(shortcut.title)")
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        stopRecording()
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard isRecording, !event.isARepeat else { return event }
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            guard !modifiers.isEmpty else { return nil }
            let label = Self.keyName(event)
            shortcut = TalkifyActionShortcut(keyCode: event.keyCode, modifierFlags: modifiers, keyLabel: label)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
    }

    private static func keyName(_ event: NSEvent) -> String {
        let special: [UInt16: String] = [
            53: "Esc", 49: "Space", 36: "Return", 48: "Tab", 51: "Delete",
            117: "Forward Delete", 123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
            98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12"
        ]
        if let value = special[event.keyCode] { return value }
        if let characters = event.charactersIgnoringModifiers, !characters.isEmpty {
            return characters.uppercased()
        }
        return "Key \(event.keyCode)"
    }
}
