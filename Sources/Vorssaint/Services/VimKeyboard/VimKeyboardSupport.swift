// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// What a Vim keyboard action does when its shortcut is pressed.
enum VimKeyboardOutput: Equatable {
    /// One keystroke with modifiers, the original's `hs.eventtap.keyStroke`.
    case stroke(VimKeyStroke)
    /// Two keystrokes, in order, no delay between them.
    case strokes([VimKeyStroke])
    /// A typed character, the original's `hs.eventtap.keyStrokes`, for the keys
    /// a layout makes hard to reach.
    case character(String)
    /// The timed sequence, the original's chained `hs.timer.doAfter`.
    case macro([VimKeyStroke])
}

/// One key with the modifiers it is pressed with. `keyName` is what the page
/// shows (an arrow, `⇥`, `⌫`), because a keycap is the same in every language.
struct VimKeyStroke: Equatable {
    let modifiers: GlobalShortcutModifiers
    let keyCode: Int64
    let keyName: String

    init(_ modifiers: GlobalShortcutModifiers, _ keyCode: Int64, _ keyName: String) {
        self.modifiers = modifiers
        self.keyCode = keyCode
        self.keyName = keyName
    }
}

/// One action of the Vim keyboard, with the shortcut it ships with and the
/// keystroke it produces.
///
/// The original bound every one of these in stone. Here the same actions ship
/// with the same defaults and the same outputs, and every combination is the
/// user's to change, because a fixed global hotkey table on a Mac takes keys
/// from other applications with no way back.
struct VimKeyboardBinding: Equatable, Identifiable {
    let action: VimKeyboardAction
    let defaultShortcut: GlobalShortcut
    let output: VimKeyboardOutput
    /// The section the page files it under, and the keysym it emits.
    let category: VimKeyboardCategory

    var id: VimKeyboardAction { action }

    /// The keysym the action emits, as notation: `⌥←`, `⌘⇧Z`, `&`. Keycaps are
    /// not text, so this reads the same in every language the app speaks.
    var emits: String { VimKeyboardSupport.describe(output) }
}

enum VimKeyboardCategory: String, CaseIterable {
    case navigation
    case selection
    case deletion
    case lineMotion
    case characters
    case system
}

enum VimKeyboardSupport {
    /// The spacing of a macro step, the original's 0.06 s. A macro is a
    /// sequence the target application has to keep up with: posted all at once
    /// it lands as one event and does the first step only.
    static let macroStepDelay: TimeInterval = 0.06

    /// The delay of a single stroke. The original passes 0.
    static let strokeDelay: TimeInterval = 0

    /// The escape hatch: clears the modifier remap for every application. The
    /// original binds it in stone, and so does this: it is the key that undoes
    /// the keyboard, so it must not be a key that can be re-bound, moved, or
    /// taken by another application.
    static let remapClearShortcut = GlobalShortcut(
        keyCode: Int64(kVK_ANSI_U),
        modifiers: [.control, .option, .shift, .command])

    /// Carbon id of the escape hatch. The quick tools own 10..81 and Command
    /// Bar allocates from 200 up, so this feature keeps its own range.
    static let escapeHotkeyID: UInt32 = 999
    /// The escape hatch's storage key. Its combination is fixed, and it is
    /// stored only so the take-over machinery hears about it.
    static let escapeHotkeyKey = "vimKeyboardShortcut.remapClear"

    // MARK: - Modifier remap

    /// HID usages of the keys the remap moves. These are the codes in a
    /// keyboard report, not virtual key codes: `hidutil` maps report to report,
    /// which is why it reaches every application, loginwindow included.
    // hidutil expects the complete Keyboard/Keypad usage (page 0x07 plus
    // the usage ID), not the bare usage byte. These match SuperKeySource.
    static let capsLockUsage: UInt64 = 0x700000039
    static let leftControlUsage: UInt64 = 0x7000000E0
    static let leftShiftUsage: UInt64 = 0x7000000E1
    static let leftOptionUsage: UInt64 = 0x7000000E2
    static let leftCommandUsage: UInt64 = 0x7000000E3

