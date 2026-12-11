// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// A configurable hold-to-dictate key. Modifier keys are side-specific where
/// macOS exposes device bits, so releasing right Option while left Option is
/// held still ends a right-Option session.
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

    fileprivate var deviceMasks: (own: UInt64, pair: UInt64)? {
        switch self {
        case .rightCommand: (own: 0x10, pair: 0x18)
        case .rightOption: (own: 0x40, pair: 0x60)
        case .fn, .f6, .f7: nil
        }
    }

    fileprivate func isDown(_ event: NSEvent) -> Bool {
        guard let modifier else { return false }
        if let masks = deviceMasks, let flags = event.cgEvent?.flags.rawValue,
           flags & masks.pair != 0 {
            return flags & masks.own != 0
        }
        return event.modifierFlags.contains(modifier)
    }
}

enum TalkifyMouseTrigger: String, CaseIterable, Identifiable {
    case none
    case middleClick
    case button4
    case button5

    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: "None"
        case .middleClick: "Middle Click"
        case .button4: "Mouse Button 4"
        case .button5: "Mouse Button 5"
        }
    }
    var buttonNumber: Int64? {
        switch self {
        case .none: nil
        case .middleClick: 2
        case .button4: 3
        case .button5: 4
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

@MainActor
final class TalkifyInputMonitor {
    enum TriggerSlot: Equatable {
        case primary
        case secondary
        case translate
    }

    enum Event {
        case triggerPressed(TriggerSlot)
        case triggerReleased(TriggerSlot)
        case escapePressed
        case readAloudPressed
        case translatePressed
    }

    private struct Binding {
        let slot: TriggerSlot
        let key: TalkifyTriggerKey
    }

    var onEvent: ((Event) -> Void)?

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var bindings: [Binding] = []
    private var activeTrigger: TriggerSlot?
    private var activeBinding: Binding?
    private var activeMouseButton: Int64?
    private var mouseTrigger: TalkifyMouseTrigger = .none
    private var readAloudKey: TalkifyActionShortcut = .readAloudR
    private var translateKey: TalkifyActionShortcut = .translateT

    func start(
        triggerKey: TalkifyTriggerKey = .fn,
        secondaryTriggerKey: TalkifyTriggerKey? = nil,
        translateTriggerKey: TalkifyTriggerKey? = nil,
        mouseTrigger: TalkifyMouseTrigger = .none,
        readAloudKey: TalkifyActionShortcut = .readAloudR,
        translateKey: TalkifyActionShortcut = .translateT
    ) {
        guard TalkifyRuntime.canEnable else { return }
        configureBindings(
            triggerKey: triggerKey,
            secondaryTriggerKey: secondaryTriggerKey,
            translateTriggerKey: translateTriggerKey
        )
        guard globalMonitor == nil, localMonitor == nil else { return }
        self.mouseTrigger = mouseTrigger
        self.readAloudKey = readAloudKey
        self.translateKey = translateKey
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .keyUp]

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            MainActor.assumeIsolated { self?.consume(event) }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.consume(event)
            return event
        }
    }

    func updateShortcuts(
        triggerKey: TalkifyTriggerKey,
        secondaryTriggerKey: TalkifyTriggerKey?,
        translateTriggerKey: TalkifyTriggerKey?,
        mouseTrigger: TalkifyMouseTrigger,
        readAloudKey: TalkifyActionShortcut,
        translateKey: TalkifyActionShortcut
    ) {
        configureBindings(
            triggerKey: triggerKey,
            secondaryTriggerKey: secondaryTriggerKey,
            translateTriggerKey: translateTriggerKey
        )
        self.mouseTrigger = mouseTrigger
        self.readAloudKey = readAloudKey
        self.translateKey = translateKey
    }

    private func configureBindings(
        triggerKey: TalkifyTriggerKey,
        secondaryTriggerKey: TalkifyTriggerKey?,
        translateTriggerKey: TalkifyTriggerKey?
    ) {
        var configured = [Binding(slot: .primary, key: triggerKey)]
        if let secondaryTriggerKey {
            configured.append(Binding(slot: .secondary, key: secondaryTriggerKey))
        }
        if let translateTriggerKey {
            configured.append(Binding(slot: .translate, key: translateTriggerKey))
        }
        var seen = Set<TalkifyTriggerKey>()
        bindings = configured.filter { seen.insert($0.key).inserted }
    }

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        if let activeTrigger {
            self.activeTrigger = nil
            activeBinding = nil
            activeMouseButton = nil
            onEvent?(.triggerReleased(activeTrigger))
        }
        bindings = []
    }

    private func press(_ slot: TriggerSlot) {
        guard activeTrigger == nil else { return }
        activeTrigger = slot
        activeBinding = binding(for: slot)
        onEvent?(.triggerPressed(slot))
    }

    private func release(_ slot: TriggerSlot) {
        guard activeTrigger == slot else { return }
        activeTrigger = nil
        activeBinding = nil
        onEvent?(.triggerReleased(slot))
    }

    /// Called only by MouseButtonShortcutService's existing event tap.
    /// Returning true means the selected button's entire press/release pair
    /// belongs to Talkify and must not reach the application underneath.
    func handleMouseButton(_ button: Int64, isDown: Bool) -> Bool {
        if isDown {
            guard mouseTrigger.buttonNumber == button, activeTrigger == nil else { return false }
            press(.primary)
            activeBinding = nil
            activeMouseButton = button
            return true
        }
        guard activeMouseButton == button else { return false }
        activeMouseButton = nil
        release(.primary)
        return true
    }

    private func binding(for slot: TriggerSlot) -> Binding? {
        bindings.first { $0.slot == slot }
    }

    private func consume(_ event: NSEvent) {
        switch event.type {
        case .flagsChanged:
            if let activeTrigger,
               let active = activeBinding,
               active.key.modifier != nil,
               event.keyCode == active.key.keyCode,
               !active.key.isDown(event) {
                release(activeTrigger)
                return
            }
            guard activeTrigger == nil else { return }
            if let match = bindings.first(where: {
                $0.key.modifier != nil
                    && $0.key.keyCode == event.keyCode
                    && $0.key.isDown(event)
            }) {
                press(match.slot)
            }

        case .keyDown:
            if event.keyCode == 53 && !event.isARepeat {
                onEvent?(.escapePressed)
            }
            if activeTrigger == nil,
               let match = bindings.first(where: {
                   $0.key.modifier == nil && $0.key.keyCode == event.keyCode
               }),
               !event.isARepeat {
                press(match.slot)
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
            if let activeTrigger,
               let active = activeBinding,
               active.key.modifier == nil,
               active.key.keyCode == event.keyCode {
                release(activeTrigger)
            }

        default:
            break
        }
    }
}
