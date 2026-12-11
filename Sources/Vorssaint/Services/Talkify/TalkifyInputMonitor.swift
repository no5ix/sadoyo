// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Supported hold-to-dictate triggers. Fn is the default so enabling Talkify
/// does not silently change an existing keyboard shortcut.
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

enum TalkifyActionShortcut: String, CaseIterable, Identifiable {
    case readAloudR
    case readAloudS
    case readAloudD
    case translateT
    case translateG

    var id: String { rawValue }
    var title: String {
        switch self {
        case .readAloudR: "⌃⇧R"
        case .readAloudS: "⌃⇧S"
        case .readAloudD: "⌃⇧D"
        case .translateT: "⌃⇧T"
        case .translateG: "⌃⇧G"
        }
    }
    var keyCode: UInt16 {
        switch self {
        case .readAloudR: 15
        case .readAloudS: 1
        case .readAloudD: 2
        case .translateT: 17
        case .translateG: 5
        }
    }
    var requiredModifiers: NSEvent.ModifierFlags { [.control, .shift] }
}

/// Observes the configured trigger and Escape without installing a competing
/// CGEvent tap or swallowing events. This keeps Talkify separate from SADOYO's
/// mouse/trackpad event-tap owners.
@MainActor
final class TalkifyInputMonitor {
    enum Event {
        case triggerPressed
        case triggerReleased
        case escapePressed
        case readAloudPressed
        case translatePressed
    }

    var onEvent: ((Event) -> Void)?

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var triggerKey: TalkifyTriggerKey = .fn
    private var readAloudKey: TalkifyActionShortcut = .readAloudR
    private var translateKey: TalkifyActionShortcut = .translateT
    private var triggerIsDown = false

    func start(
        triggerKey: TalkifyTriggerKey = .fn,
        readAloudKey: TalkifyActionShortcut = .readAloudR,
        translateKey: TalkifyActionShortcut = .translateT
    ) {
        guard globalMonitor == nil, localMonitor == nil else { return }
        self.triggerKey = triggerKey
        self.readAloudKey = readAloudKey
        self.translateKey = translateKey
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .keyUp]

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            MainActor.assumeIsolated {
                self?.consume(event)
            }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.consume(event)
            return event
        }
    }

    func updateShortcuts(
        triggerKey: TalkifyTriggerKey,
        readAloudKey: TalkifyActionShortcut,
        translateKey: TalkifyActionShortcut
    ) {
        stop()
        start(
            triggerKey: triggerKey,
            readAloudKey: readAloudKey,
            translateKey: translateKey
        )
    }

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        if triggerIsDown {
            triggerIsDown = false
            onEvent?(.triggerReleased)
        }
    }

    private func updateTrigger(_ isDown: Bool) {
        guard isDown != triggerIsDown else { return }
        triggerIsDown = isDown
        onEvent?(isDown ? .triggerPressed : .triggerReleased)
    }

    private func consume(_ event: NSEvent) {
        switch event.type {
        case .flagsChanged:
            guard let modifier = triggerKey.modifier,
                  event.keyCode == triggerKey.keyCode else { return }
            updateTrigger(event.modifierFlags.contains(modifier))
        case .keyDown:
            if event.keyCode == 53 && !event.isARepeat {
                onEvent?(.escapePressed)
            }
            if triggerKey.modifier == nil,
               event.keyCode == triggerKey.keyCode,
               !event.isARepeat {
                updateTrigger(true)
            }
            if !event.isARepeat, event.keyCode == readAloudKey.keyCode,
               event.modifierFlags.intersection(readAloudKey.requiredModifiers) == readAloudKey.requiredModifiers {
                onEvent?(.readAloudPressed)
            }
            if !event.isARepeat, event.keyCode == translateKey.keyCode,
               event.modifierFlags.intersection(translateKey.requiredModifiers) == translateKey.requiredModifiers {
                onEvent?(.translatePressed)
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
