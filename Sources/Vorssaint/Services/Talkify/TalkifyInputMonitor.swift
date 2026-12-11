// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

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
    private var functionKeyIsDown = false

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

    private func consume(_ event: NSEvent) {
        switch event.type {
        case .flagsChanged:
            let isDown = event.modifierFlags.contains(.function)
            guard isDown != functionKeyIsDown else { return }
            functionKeyIsDown = isDown
            onEvent?(isDown ? .triggerPressed : .triggerReleased)
        case .keyDown:
            // Escape is observed, never swallowed. Outside an active dictation
            // session the reducer ignores it, so other apps retain normal input.
            if event.keyCode == 53 && !event.isARepeat {
                onEvent?(.escapePressed)
            }
        default:
            break
        }
    }
}
