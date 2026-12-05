// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// The rules behind the Vim-like global keyboard: the hotkey table, the exact
/// matching, the escape hatch, and the HID remap's parse and serialize. Each is
/// a decision a user feels as a wrong key or a stuck modifier, so each is pinned
/// here rather than left to a manual re-press of forty-nine bindings.
enum VimKeyboardTests {
    static func run(_ suite: TestSuite) {
        testTableShape(suite)
        testMatching(suite)
        testEscapeHatch(suite)
        testRemapPairs(suite)
        testMappingSerialization(suite)
    }

    // MARK: - The table

    private static func testTableShape(_ suite: TestSuite) {
        // The original registered 49 bindings: 33 control commands plus 16
        // symbol pairs. A binding lost or duplicated in the port is a key that
        // silently stops working or fires the wrong thing.
        suite.expect(VimKeyboardSupport.bindings.count == 49,
                     "the table carries all 49 bindings, found \(VimKeyboardSupport.bindings.count)")
        var seen = Set<String>()
        var duplicates: [String] = []
        for binding in VimKeyboardSupport.bindings {
            let key = "\(binding.modifiers.rawValue):\(binding.keyCode)"
            if !seen.insert(key).inserted { duplicates.append(key) }
        }
        suite.expect(duplicates.isEmpty,
                     "no two bindings share a trigger: \(duplicates)")
        // Every trigger is Control, with or without Shift: the layer is driven
        // by the movement key, never by a bare Command or Option combination
        // that would collide with the shortcuts already on the machine.
        let allowed: CGEventFlags = [.maskControl, .maskShift]
        suite.expect(VimKeyboardSupport.bindings.allSatisfy { binding in
            binding.modifiers.isEmpty || binding.modifiers.isSubset(of: allowed)
        }, "every trigger uses only Control and Shift")
        // Each Control trigger has a Shift twin for the navigation and editing
        // keys, which is the shape of the original's layer.
        let controlOnly = VimKeyboardSupport.bindings.filter { $0.modifiers == .maskControl }
        let controlShift = VimKeyboardSupport.bindings.filter { $0.modifiers == [.maskControl, .maskShift] }
        suite.expect(controlShift.allSatisfy { twin in
            controlOnly.contains { $0.keyCode == twin.keyCode }
        }, "every Shift trigger has a plain Control twin on the same key")
    }

    // MARK: - Matching

    private static func testMatching(_ suite: TestSuite) {
        // Ctrl+H is left.
        let h = VimKeyboardSupport.binding(matching: .maskControl, keyCode: CGKeyCode(kVK_ANSI_H))
        suite.expect(h?.action == .keyStroke(CGKeyCode(kVK_LeftArrow), []),
                     "Control+H sends left")
        // Ctrl+Shift+H is left with selection.
        let shiftH = VimKeyboardSupport.binding(matching: [.maskControl, .maskShift],
                                                keyCode: CGKeyCode(kVK_ANSI_H))
        suite.expect(shiftH?.action == .keyStroke(CGKeyCode(kVK_LeftArrow), [.maskShift]),
                     "Control+Shift+H sends shift+left")
        // Ctrl+K is up, the mirror of Ctrl+J.
        let k = VimKeyboardSupport.binding(matching: .maskControl, keyCode: CGKeyCode(kVK_ANSI_K))
        suite.expect(k?.action == .keyStroke(CGKeyCode(kVK_UpArrow), []),
                     "Control+K sends up")
        suite.expect(VimKeyboardSupport.binding(matching: [.maskCommand],
                                                keyCode: CGKeyCode(kVK_ANSI_H)) == nil,
                     "Command+H is not part of the layer and is left alone")
        // An extra modifier bit riding on the event (a numeric keypad state, a
        // mouse button) must not hide a match.
        let noisy: CGEventFlags = [.maskControl, .maskSecondaryFn]
        suite.expect(VimKeyboardSupport.binding(matching: noisy, keyCode: CGKeyCode(kVK_ANSI_H))?.action
                     == .keyStroke(CGKeyCode(kVK_LeftArrow), []),
                     "an unrelated flag bit does not hide the match")
        // The symbol keys type literally.
        let p = VimKeyboardSupport.binding(matching: .maskControl, keyCode: CGKeyCode(kVK_ANSI_P))
        suite.expect(p?.action == .type("&"), "Control+P types &")
        let shiftP = VimKeyboardSupport.binding(matching: [.maskControl, .maskShift],
                                                keyCode: CGKeyCode(kVK_ANSI_P))
        suite.expect(shiftP?.action == .type("^"), "Control+Shift+P types ^")
        // The two macros are sequences, not single keystrokes.
        let t = VimKeyboardSupport.binding(matching: .maskControl, keyCode: CGKeyCode(kVK_ANSI_T))
        if case .macro(let steps)? = t?.action {
            suite.expect(steps.count == 2, "Control+T is a two-step macro")
        } else {
            suite.expect(false, "Control+T is a macro")
        }
        let x = VimKeyboardSupport.binding(matching: .maskControl, keyCode: CGKeyCode(kVK_ANSI_X))
        if case .macro(let steps)? = x?.action {
            suite.expect(steps.count == 4, "Control+X is a four-step macro")
            suite.expect(steps.contains { $0.delayBefore > 0 },
                         "the Control+X macro waits between steps, as the original did")
        } else {
            suite.expect(false, "Control+X is a macro")
        }
    }

