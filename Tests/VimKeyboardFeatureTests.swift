// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Carbon.HIToolbox
import Foundation

/// The rules behind the Vim-like keyboard.
///
/// The feature cannot be exercised from a test: it posts keystrokes to
/// whatever application is frontmost. The table, the conflict rules, the
/// storage and the remap arithmetic are where the defects live, so that is
/// what is tested here.
enum VimKeyboardFeatureTests {
    static func run(_ suite: TestSuite) {
        testTable(suite)
        testConflicts(suite)
        testStorage(suite)
        testRemap(suite)
    }

    // MARK: - The table

    private static func testTable(_ suite: TestSuite) {
        let bindings = VimKeyboardSupport.bindings
        suite.expect(bindings.count == 47, "the table is the original's actions, less its two screenshot chords")
        suite.expect(Set(bindings.map(\.action)).count == bindings.count,
                     "no action appears twice in the table")
        suite.expect(Set(bindings.map(\.defaultShortcut)).count == bindings.count,
                     "no two actions ship with the same combination")
        suite.expect(Set(VimKeyboardAction.allCases.map(\.rawValue)).count
                        == VimKeyboardAction.allCases.count,
                     "action ids are unique, they are the storage keys")
        suite.expect(bindings.allSatisfy { $0.defaultShortcut.modifiers.hasPrimaryModifier },
                     "every shipped combination carries a modifier")
        suite.expect(bindings.allSatisfy { $0.defaultShortcut != VimKeyboardSupport.remapClearShortcut },
                     "the escape hatch is not also an action")
        suite.expect(VimKeyboardSupport.macroStepDelay == 0.06,
                     "a macro step is 0.06 seconds, as in the original")

        // A section the page draws has to have rows. `VimKeyboardCategory` names
        // the sections and the page iterates all of them, so a case with no
        // binding is a heading with nothing under it: the user reads a section
        // that does nothing and calls it broken. The line motion section lost
        // its rows this way once.
        suite.expect(VimKeyboardCategory.allCases.allSatisfy { category in
                        bindings.contains { $0.category == category } },
                     "every section of the page has rows under it")
        suite.expect(Set([VimKeyboardAction.lineStart, .lineEnd, .selectLineStart, .selectLineEnd]
                        .map(\.category)) == [.lineMotion],
                     "the row-end motions and their selections sit in the line motion section")

        suite.expect(VimKeyboardSupport.describe(
                        .stroke(VimKeyStroke([.option], Int64(kVK_LeftArrow), "←"))) == "⌥←",
                     "a row is labelled with the keycap it emits")

        // The keystroke an action posts is the whole feature. A row that emits
        // the arrow in the wrong direction is a movement key that lies.
        func strokes(_ action: VimKeyboardAction) -> VimKeyStroke? {
            guard case .stroke(let stroke)? = VimKeyboardSupport.binding(for: action)?.output else { return nil }
            return stroke
        }
        func emittedKeyCodes(_ binding: VimKeyboardBinding) -> [Int64] {
            switch binding.output {
            case .stroke(let stroke): return [stroke.keyCode]
            case .strokes(let strokes), .macro(let strokes): return strokes.map(\.keyCode)
            case .character: return []
            }
        }
        suite.expect(strokes(.moveUp)?.keyCode == Int64(kVK_UpArrow), "the up action posts Up")
        suite.expect(strokes(.moveDown)?.keyCode == Int64(kVK_DownArrow), "the down action posts Down")
        suite.expect(strokes(.wordLeft)?.modifiers == [.option], "word left is Option plus Left")
        suite.expect(strokes(.deleteWordRight)?.keyCode == Int64(kVK_ForwardDelete),
                     "delete word right is a forward delete")
        suite.expect(strokes(.deleteToLineStart)?.modifiers == [.command],
                     "delete to line start is Command plus Delete")
        suite.expect(strokes(.lineEnd)?.keyCode == Int64(kVK_ANSI_E), "line end is Control E")
        suite.expect(strokes(.selectWordRight)?.modifiers == [.option, .shift],
                     "select word right adds Shift to the motion")

        // Ctrl+G is the native redo action: keep its shipped trigger and emit
        // Command Shift Z, rather than the old Command Z undo chord.
        let redoBinding = bindings.first { $0.action == .undo }
        suite.expect(redoBinding?.defaultShortcut.keyCode == Int64(kVK_ANSI_G)
                        && redoBinding?.defaultShortcut.modifiers == [.control],
                     "Ctrl+G remains the default trigger")
        suite.expect(strokes(.undo)?.modifiers == [.command, .shift]
                        && strokes(.undo)?.keyCode == Int64(kVK_ANSI_Z),
                     "Ctrl+G posts Command Shift Z, the native redo chord")
        suite.expect(strokes(.toggleComment)?.modifiers == [.command]
                        && strokes(.toggleComment)?.keyCode == Int64(kVK_ANSI_Slash),
                     "toggle comment posts Command slash, the chord the editors answer")
        suite.expect(bindings.allSatisfy { !emittedKeyCodes($0).contains(Int64(kVK_ANSI_4)) },
                     "no row posts the system screenshot key")
        suite.expect(bindings.allSatisfy { VimKeyboardAction(rawValue: $0.action.rawValue) != nil },
                     "every row names an action the table can act on")

        // A character row types text, so the glyph is the whole row: a shifted
        // pair that emits the plain glyph writes the wrong character into the
        // user's document. These six are the original's number-row and slash
        // bindings, Control 9, Control 0 and Control Slash with their Shift pairs.
        func typed(_ action: VimKeyboardAction) -> String? {
            guard case .character(let text)? = VimKeyboardSupport.binding(for: action)?.output else { return nil }
            return text
        }
        func chord(_ keyCode: Int, _ modifiers: GlobalShortcutModifiers) -> GlobalShortcut {
            GlobalShortcut(keyCode: Int64(keyCode), modifiers: modifiers)
        }
        suite.expect(typed(.openBracket) == "[" && typed(.openBrace) == "{"
                        && typed(.closeBracket) == "]" && typed(.closeBrace) == "}"
                        && typed(.backslash) == "\\" && typed(.pipe) == "|",
                     "the six character rows type the six characters they are named for")
        suite.expect(VimKeyboardSupport.binding(for: .openBracket)?.defaultShortcut == chord(kVK_ANSI_9, [.control])
                        && VimKeyboardSupport.binding(for: .openBrace)?.defaultShortcut
                            == chord(kVK_ANSI_9, [.control, .shift])
                        && VimKeyboardSupport.binding(for: .closeBracket)?.defaultShortcut
                            == chord(kVK_ANSI_0, [.control])
                        && VimKeyboardSupport.binding(for: .closeBrace)?.defaultShortcut
                            == chord(kVK_ANSI_0, [.control, .shift])
                        && VimKeyboardSupport.binding(for: .backslash)?.defaultShortcut
                            == chord(kVK_ANSI_Slash, [.control])
                        && VimKeyboardSupport.binding(for: .pipe)?.defaultShortcut
                            == chord(kVK_ANSI_Slash, [.control, .shift]),
                     "the six character rows ship on the keys the original bound them on")
        suite.expect(Set([VimKeyboardAction.openBracket, .openBrace, .closeBracket,
                          .closeBrace, .backslash, .pipe]
                        .map { VimKeyboardSupport.binding(for: $0)?.category }) == [.characters],
                     "the six character rows are filed under the characters section")

        // A macro is a sequence, and the sequence is the feature: select all,
        // select all, extend, delete. One step missing deletes the selection
        // of an application that had nothing selected.
        guard case .macro(let macro)? = VimKeyboardSupport.binding(for: .deleteAll)?.output else {
            suite.expect(false, "the delete all action is a macro")
            return
        }
        suite.expect(macro.count == 4, "delete all is the original's four steps")
    }

