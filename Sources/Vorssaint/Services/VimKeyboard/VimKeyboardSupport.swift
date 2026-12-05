// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// The rules behind the Vim-like global keyboard: the flat hotkey table, the
/// HID modifier remap, and the escape hatch.
///
/// This is not a modal Vim. The original has no modes, no yank, no paste, no
/// undo and no key buffer: it is a set of global hotkeys that turn Caps Lock
/// (remapped to Control) into a movement and editing layer, plus one HID
/// remap that rotates the left-hand modifiers. Everything here is a pure
/// function of (modifier flags, key code), so the whole table is testable
/// without an event tap.
enum VimKeyboardSupport {
    /// One step of a timed macro: a keystroke and how long to wait before it.
    struct MacroStep: Equatable {
        let keyCode: CGKeyCode
        let modifiers: CGEventFlags
        let delayBefore: TimeInterval
    }

    /// What a binding does when it fires.
    enum Action: Equatable {
        /// Send one keystroke: a key with its own modifier set, as the
        /// original's `fn_cb_task` did.
        case keyStroke(CGKeyCode, CGEventFlags)
        /// Type a literal character, as `fn_cb_char` did for the symbol keys.
        case type(String)
        /// A timed sequence of keystrokes, for the two macros (Ctrl+T and the
        /// Ctrl+X select-and-delete). Each step may carry a delay before it.
        case macro([MacroStep])
        /// Clear the HID remap: the escape hatch. Not a keystroke.
        case clearRemap
    }

    /// One hotkey: the exact modifier set and key that trigger it, and what it
    /// does. Matching is exact, as `hs.hotkey` matches: holding an extra
    /// modifier does not fire the binding.
    struct Binding: Equatable {
        let modifiers: CGEventFlags
        let keyCode: CGKeyCode
        let action: Action
    }

    // MARK: - The remap

    /// The HID modifier remap the original registers: Caps Lock becomes
    /// Control, and the left Command, Shift and Option rotate one place. The
    /// rotations are a cycle, so the left-hand modifiers keep being reachable
    /// after the swap (the physical left Option now sends Command).
    ///
    /// Usage page 0x07 (keyboard), with the HID modifier usages OR'd into the
    /// high word: 0xE0 left Control, 0xE1 left Shift, 0xE2 left Option,
    /// 0xE3 left Command, 0x39 Caps Lock.
    static let remapPairs: [(source: UInt64, destination: UInt64)] = [
        (0x700000039, 0x7000000E0),  // caps lock -> left control
        (0x7000000E3, 0x7000000E1),  // left command -> left shift
        (0x7000000E1, 0x7000000E2),  // left shift -> left option
        (0x7000000E2, 0x7000000E3),  // left option -> left command
    ]