    /// The mapping the original applies, in its own order:
    ///
    ///     capslock -> ctrl     (so the movement key is under a pinky)
    ///     lcmd     -> lshift
    ///     lshift   -> lalt
    ///     lalt     -> lcmd     (the three left-hand modifiers rotate)
    ///
    /// Off by default and stated in the page as what it is: it permutes the
    /// left hand for every application on this Mac, the keyboard layout, the
    /// input source and System Settings will disagree with what the keys do,
    /// and the mapping outlives this application until it is cleared.
    static let modifierRemap: [SuperKeyMapping] = [
        SuperKeyMapping(source: capsLockUsage, destination: leftControlUsage),
        SuperKeyMapping(source: leftCommandUsage, destination: leftShiftUsage),
        SuperKeyMapping(source: leftShiftUsage, destination: leftOptionUsage),
        SuperKeyMapping(source: leftOptionUsage, destination: leftCommandUsage),
    ]

    /// True when a mapping table is exactly this feature's, so the escape hatch
    /// and the switch know whether there is anything of theirs to remove.
    static func owns(_ mappings: [SuperKeyMapping]) -> Bool {
        mappings.count == modifierRemap.count && modifierRemap.allSatisfy { mappings.contains($0) }
    }

    /// The table with this feature's entries removed, and every other entry
    /// kept. Another application's mapping, or another Sadoyo feature's (Super
    /// Key writes the same property), is never rewritten by this feature.
    static func mappingsAfterRemovingOurs(_ existing: [SuperKeyMapping]) -> [SuperKeyMapping] {
        existing.filter { !modifierRemap.contains($0) }
    }

    /// A different mapping on one of our source keys would make the result
    /// ambiguous, so it must be left untouched and reported as a conflict.
    /// Unrelated mappings are safe to preserve.
    static func hasMappingConflict(_ existing: [SuperKeyMapping]) -> Bool {
        let sources = modifierRemap.map(\\.source)
        return existing.contains { mapping in
            sources.contains(mapping.source) && !modifierRemap.contains(mapping)
        }
    }

    /// The table with this feature's entries added, and this feature's older
    /// entries replaced. Applied to what `hidutil` reports, so a Super Key
    /// mapping on the same keyboard survives, and switching the source twice
    /// cannot stack the same key twice.
    static func mappingsWithOurs(_ existing: [SuperKeyMapping]) -> [SuperKeyMapping] {
        mappingsAfterRemovingOurs(existing) + modifierRemap
    }

    /// A mapping the user must not be shown as free: the escape hatch, because
    /// a remap with no way out is a keyboard that cannot be put back.
    static func reservedShortcuts() -> [GlobalShortcut] { [remapClearShortcut] }

    /// The keyboard mapping property, and the reader/writer for it, shared with
    /// Super Key: one table per keyboard, written once per keyboard, read back
    /// to confirm. Reusing that code is what keeps the two features from
    /// overwriting each other's entries.
    static let mappingProperty = SuperKeySupport.userMappingProperty

    static func mappingArgument(_ mappings: [SuperKeyMapping]) -> String {
        SuperKeySupport.mappingArgument(mappings)
    }

    static func parseMappings(_ report: String) -> [SuperKeyMapping] {
        SuperKeySupport.parseMappings(report)
    }

    static func mappingsMatch(_ lhs: [SuperKeyMapping], _ rhs: [SuperKeyMapping]) -> Bool {
        SuperKeySupport.mappingsMatch(lhs, rhs)
    }

    // MARK: - Actions