    // MARK: - Conflicts

    private static func testConflicts(_ suite: TestSuite) {
        // The shipped table is usable as it stands: a table that reported its
        // own rows as broken would put a page full of warnings in front of a
        // user who changed nothing.
        suite.expect(VimKeyboardSupport.assignments(VimKeyboardSupport.bindings
                        .reduce(into: [VimKeyboardAction: GlobalShortcut]()) {
                            $0[$1.action] = $1.defaultShortcut
                        }).allSatisfy(\.isUsable),
                     "the shipped table registers completely")

        var duplicated = VimKeyboardSupport.shortcuts()
        let first = VimKeyboardSupport.bindings[0].action
        let second = VimKeyboardSupport.bindings[1].action
        duplicated[second] = duplicated[first]!
        let assignments = VimKeyboardSupport.assignments(duplicated)
        suite.expect(assignments.first { $0.action == first }?.isUsable == true,
                     "the first row keeps a combination two rows ask for")
        suite.expect(assignments.first { $0.action == second }?.reason == .action(first),
                     "the second row says who owns the combination")

        var bare = VimKeyboardSupport.shortcuts()
        bare[second] = GlobalShortcut(keyCode: Int64(kVK_ANSI_K), modifiers: [])
        suite.expect(VimKeyboardSupport.assignments(bare).first { $0.action == second }?.reason == .needsModifier,
                     "a combination without a modifier is refused")

        var reserved = VimKeyboardSupport.shortcuts()
        reserved[second] = VimKeyboardSupport.remapClearShortcut
        suite.expect(VimKeyboardSupport.assignments(reserved).first { $0.action == second }?.reason == .reserved,
                     "the escape hatch cannot be taken by an action")
        suite.expect(!VimKeyboardSupport.activeShortcuts(reserved).contains { $0.0 == second },
                     "a refused row is not registered")
    }

