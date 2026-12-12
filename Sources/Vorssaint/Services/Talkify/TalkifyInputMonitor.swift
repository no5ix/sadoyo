// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// A configurable hold-to-dictate key. Modifier keys are side-specific where
/// macOS exposes device bits, so releasing right Option while left Option is
/// held still ends a right-Option session.
enum TalkifyTriggerKey: String, CaseIterable, Identifiable {
    case fn
    case leftOption
    case rightOption
    case leftCommand
    case rightCommand
    case leftControl
    case rightControl
    case leftShift
    case rightShift
    case f1
    case f2
    case f3
    case f4
    case f5
    case f6
    case f7
    case f8
    case f9
    case f10
    case f11
    case f12

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fn: "Fn"
        case .leftOption: "Left Option"
        case .rightOption: "Right Option"
        case .leftCommand: "Left Command"
        case .rightCommand: "Right Command"
        case .leftControl: "Left Control"
        case .rightControl: "Right Control"
        case .leftShift: "Left Shift"
        case .rightShift: "Right Shift"
        case .f1: "F1"
        case .f2: "F2"
        case .f3: "F3"
        case .f4: "F4"
        case .f5: "F5"
        case .f6: "F6"
        case .f7: "F7"
        case .f8: "F8"
        case .f9: "F9"
        case .f10: "F10"
        case .f11: "F11"
        case .f12: "F12"
        }
    }

    var keyCode: UInt16 {
        switch self {
        case .fn: 63
        case .leftOption: 58
        case .rightOption: 61
        case .leftCommand: 55
        case .rightCommand: 54
        case .leftControl: 59
        case .rightControl: 62
        case .leftShift: 56
        case .rightShift: 60
        case .f1: 122
        case .f2: 120
        case .f3: 99
        case .f4: 118
        case .f5: 96
        case .f6: 97
        case .f7: 98
        case .f8: 100
        case .f9: 101
        case .f10: 109
        case .f11: 103
        case .f12: 111
        }
    }

    var modifier: NSEvent.ModifierFlags? {
        switch self {
        case .fn: .function
        case .leftOption, .rightOption: .option
        case .leftCommand, .rightCommand: .command
        case .leftControl, .rightControl: .control
        case .leftShift, .rightShift: .shift
        case .f1, .f2, .f3, .f4, .f5, .f6, .f7, .f8, .f9, .f10, .f11, .f12: nil
        }
    }

    fileprivate var deviceMasks: (own: UInt64, pair: UInt64)? {
        switch self {
        case .leftCommand: (own: 0x08, pair: 0x18)
        case .rightCommand: (own: 0x10, pair: 0x18)
        case .leftOption: (own: 0x20, pair: 0x60)
        case .rightOption: (own: 0x40, pair: 0x60)
        case .leftControl: (own: 0x01, pair: 0x2001)
        case .rightControl: (own: 0x2000, pair: 0x2001)
        case .leftShift: (own: 0x02, pair: 0x0006)
        case .rightShift: (own: 0x04, pair: 0x0006)
        case .fn, .f1, .f2, .f3, .f4, .f5, .f6, .f7, .f8, .f9, .f10, .f11, .f12: nil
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
    case button6
    case button7
    case button8
    case button9
    case button10
    case button11
    case button12
    case button13
    case button14
    case button15
    case button16
    case button17
    case button18
    case button19
    case button20
    case button21
    case button22
    case button23
    case button24
    case button25
    case button26
    case button27
    case button28
    case button29
    case button30
    case button31
    case button32

    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: "None"
        case .middleClick: "Middle Click"
        case .button4: "Mouse Button 4"
        case .button5: "Mouse Button 5"
        case .button6: "Mouse Button 6"
        case .button7: "Mouse Button 7"
        case .button8: "Mouse Button 8"
        case .button9: "Mouse Button 9"
        case .button10: "Mouse Button 10"
        case .button11: "Mouse Button 11"
        case .button12: "Mouse Button 12"
        case .button13: "Mouse Button 13"
        case .button14: "Mouse Button 14"
        case .button15: "Mouse Button 15"
        case .button16: "Mouse Button 16"
        case .button17: "Mouse Button 17"
        case .button18: "Mouse Button 18"
        case .button19: "Mouse Button 19"
        case .button20: "Mouse Button 20"
        case .button21: "Mouse Button 21"
        case .button22: "Mouse Button 22"
        case .button23: "Mouse Button 23"
        case .button24: "Mouse Button 24"
        case .button25: "Mouse Button 25"
        case .button26: "Mouse Button 26"
        case .button27: "Mouse Button 27"
        case .button28: "Mouse Button 28"
        case .button29: "Mouse Button 29"
        case .button30: "Mouse Button 30"
        case .button31: "Mouse Button 31"
        case .button32: "Mouse Button 32"
        }
    }
    var buttonNumber: Int64? {
        switch self {
        case .none: nil
        case .middleClick: 2
        case .button4: 3
        case .button5: 4
        case .button6: 5
        case .button7: 6
        case .button8: 7
        case .button9: 8
        case .button10: 9
        case .button11: 10
        case .button12: 11
        case .button13: 12
        case .button14: 13
        case .button15: 14
        case .button16: 15
        case .button17: 16
        case .button18: 17
        case .button19: 18
        case .button20: 19
        case .button21: 20
        case .button22: 21
        case .button23: 22
        case .button24: 23
        case .button25: 24
        case .button26: 25
        case .button27: 26
        case .button28: 27
        case .button29: 28
        case .button30: 29
        case .button31: 30
        case .button32: 31
        }
    }
}

