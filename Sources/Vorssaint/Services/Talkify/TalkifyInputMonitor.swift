// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Supported hold-to-dictate triggers. Fn remains the default to avoid changing
/// existing keyboard behavior when Talkify is first enabled.
enum TalkifyTriggerKey: String, CaseIterable, Identifiable {
    case fn
    case rightOption
    case rightCommand
    case f6
    case f7

    var id: String { rawValue }
    var title: String {
        switch self {
        case .fn: "Fn"
        case .rightOption: "Right Option"
        case .rightCommand: "Right Command"
        case .f6: "F6"
        case .f7: "F7"
        }
    }
    var keyCode: UInt16 {
        switch self {
        case .fn: 63
        case .rightOption: 61
        case .rightCommand: 54
        case .f6: 97
        case .f7: 98
        }
    }
    var modifier: NSEvent.ModifierFlags? {
        switch self {
        case .fn: .function
        case .rightOption: .option
        case .rightCommand: .command
        case .f6, .f7: nil
        }
    }
}

/// Observes the Fn modifier and Escape without installing a competing CGEvent
/// tap or swallowing events. This keeps Talkify's default hold-to-dictate
/// gesture separate from SADOYO's mouse/trackpad event-tap owners.
@MainActor
final class TalkifyInputMonitor {
    enum Event {
        case triggerPressed
        case triggerReleased
        case escapePressed
    }

    var onEvent: ((Event) -> Void)?

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var triggerKey: TalkifyTriggerKey = .fn\n    private var triggerIsDown = false

    func start() {
        guard globalMonitor == nil, localMonitor == nil else { return }
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            // AppKit delivers global-monitor callbacks on the main thread.
            MainActor.assumeIsolated {
                self?.consume(event)
            }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.consume(event)
            return event
        }
    }

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        if functionKeyIsDown {
            functionKeyIsDown = false
            onEvent?(.triggerReleased)
        }
    }

    func updateTriggerKey(_ key: TalkifyTriggerKey) {\n        stop()\n        start(triggerKey: key)\n    }\n\n    private func updateTrigger(_ isDown: Bool) {\n        guard isDown != triggerIsDown else { return }\n        triggerIsDown = isDown\n        onEvent?(isDown ? .triggerPressed : .triggerReleased)\n    }\n\n    private func consume(_ event: NSEvent) {
        switch event.type {
        case .flagsChanged:
            guard triggerKey.modifier != nil, event.keyCode == triggerKey.keyCode else { return }
            updateTrigger(event.modifierFlags.contains(triggerKey.modifier!))
        case .keyDown:
            // Escape is observed, never swallowed. Outside an active dictation
            // session the reducer ignores it, so other apps retain normal input.
            if event.keyCode == 53 && !event.isARepeat {
                onEvent?(.escapePressed)
            }
            if triggerKey.modifier == nil, event.keyCode == triggerKey.keyCode, !event.isARepeat {
                updateTrigger(true)
            }
        case .keyUp:
            if triggerKey.modifier == nil, event.keyCode == triggerKey.keyCode {
                updateTrigger(false)
            }
        default:
            break
        }
    }
}