    // MARK: - Storage

    private static func testStorage(_ suite: TestSuite) {
        let defaults = UserDefaults(suiteName: "com.vorssaint.tests.vim-keyboard")!
        defaults.removePersistentDomain(forName: "com.vorssaint.tests.vim-keyboard")
        let action = VimKeyboardAction.moveLeft
        let shipped = VimKeyboardSupport.binding(for: action)!.defaultShortcut
        suite.expect(VimKeyboardSupport.shortcut(for: action, defaults: defaults) == shipped,
                     "an unset row reads as the combination it ships with")

        let moved = GlobalShortcut(keyCode: Int64(kVK_ANSI_J), modifiers: [.control, .option])
        defaults.set(moved.storageValue, forKey: VimKeyboardSupport.storageKey(action))
        suite.expect(VimKeyboardSupport.shortcut(for: action, defaults: defaults) == moved,
                     "a stored combination wins")

        defaults.set("not a shortcut", forKey: VimKeyboardSupport.storageKey(action))
        suite.expect(VimKeyboardSupport.shortcut(for: action, defaults: defaults) == shipped,
                     "a stored value that is not a combination reads as the default")

        // A combination with no modifier is not storable as a shortcut: the
        // reader requires one, so the row reads as what it ships with, and the
        // conflict rule is what refuses a bare combination proposed for a row.
        defaults.set(GlobalShortcut(keyCode: Int64(kVK_ANSI_B), modifiers: []).storageValue,
                     forKey: VimKeyboardSupport.storageKey(action))
        suite.expect(VimKeyboardSupport.shortcut(for: action, defaults: defaults) == shipped,
                     "a stored value with no modifier reads as the default, not as a plain key")
        var bare = VimKeyboardSupport.shortcuts(defaults: defaults)
        bare[action] = GlobalShortcut(keyCode: Int64(kVK_ANSI_B), modifiers: [])
        suite.expect(VimKeyboardSupport.assignments(bare).first { $0.action == action }?.reason == .needsModifier,
                     "a bare combination is refused, so it never takes a plain key")
        defaults.removePersistentDomain(forName: "com.vorssaint.tests.vim-keyboard")
    }

    // MARK: - The modifier remap

    private static func testRemap(_ suite: TestSuite) {
        let remap = VimKeyboardSupport.modifierRemap
        suite.expect(remap.count == 4, "the remap moves four keys, as configured")
        suite.expect(remap.contains(SuperKeyMapping(source: 0x700000039, destination: 0x7000000E0)),
                     "Caps Lock becomes Left Control using complete HID usages")
        suite.expect(remap.contains(SuperKeyMapping(source: 0x7000000E3, destination: 0x7000000E1))
                        && remap.contains(SuperKeyMapping(source: 0x7000000E1, destination: 0x7000000E2))
                        && remap.contains(SuperKeyMapping(source: 0x7000000E2, destination: 0x7000000E3)),
                     "the three left-hand modifiers rotate, in the original's direction")
        suite.expect(VimKeyboardSupport.owns(remap), "the feature recognizes its own table")
        suite.expect(!VimKeyboardSupport.owns([SuperKeyMapping(source: 0x7000000E0, destination: 0x700000039)]),
                     "a swap this feature does not write is not reported as ours")

        let foreign = [SuperKeyMapping(source: 0x700000005, destination: 0x700000006)]
        suite.expect(!VimKeyboardSupport.hasMappingConflict(foreign),
                     "an unrelated HID mapping can coexist with the Vim remap")
        suite.expect(VimKeyboardSupport.hasMappingConflict([
                        SuperKeyMapping(source: VimKeyboardSupport.capsLockUsage,
                                        destination: VimKeyboardSupport.leftOptionUsage)
                     ]),
                     "another mapping on a required source key is a conflict")
        suite.expect(VimKeyboardSupport.mappingsAfterRemovingOurs(foreign + remap) == foreign,
                     "clearing removes this feature's rows and leaves another tool's alone")
        suite.expect(VimKeyboardSupport.mappingsWithOurs(foreign) == foreign + remap,
                     "applying adds this feature's rows to a foreign table")
        suite.expect(VimKeyboardSupport.mappingsWithOurs(remap + foreign).filter {
            VimKeyboardSupport.modifierRemap.contains($0)
        }.count == remap.count, "applying twice does not stack the same key twice")
    }
}