    /// The whole table, in the order the page shows it.
    static let bindings: [VimKeyboardBinding] = [
        // System: Ctrl+G emits the native redo shortcut used by macOS apps.
        VimKeyboardBinding(action: .undo,
                           defaultShortcut: shortcut(kVK_ANSI_G, [.control]),
                           output: .stroke(VimKeyStroke([.command, .shift], Int64(kVK_ANSI_Z), "Z")),
                           category: .system),
        VimKeyboardBinding(action: .toggleComment,
                           defaultShortcut: shortcut(kVK_ANSI_B, [.control]),
                           output: .stroke(VimKeyStroke([.command], Int64(kVK_ANSI_Slash), "/")),
                           category: .system),

        // Navigation.
        VimKeyboardBinding(action: .confirm,
                           defaultShortcut: shortcut(kVK_ANSI_R, [.control]),
                           output: .stroke(VimKeyStroke([], Int64(kVK_Return), "↩")),
                           category: .navigation),
        VimKeyboardBinding(action: .moveUp,
                           defaultShortcut: shortcut(kVK_ANSI_W, [.control]),
                           output: .stroke(VimKeyStroke([], Int64(kVK_UpArrow), "↑")),
                           category: .navigation),
        VimKeyboardBinding(action: .moveDown,
                           defaultShortcut: shortcut(kVK_ANSI_W, [.control, .shift]),
                           output: .stroke(VimKeyStroke([], Int64(kVK_DownArrow), "↓")),
                           category: .navigation),
        VimKeyboardBinding(action: .cursorDown,
                           defaultShortcut: shortcut(kVK_ANSI_J, [.control]),
                           output: .stroke(VimKeyStroke([], Int64(kVK_DownArrow), "↓")),
                           category: .navigation),
        VimKeyboardBinding(action: .cursorUp,
                           defaultShortcut: shortcut(kVK_ANSI_K, [.control]),
                           output: .stroke(VimKeyStroke([], Int64(kVK_UpArrow), "↑")),
                           category: .navigation),
        VimKeyboardBinding(action: .moveLeft,
                           defaultShortcut: shortcut(kVK_ANSI_H, [.control]),
                           output: .stroke(VimKeyStroke([], Int64(kVK_LeftArrow), "←")),
                           category: .navigation),
        VimKeyboardBinding(action: .moveRight,
                           defaultShortcut: shortcut(kVK_ANSI_L, [.control]),
                           output: .stroke(VimKeyStroke([], Int64(kVK_RightArrow), "→")),
                           category: .navigation),
        VimKeyboardBinding(action: .wordLeft,
                           defaultShortcut: shortcut(kVK_ANSI_I, [.control]),
                           output: .stroke(VimKeyStroke([.option], Int64(kVK_LeftArrow), "⌥←")),
                           category: .navigation),
        VimKeyboardBinding(action: .wordRight,
                           defaultShortcut: shortcut(kVK_ANSI_O, [.control]),
                           output: .stroke(VimKeyStroke([.option], Int64(kVK_RightArrow), "⌥→")),
                           category: .navigation),

        // Line motion: the two ends of the row the caret sits on, and the same
        // two with selection. The page files them in their own section, and the
        // section is only real while these four rows are in it: a category with
        // no binding is a heading with nothing under it.
        VimKeyboardBinding(action: .lineStart,
                           defaultShortcut: shortcut(kVK_ANSI_Comma, [.control]),
                           output: .stroke(VimKeyStroke([.control], Int64(kVK_ANSI_A), "⌃A")),
                           category: .lineMotion),
        VimKeyboardBinding(action: .lineEnd,
                           defaultShortcut: shortcut(kVK_ANSI_Period, [.control]),
                           output: .stroke(VimKeyStroke([.control], Int64(kVK_ANSI_E), "⌃E")),
                           category: .lineMotion),
        VimKeyboardBinding(action: .selectLineStart,
                           defaultShortcut: shortcut(kVK_ANSI_Comma, [.control, .shift]),
                           output: .stroke(VimKeyStroke([.control, .shift], Int64(kVK_ANSI_A), "⌃⇧A")),
                           category: .lineMotion),
        VimKeyboardBinding(action: .selectLineEnd,
                           defaultShortcut: shortcut(kVK_ANSI_Period, [.control, .shift]),
                           output: .stroke(VimKeyStroke([.control, .shift], Int64(kVK_ANSI_E), "⌃⇧E")),
                           category: .lineMotion),

        // Selection. Every selection motion of the original is the movement
        // motion with Shift added, exactly as the original binds it.
        VimKeyboardBinding(action: .selectLeft,
                           defaultShortcut: shortcut(kVK_ANSI_H, [.control, .shift]),
                           output: .stroke(VimKeyStroke([.shift], Int64(kVK_LeftArrow), "⇧←")),
                           category: .selection),
        VimKeyboardBinding(action: .selectRight,
                           defaultShortcut: shortcut(kVK_ANSI_L, [.control, .shift]),
                           output: .stroke(VimKeyStroke([.shift], Int64(kVK_RightArrow), "⇧→")),
                           category: .selection),
        VimKeyboardBinding(action: .selectUp,
                           defaultShortcut: shortcut(kVK_ANSI_K, [.control, .shift]),
                           output: .stroke(VimKeyStroke([.shift], Int64(kVK_UpArrow), "⇧↑")),
                           category: .selection),
        VimKeyboardBinding(action: .selectDown,
                           defaultShortcut: shortcut(kVK_ANSI_J, [.control, .shift]),
                           output: .stroke(VimKeyStroke([.shift], Int64(kVK_DownArrow), "⇧↓")),
                           category: .selection),
        VimKeyboardBinding(action: .selectWordLeft,
                           defaultShortcut: shortcut(kVK_ANSI_I, [.control, .shift]),
                           output: .stroke(VimKeyStroke([.option, .shift], Int64(kVK_LeftArrow), "⌥⇧←")),
                           category: .selection),
        VimKeyboardBinding(action: .selectWordRight,
                           defaultShortcut: shortcut(kVK_ANSI_O, [.control, .shift]),
                           output: .stroke(VimKeyStroke([.option, .shift], Int64(kVK_RightArrow), "⌥⇧→")),
                           category: .selection),
        VimKeyboardBinding(action: .selectToBottom,
                           defaultShortcut: shortcut(kVK_ANSI_F, [.control]),
                           output: .stroke(VimKeyStroke([.command, .shift], Int64(kVK_DownArrow), "⌘⇧↓")),
                           category: .selection),
        VimKeyboardBinding(action: .selectToTop,
                           defaultShortcut: shortcut(kVK_ANSI_F, [.control, .shift]),
                           output: .stroke(VimKeyStroke([.command, .shift], Int64(kVK_UpArrow), "⌘⇧↑")),
                           category: .selection),
        VimKeyboardBinding(action: .selectAllAndTab,
                           defaultShortcut: shortcut(kVK_ANSI_T, [.control]),
                           output: .strokes([VimKeyStroke([.control], Int64(kVK_ANSI_A), "⌃A"),
                                             VimKeyStroke([], Int64(kVK_Tab), "⇥")]),
                           category: .selection),

        // Deletion.
        VimKeyboardBinding(action: .deleteBackward,
                           defaultShortcut: shortcut(kVK_ANSI_D, [.control, .shift]),
                           output: .stroke(VimKeyStroke([], Int64(kVK_Delete), "⌫")),
                           category: .deletion),
        VimKeyboardBinding(action: .deleteForward,
                           defaultShortcut: shortcut(kVK_ANSI_D, [.control]),
                           output: .stroke(VimKeyStroke([], Int64(kVK_ForwardDelete), "⌦")),
                           category: .deletion),
        VimKeyboardBinding(action: .deleteWordLeft,
                           defaultShortcut: shortcut(kVK_ANSI_N, [.control]),
                           output: .stroke(VimKeyStroke([.option], Int64(kVK_Delete), "⌥⌫")),
                           category: .deletion),
        VimKeyboardBinding(action: .deleteWordRight,
                           defaultShortcut: shortcut(kVK_ANSI_M, [.control]),
                           output: .stroke(VimKeyStroke([.option], Int64(kVK_ForwardDelete), "⌥⌦")),
                           category: .deletion),
        VimKeyboardBinding(action: .deleteToLineStart,
                           defaultShortcut: shortcut(kVK_ANSI_N, [.control, .shift]),
                           output: .stroke(VimKeyStroke([.command], Int64(kVK_Delete), "⌘⌫")),
                           category: .deletion),
        VimKeyboardBinding(action: .deleteToLineEnd,
                           defaultShortcut: shortcut(kVK_ANSI_M, [.control, .shift]),
                           output: .stroke(VimKeyStroke([.command], Int64(kVK_ForwardDelete), "⌘⌦")),
                           category: .deletion),
        VimKeyboardBinding(action: .deleteAll,
                           defaultShortcut: shortcut(kVK_ANSI_X, [.control]),
                           output: .macro([VimKeyStroke([.control], Int64(kVK_ANSI_A), "⌃A"),
                                           VimKeyStroke([.control], Int64(kVK_ANSI_A), "⌃A"),
                                           VimKeyStroke([.shift], Int64(kVK_DownArrow), "⇧↓"),
                                           VimKeyStroke([], Int64(kVK_Delete), "⌫")]),
                           category: .deletion),

        // Characters: the keys a layout makes hard to reach, typed as text.
        VimKeyboardBinding(action: .ampersand,
                           defaultShortcut: shortcut(kVK_ANSI_P, [.control]),
                           output: .character("&"), category: .characters),
        VimKeyboardBinding(action: .caret,
                           defaultShortcut: shortcut(kVK_ANSI_P, [.control, .shift]),
                           output: .character("^"), category: .characters),
        VimKeyboardBinding(action: .plus,
                           defaultShortcut: shortcut(kVK_ANSI_U, [.control]),
                           output: .character("+"), category: .characters),
        VimKeyboardBinding(action: .equals,
                           defaultShortcut: shortcut(kVK_ANSI_U, [.control, .shift]),
                           output: .character("="), category: .characters),
        VimKeyboardBinding(action: .asterisk,
                           defaultShortcut: shortcut(kVK_ANSI_Y, [.control]),
                           output: .character("*"), category: .characters),
        VimKeyboardBinding(action: .percent,
                           defaultShortcut: shortcut(kVK_ANSI_Y, [.control, .shift]),
                           output: .character("%"), category: .characters),
        VimKeyboardBinding(action: .hyphen,
                           defaultShortcut: shortcut(kVK_ANSI_Semicolon, [.control]),
                           output: .character("-"), category: .characters),
        VimKeyboardBinding(action: .underscore,
                           defaultShortcut: shortcut(kVK_ANSI_Semicolon, [.control, .shift]),
                           output: .character("_"), category: .characters),
        VimKeyboardBinding(action: .exclamation,
                           defaultShortcut: shortcut(kVK_ANSI_Quote, [.control]),
                           output: .character("!"), category: .characters),
        VimKeyboardBinding(action: .tilde,
                           defaultShortcut: shortcut(kVK_ANSI_Quote, [.control, .shift]),
                           output: .character("~"), category: .characters),

        // The brackets, braces, backslash and pipe of the original's character
        // block. The number row and the slash are the keys that carry them on a
        // US layout, so the chords are the keys themselves, and the Shift pair
        // of each chord gives the shifted character, as the original binds it.
        VimKeyboardBinding(action: .openBracket,
                           defaultShortcut: shortcut(kVK_ANSI_9, [.control]),
                           output: .character("["), category: .characters),
        VimKeyboardBinding(action: .openBrace,
                           defaultShortcut: shortcut(kVK_ANSI_9, [.control, .shift]),
                           output: .character("{"), category: .characters),
        VimKeyboardBinding(action: .closeBracket,
                           defaultShortcut: shortcut(kVK_ANSI_0, [.control]),
                           output: .character("]"), category: .characters),
        VimKeyboardBinding(action: .closeBrace,
                           defaultShortcut: shortcut(kVK_ANSI_0, [.control, .shift]),
                           output: .character("}"), category: .characters),
        VimKeyboardBinding(action: .backslash,
                           defaultShortcut: shortcut(kVK_ANSI_Slash, [.control]),
                           output: .character("\\"), category: .characters),
        VimKeyboardBinding(action: .pipe,
                           defaultShortcut: shortcut(kVK_ANSI_Slash, [.control, .shift]),
                           output: .character("|"), category: .characters),
    ]

