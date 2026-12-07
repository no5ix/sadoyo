// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Every action of the Vim keyboard, by stable id.
///
/// The raw values are the identity of a stored shortcut, so they are named once
/// and never renamed: a rename would silently move a user's custom combination
/// onto a different action.
///
/// Two of the original's actions are deliberately absent: its two screenshot
/// chords. They posted macOS's own screenshot keys, a job the app's Screenshot
/// feature already does on its own rows, and a global hotkey that borrows a
/// system screenshot chord takes a key the user never asked for. A removed case
/// leaves its storage key behind in preferences, which is harmless: the table
/// reads the actions it has.
enum VimKeyboardAction: String, CaseIterable, Codable, Identifiable {
    // System
    case undo
    case toggleComment
    // Navigation
    case confirm
    case moveUp
    case moveDown
    // The home-row pair: j and k are the down and up keys of the layout the
    // feature is named after, so the original binds them beside w.
    case cursorDown
    case cursorUp
    case moveLeft
    case moveRight
    case wordLeft
    case wordRight
    case lineStart
    case lineEnd
    // Selection
    case selectLeft
    case selectRight
    case selectUp
    case selectDown
    case selectWordLeft
    case selectWordRight
    case selectLineStart
    case selectLineEnd
    case selectToBottom
    case selectToTop
    case selectAllAndTab
    // Deletion
    case deleteBackward
    case deleteForward
    case deleteWordLeft
    case deleteWordRight
    case deleteToLineStart
    case deleteToLineEnd
    case deleteAll
    // Characters
    case ampersand
    case caret
    case plus
    case equals
    case asterisk
    case percent
    case hyphen
    case underscore
    case exclamation
    case tilde
    // The original's remaining character keys. Control 9 and 0 type the two
    // brackets, their Shift pair the two braces, Control Slash the backslash
    // and its Shift pair the pipe: the six characters a US layout puts behind
    // a key the movement hand cannot reach with a pinky.
    case openBracket
    case openBrace
    case closeBracket
    case closeBrace
    case backslash
    case pipe

    var id: String { rawValue }

    /// The section this action is filed under on the page.
    var category: VimKeyboardCategory {
        VimKeyboardSupport.binding(for: self)?.category ?? .navigation
    }
}