struct TalkifyActionShortcut: Identifiable, Equatable, Hashable {
    let keyCode: UInt16
    let modifierRawValue: UInt
    let keyLabel: String

    var id: String { rawValue }
    var rawValue: String { "\(keyCode)|\(modifierRawValue)|\(keyLabel)" }
    var title: String {
        let flags = NSEvent.ModifierFlags(rawValue: modifierRawValue)
        let symbols = [
            flags.contains(.control) ? "⌃" : "",
            flags.contains(.option) ? "⌥" : "",
            flags.contains(.shift) ? "⇧" : "",
            flags.contains(.command) ? "⌘" : ""
        ].joined()
        return symbols.isEmpty ? keyLabel : "\(symbols) \(keyLabel)"
    }
    var requiredModifiers: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: modifierRawValue)
    }

    init(keyCode: UInt16, modifierFlags: NSEvent.ModifierFlags, keyLabel: String) {
        self.keyCode = keyCode
        modifierRawValue = modifierFlags.intersection([.command, .option, .control, .shift]).rawValue
        self.keyLabel = keyLabel
    }

    init?(rawValue: String) {
        let parts = rawValue.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
        if parts.count == 3, let code = UInt16(parts[0]), let flags = UInt(parts[1]) {
            keyCode = code
            modifierRawValue = flags
            keyLabel = String(parts[2])
            return
        }
        let legacy: [String: TalkifyActionShortcut] = [
            "readAloudOptionEscape": .readAloudOptionEscape,
            "readAloudR": .readAloudR,
            "readAloudS": .readAloudS,
            "readAloudD": .readAloudD,
            "translateT": .translateT,
            "translateG": .translateG
        ]
        guard let value = legacy[rawValue] else { return nil }
        self = value
    }

    static let readAloudOptionEscape = TalkifyActionShortcut(keyCode: 53, modifierFlags: .option, keyLabel: "Esc")
    static let readAloudR = TalkifyActionShortcut(keyCode: 15, modifierFlags: [.control, .shift], keyLabel: "R")
    static let readAloudS = TalkifyActionShortcut(keyCode: 1, modifierFlags: [.control, .shift], keyLabel: "S")
    static let readAloudD = TalkifyActionShortcut(keyCode: 2, modifierFlags: [.control, .shift], keyLabel: "D")
    static let translateT = TalkifyActionShortcut(keyCode: 17, modifierFlags: [.control, .shift], keyLabel: "T")
    static let translateG = TalkifyActionShortcut(keyCode: 5, modifierFlags: [.control, .shift], keyLabel: "G")
    static let allCases: [TalkifyActionShortcut] = [
        .readAloudOptionEscape, .readAloudR, .readAloudS, .readAloudD, .translateT, .translateG
    ]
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
    /// Modifier triggers are resolved on key-up so shortcuts never start dictation.
    private var pendingModifierBinding: Binding?
    private var pendingModifierWasInterrupted = false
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
        pendingModifierBinding = nil
        pendingModifierWasInterrupted = false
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
        pendingModifierBinding = nil
        pendingModifierWasInterrupted = false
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
            if let pending = pendingModifierBinding,
               event.keyCode == pending.key.keyCode,
               !pending.key.isDown(event) {
                pendingModifierBinding = nil
                let wasInterrupted = pendingModifierWasInterrupted
                pendingModifierWasInterrupted = false
                if !wasInterrupted {
                    press(pending.slot)
                    release(pending.slot)
                }
                return
            }
            if let pending = pendingModifierBinding, event.keyCode != pending.key.keyCode {
                pendingModifierWasInterrupted = true
            }
            if let activeTrigger,
               let active = activeBinding,
               active.key.modifier != nil,
               event.keyCode == active.key.keyCode,
               !active.key.isDown(event) {
                release(activeTrigger)
                return
            }
            guard activeTrigger == nil else { return }
            if pendingModifierBinding == nil,
               let match = bindings.first(where: {
                   $0.key.modifier != nil
                       && $0.key.keyCode == event.keyCode
                       && $0.key.isDown(event)
               }) {
                pendingModifierBinding = match
                pendingModifierWasInterrupted = false
            }

        case .keyDown:
            // A regular key pressed during the modifier tap makes it a shortcut.
            if pendingModifierBinding != nil {
                pendingModifierWasInterrupted = true
            }
            let relevantModifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if event.keyCode == 53 && relevantModifiers.isEmpty && !event.isARepeat {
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
               relevantModifiers == readAloudKey.requiredModifiers {
                onEvent?(.readAloudPressed)
            }
            if !event.isARepeat, event.keyCode == translateKey.keyCode,
               relevantModifiers == translateKey.requiredModifiers {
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
