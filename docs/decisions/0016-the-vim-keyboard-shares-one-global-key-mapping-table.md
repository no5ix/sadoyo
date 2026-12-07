# 0016. The Vim keyboard shares one global key mapping table with Super Key

- Status: accepted
- Date: 2026-12-06
- Context: `hidutil user property -set UserKeyMapping` is a single system-wide
  table, and it is not scoped to a process. The global Vim keyboard needs four
  left-hand remaps (Caps Lock to left Control, left Command to left Shift, left
  Shift to left Option, left Option to left Command) so that Control+key
  chords reach the home row, and Super Key already writes the same table for its
  own Command remap. A second writer that builds its own table and sets it
  silently deletes the other feature's rows, and a read-modify-write race
  between two writers leaves one of them disabled with a switch that reads on.
  The table also outlives the process: quitting Sadoyo does not undo a remap,
  so a permutation can strand a user's left hand with no in-process cleanup
  available, and the same is true of a table written by the user's own `hidutil`
  command.
- Decision: The mapping table has one owner per row, and the rows of other
  writers are never destroyed.
  - **One parser, one matcher, one argument encoder.** `SuperKeySupport` owns
    the `UserKeyMapping` vocabulary: `mappingProperty`, `mappingArgument`,
    `parseMappings`, `mappingsMatch`, and the HID usage ids. The Vim keyboard
    delegates to it instead of writing its own `IOHIDKeyboard` property string,
    so the two features read and write the same shape.
  - **Rows are claimed, not replaced.** `VimKeyboardSupport.owns`,
    `mappingsAfterRemovingOurs`, and `mappingsWithOurs` operate on the parsed
    table: the Vim keyboard adds its own four rows to whatever is there and
    removes only its own. `Set` is not used because `SuperKeyMapping` is
    `Equatable` only, so ownership is `count` plus element matching.
  - **A foreign table is refused, never overwritten.** A table that is neither
    empty, nor recognized, nor owned is reported as
    `VimKeyboardMappingFailure.foreignMapping`. The Settings page shows why the
    remap did not apply and the user's own mapping stays intact. The same rule
    means Super Key's write is refused while the Vim remap is on.
  - **Writes are serialized and verified.** All mapping work runs on one serial
    queue with a generation counter, so a slow read-back cannot resurrect an
    abandoned table, and every write is read back before the feature claims
    success. A write that does not read back is a failure shown to the user.
  - **Escape is a fixed chord, not a binding.** `Control+Option+Command+Shift+U`
    (its own Carbon hotkey, id 999, its own storage key
    `vimKeyboardShortcut.remapClear`) clears the table, turns
    `vimKeyboardModifierRemapEnabled` off, and posts a notification. It is
    deliberately not rebindable and is listed in `reservedShortcuts()`, so a
    keystroke row cannot take it and the way out survives every other setting.
  - **The remap switch is separate from the keystrokes.** The switch is off by
    default and is presented on its own, with the escape chord stated on the
    page, because it permutes the keyboard for every application and outlives
    Sadoyo, while keystroke bindings are the feature's own hotkeys.
- Consequences: Super Key and the Vim keyboard can describe the same global
  property without clobbering each other; a user's hand-made `hidutil` table is
  respected and named; one chord always returns the keyboard to the system
  default; enabling both remaps at once is a visible refusal rather than a
  silent last-writer-wins.