    private static func shortcut(_ keyCode: Int, _ modifiers: GlobalShortcutModifiers) -> GlobalShortcut {
        GlobalShortcut(keyCode: Int64(keyCode), modifiers: modifiers)
    }

    static func binding(for action: VimKeyboardAction) -> VimKeyboardBinding? {
        bindings.first { $0.action == action }
    }

    /// A human-readable keycap for an output: `⌥←`, `⌘⇧Z`, `&`, and for a
    /// sequence the steps joined.
    static func describe(_ output: VimKeyboardOutput) -> String {
        func cap(_ stroke: VimKeyStroke) -> String {
            stroke.modifiers.keyCaps.joined() + stroke.keyName
        }
        switch output {
        case .stroke(let stroke): return cap(stroke)
        case .strokes(let strokes): return strokes.map(cap).joined(separator: "  ")
        case .character(let text): return text
        case .macro(let strokes): return strokes.map(cap).joined(separator: " → ")
        }
    }

    // MARK: - Shortcuts the user configures

    /// A storage key per action, so every combination is a preference and the
    /// table can be changed one row at a time.
    static func storageKey(_ action: VimKeyboardAction) -> String {
        "vimKeyboardShortcut.\(action.rawValue)"
    }

    /// The stored combination, falling back to the shipped one. A stored value
    /// that is not a combination at all (a hand-edited preference, a key from a
    /// future version) reads as the default rather than as nothing.
    static func shortcut(for action: VimKeyboardAction,
                         defaults: UserDefaults = .standard) -> GlobalShortcut {
        let binding = binding(for: action)
        guard let raw = defaults.string(forKey: storageKey(action)),
              let stored = GlobalShortcut(storageValue: raw, requiringModifier: true)
        else { return binding?.defaultShortcut ?? GlobalShortcut(keyCode: 0, modifiers: []) }
        return stored
    }