    /// The escape hatch: Control Option Command Shift U clears the remap, even
    /// after the feature is switched off, exactly as the original's hotkey did.
    static let escapeHatchModifiers: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand, .maskShift]
    static let escapeHatchKeyCode = CGKeyCode(kVK_ANSI_U)

    // MARK: - The table

    /// The 49 bindings, in the original's order: the control commands first,
    /// then the symbol keys. The trigger is always Control (Caps Lock after the
    /// remap), with or without Shift.
    static let bindings: [Binding] = {
        // Shorthands for the trigger and the sent modifiers.
        func ctrl(_ key: CGKeyCode) -> Binding {
            Binding(modifiers: .maskControl, keyCode: key, action: .keyStroke(key, []))
        }
        return [
            // MARK: Screenshots
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_Q),
                    action: .keyStroke(CGKeyCode(kVK_ANSI_4), [.maskControl, .maskCommand, .maskAlternate])),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_Q),
                    action: .keyStroke(CGKeyCode(kVK_ANSI_4), [.maskCommand, .maskShift])),

            // MARK: Editing and navigation commands
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_G),
                    action: .keyStroke(CGKeyCode(kVK_ANSI_Z), [.maskCommand, .maskShift])),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_B),
                    action: .keyStroke(CGKeyCode(kVK_ANSI_Slash), [.maskCommand])),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_R),
                    action: .keyStroke(CGKeyCode(kVK_Return), [])),
            // Ctrl+T: start of line, then Tab.
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_T),
                    action: .macro([MacroStep(keyCode: CGKeyCode(kVK_ANSI_A), modifiers: .maskControl, delayBefore: 0),
                                    MacroStep(keyCode: CGKeyCode(kVK_Tab), modifiers: [], delayBefore: 0)])),
            // Ctrl+X: select all, select all again, extend down a line, delete.
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_X),
                    action: .macro([MacroStep(keyCode: CGKeyCode(kVK_ANSI_A), modifiers: .maskControl, delayBefore: 0),
                                    MacroStep(keyCode: CGKeyCode(kVK_ANSI_A), modifiers: .maskControl, delayBefore: 0.06),
                                    MacroStep(keyCode: CGKeyCode(kVK_DownArrow), modifiers: .maskShift, delayBefore: 0.06),
                                    MacroStep(keyCode: CGKeyCode(kVK_Delete), modifiers: [], delayBefore: 0.06)])),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_W),
                    action: .keyStroke(CGKeyCode(kVK_UpArrow), [])),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_W),
                    action: .keyStroke(CGKeyCode(kVK_DownArrow), [])),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_F),
                    action: .keyStroke(CGKeyCode(kVK_DownArrow), [.maskCommand, .maskShift])),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_F),
                    action: .keyStroke(CGKeyCode(kVK_UpArrow), [.maskCommand, .maskShift])),
            // Word deletion: Option+Delete back, Command+Delete to line start.
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_N),
                    action: .keyStroke(CGKeyCode(kVK_Delete), [.maskAlternate])),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_N),
                    action: .keyStroke(CGKeyCode(kVK_Delete), [.maskCommand])),
            // Forward word deletion.
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_M),
                    action: .keyStroke(CGKeyCode(kVK_ForwardDelete), [.maskAlternate])),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_M),
                    action: .keyStroke(CGKeyCode(kVK_ForwardDelete), [.maskCommand])),
            // Caret movement, plain and with Shift.
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_H),
                    action: .keyStroke(CGKeyCode(kVK_LeftArrow), [])),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_H),
                    action: .keyStroke(CGKeyCode(kVK_LeftArrow), [.maskShift])),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_J),
                    action: .keyStroke(CGKeyCode(kVK_DownArrow), [])),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_J),
                    action: .keyStroke(CGKeyCode(kVK_DownArrow), [.maskShift])),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_K),
                    action: .keyStroke(CGKeyCode(kVK_UpArrow), [])),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_K),
                    action: .keyStroke(CGKeyCode(kVK_UpArrow), [.maskShift])),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_L),
                    action: .keyStroke(CGKeyCode(kVK_RightArrow), [])),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_L),
                    action: .keyStroke(CGKeyCode(kVK_RightArrow), [.maskShift])),
            // Word motion, plain and with Shift.
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_I),
                    action: .keyStroke(CGKeyCode(kVK_LeftArrow), [.maskAlternate])),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_I),
                    action: .keyStroke(CGKeyCode(kVK_LeftArrow), [.maskAlternate, .maskShift])),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_O),
                    action: .keyStroke(CGKeyCode(kVK_RightArrow), [.maskAlternate])),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_O),
                    action: .keyStroke(CGKeyCode(kVK_RightArrow), [.maskAlternate, .maskShift])),
            // Line start / end (emacs style).
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_Comma),
                    action: .keyStroke(CGKeyCode(kVK_ANSI_A), [.maskControl])),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_Comma),
                    action: .keyStroke(CGKeyCode(kVK_ANSI_A), [.maskControl, .maskShift])),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_Period),
                    action: .keyStroke(CGKeyCode(kVK_ANSI_E), [.maskControl])),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_Period),
                    action: .keyStroke(CGKeyCode(kVK_ANSI_E), [.maskControl, .maskShift])),
            // Forward / backward delete.
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_D),
                    action: .keyStroke(CGKeyCode(kVK_ForwardDelete), [])),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_D),
                    action: .keyStroke(CGKeyCode(kVK_Delete), [])),

            // MARK: Symbol keys (typed literally)
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_P), action: .type("&")),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_P), action: .type("^")),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_U), action: .type("+")),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_U), action: .type("=")),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_Y), action: .type("*")),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_Y), action: .type("%")),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_Semicolon), action: .type("-")),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_Semicolon), action: .type("_")),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_Quote), action: .type("!")),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_Quote), action: .type("~")),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_9), action: .type("[")),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_9), action: .type("{")),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_0), action: .type("]")),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_0), action: .type("}")),
            Binding(modifiers: .maskControl, keyCode: CGKeyCode(kVK_ANSI_Slash), action: .type("\\")),
            Binding(modifiers: [.maskControl, .maskShift], keyCode: CGKeyCode(kVK_ANSI_Slash), action: .type("|")),
        ]
    }()

    // MARK: - Matching

    /// The modifier bits the table and the escape hatch ever compare, so a
    /// numeric keypad or mouse button bit riding on the event does not hide a
    /// match.
    static let relevantFlags: CGEventFlags = [.maskControl, .maskShift, .maskAlternate, .maskCommand]

    /// The binding for an exact (modifier flags, key code) pair, or nil. The
    /// escape hatch is its own binding so the service can tell "clear the
    /// remap" from "type a character".
    static func binding(matching flags: CGEventFlags, keyCode: CGKeyCode) -> Binding? {
        let masked = flags.intersection(relevantFlags)
        if masked == escapeHatchModifiers.intersection(relevantFlags), keyCode == escapeHatchKeyCode {
            return Binding(modifiers: masked, keyCode: keyCode, action: .clearRemap)
        }
        return bindings.first { $0.keyCode == keyCode && $0.modifiers == masked }
    }

    /// Whether this pair is the escape hatch.
    static func isEscapeHatch(flags: CGEventFlags, keyCode: CGKeyCode) -> Bool {
        flags.intersection(relevantFlags) == escapeHatchModifiers.intersection(relevantFlags)
            && keyCode == escapeHatchKeyCode
    }

    // MARK: - The HID mapping, parsed and written

    /// One `UserKeyMapping` entry: a source usage and the destination it is
    /// rewritten to.
    struct MappingPair: Equatable {
        let source: UInt64
        let destination: UInt64
    }

    /// Parses a `hidutil --get UserKeyMapping` reply into pairs. The reply is
    /// JSON, or the bare string `null` when nothing is mapped.
    static func parseMappings(_ output: String) -> [MappingPair] {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any],
              let array = root["UserKeyMapping"] as? [[String: Any]]
        else { return [] }
        return array.compactMap { entry in
            guard let source = (entry["HIDKeyboardModifierMappingSrc"] as? NSNumber)?.uint64Value,
                  let destination = (entry["HIDKeyboardModifierMappingDst"] as? NSNumber)?.uint64Value
            else { return nil }
            return MappingPair(source: source, destination: destination)
        }
    }

    /// Builds the `--set` argument. The usages are written as plain decimal
    /// integers, which is what hidutil accepts.
    static func mappingArgument(_ pairs: [MappingPair]) -> String {
        let entries = pairs.map { pair in
            "{\"HIDKeyboardModifierMappingSrc\":\(pair.source),\"HIDKeyboardModifierMappingDst\":\(pair.destination)}"
        }
        return "{\"UserKeyMapping\":[\(entries.joined(separator: ","))]}"
    }
}