    // MARK: - The escape hatch

    private static func testEscapeHatch(_ suite: TestSuite) {
        let hatch: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand, .maskShift]
        suite.expect(VimKeyboardSupport.isEscapeHatch(flags: hatch, keyCode: CGKeyCode(kVK_ANSI_U)),
                     "Control Option Command Shift U is the escape hatch")
        let binding = VimKeyboardSupport.binding(matching: hatch, keyCode: CGKeyCode(kVK_ANSI_U))
        suite.expect(binding?.action == .clearRemap,
                     "the escape hatch clears the remap rather than typing")
        // Control+Shift+U types "=", and must not be mistaken for the hatch.
        suite.expect(!VimKeyboardSupport.isEscapeHatch(flags: [.maskControl, .maskShift],
                                                       keyCode: CGKeyCode(kVK_ANSI_U)),
                     "Control+Shift+U is the equals key, not the hatch")
        let equals = VimKeyboardSupport.binding(matching: [.maskControl, .maskShift],
                                                keyCode: CGKeyCode(kVK_ANSI_U))
        suite.expect(equals?.action == .type("="), "Control+Shift+U still types equals")
    }

    // MARK: - The remap

    private static func testRemapPairs(_ suite: TestSuite) {
        suite.expect(VimKeyboardSupport.remapPairs.count == 4,
                     "the remap has four pairs: caps lock and the three left modifiers")
        let sources = Set(VimKeyboardSupport.remapPairs.map { $0.source })
        suite.expect(sources == [0x700000039, 0x7000000E3, 0x7000000E1, 0x7000000E2],
                     "the sources are caps lock, left command, left shift and left option")
        // The cycle: command goes to shift, shift to option, option to command,
        // so the left-hand modifiers stay reachable after the swap.
        func destination(of source: UInt64) -> UInt64? {
            VimKeyboardSupport.remapPairs.first { $0.source == source }?.destination
        }
        suite.expect(destination(of: 0x7000000E3) == 0x7000000E1, "left command becomes left shift")
        suite.expect(destination(of: 0x7000000E1) == 0x7000000E2, "left shift becomes left option")
        suite.expect(destination(of: 0x7000000E2) == 0x7000000E3, "left option becomes left command")
        suite.expect(destination(of: 0x700000039) == 0x7000000E0, "caps lock becomes left control")
    }

    // MARK: - Serializing the mapping

    private static func testMappingSerialization(_ suite: TestSuite) {
        // A real hidutil reply, and the empty reply.
        let reply = #"{"UserKeyMapping":[{"HIDKeyboardModifierMappingSrc":30064771296,"HIDKeyboardModifierMappingDst":30064771297}]}"#
        let parsed = VimKeyboardSupport.parseMappings(reply)
        suite.expect(parsed.count == 1, "a hidutil reply parses to one pair")
        suite.expect(parsed.first?.source == 0x7000000E0, "the source is read as a 64-bit usage")
        suite.expect(parsed.first?.destination == 0x7000000E1, "the destination is read as a 64-bit usage")
        suite.expect(VimKeyboardSupport.parseMappings("null").isEmpty,
                     "an empty reply parses to no pairs")
        suite.expect(VimKeyboardSupport.parseMappings("not json").isEmpty,
                     "a malformed reply parses to no pairs, not a crash")

        // The argument round-trips through the parser.
        let pairs = [VimKeyboardSupport.MappingPair(source: 0x700000039, destination: 0x7000000E0),
                     VimKeyboardSupport.MappingPair(source: 0x7000000E3, destination: 0x7000000E1)]
        let argument = VimKeyboardSupport.mappingArgument(pairs)
        let reparsed = VimKeyboardSupport.parseMappings(argument)
        suite.expect(reparsed.count == 2, "the written argument parses back to two pairs")
        suite.expect(reparsed.first?.source == 0x700000039, "the round trip keeps the source")
        suite.expect(reparsed.first?.destination == 0x7000000E0, "the round trip keeps the destination")
    }
}