    /// The combinations in effect: a stored one, or the shipped one.
    static func shortcuts(defaults: UserDefaults = .standard) -> [VimKeyboardAction: GlobalShortcut] {
        Dictionary(uniqueKeysWithValues: bindings.map { ($0.action, shortcut(for: $0.action,
                                                                            defaults: defaults)) })
    }

    /// The actions whose combination is usable. A combination with no modifier
    /// would take a plain key from every application, and a combination used by
    /// two actions of this feature would make one of them unreachable; both
    /// actions are reported, and the earlier row keeps its key.
    struct ShortcutAssignment: Equatable {
        let action: VimKeyboardAction
        let shortcut: GlobalShortcut
        let isUsable: Bool
        let reason: VimKeyboardConflict?
    }

    enum VimKeyboardConflict: Equatable {
        /// The combination has no modifier, so it would be a plain key.
        case needsModifier
        /// Another action of this feature already uses it.
        case action(VimKeyboardAction)
        /// The escape hatch uses it, and the escape hatch is not movable.
        case reserved
    }

    static func assignments(_ shortcuts: [VimKeyboardAction: GlobalShortcut]) -> [ShortcutAssignment] {
        var taken: [GlobalShortcut: VimKeyboardAction] = [:]
        var result: [ShortcutAssignment] = []
        for binding in bindings {
            let value = shortcuts[binding.action] ?? binding.defaultShortcut
            if !value.modifiers.hasPrimaryModifier {
                result.append(ShortcutAssignment(action: binding.action, shortcut: value,
                                                 isUsable: false, reason: .needsModifier))
                continue
            }
            if value == remapClearShortcut {
                result.append(ShortcutAssignment(action: binding.action, shortcut: value,
                                                 isUsable: false, reason: .reserved))
                continue
            }
            if let owner = taken[value] {
                result.append(ShortcutAssignment(action: binding.action, shortcut: value,
                                                 isUsable: false, reason: .action(owner)))
                continue
            }
            taken[value] = binding.action
            result.append(ShortcutAssignment(action: binding.action, shortcut: value,
                                             isUsable: true, reason: nil))
        }
        return result
    }

    /// The actions that will actually be registered, in table order.
    static func activeShortcuts(_ shortcuts: [VimKeyboardAction: GlobalShortcut])
        -> [(VimKeyboardAction, GlobalShortcut)] {
        assignments(shortcuts).filter(\.isUsable).map { ($0.action, $0.shortcut) }
    }
}
