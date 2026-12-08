// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Combine
import CoreGraphics
import Foundation

/// The Vim-like global keyboard: Caps Lock (or Control) as the movement key.
///
/// There is no Vim mode, no key buffer, and no yank, paste or undo of the
/// clipboard: the original is a table of global hotkeys, each of which posts the
/// keystroke the application already understands. That is what makes it work in
/// a text view, a terminal, a browser field and an IDE at the same time, and it
/// is what is ported here. The actions, their combinations and their
/// keystrokes are the original's, with two deliberate changes: every
/// combination is a preference the user can change on the page, because a fixed
/// global hotkey table takes keys from other applications with no way back; and
/// the original's two screenshot chords are absent, because the app already has
/// a Screenshot feature of its own and a borrowed system screenshot chord takes
/// a key nobody asked for.
///
/// The modifier remap is the part of the original that changes the keyboard
/// itself, and it stays opt-in, in its own switch, with its own escape hatch
/// (Control Option Command Shift U, the original's, not re-bindable) and its own
/// failure report. It is written where macOS keeps such maps, through the
/// system's own keyboard mapping property, and verified by reading it back.
/// Requires Accessibility for the keystrokes; the remap needs nothing beyond the
/// system's mapping property.
final class VimKeyboardService: ObservableObject {
    static let shared = VimKeyboardService()

    @Published private(set) var isRunning = false
    /// How many rows are registered right now. A row that is not usable (no
    /// modifier, used twice, the reserved key) is reported on the page.
    @Published private(set) var registeredCount = 0
    @Published private(set) var unusableActions: [VimKeyboardSupport.ShortcutAssignment] = []
    /// The rows whose combination macOS would not hand over: the combination is
    /// usable on this page, and another application already holds the key. A
    /// refused registration is silent in Carbon, so a row that posts nothing
    /// and says nothing is the worst outcome this feature can produce; the page
    /// names it, and the row is movable.
    @Published private(set) var refusedActions: [VimKeyboardAction] = []
    /// Why the modifier remap is not what the switch asks for. Every refusal
    /// carries a reason, as the Super Key's mapping does, so the page can say
    /// what stopped it.
    @Published private(set) var mappingFailure: VimKeyboardMappingFailure?
    @Published private(set) var isMappingApplied = false
    @Published private(set) var isPausedForSecureInput = false

    private var hotkeys: [VimKeyboardAction: QuickToolHotkey] = [:]
    private let escapeHotkey = QuickToolHotkey(id: VimKeyboardSupport.escapeHotkeyID)
    private var macroGeneration = 0
    /// Remap requests are serialized and generation-checked: `hidutil` is a
    /// process, and a write that lands after the user switched the feature off
    /// would put the keyboard back under a switch that says it is off.
    private var mappingGeneration = 0
    private let mappingQueue = DispatchQueue(label: "com.vorssaint.vim-keyboard.mapping")
    private var observers: [Any] = []

    private init() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        observers.append(workspaceCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // Carbon registrations can become stale across sleep/wake even
            // though their EventHotKeyRef is still non-nil.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self?.rearmHotkeysIfNeeded()
            }
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.rearmHotkeysIfNeeded()
        })
    }

    private func rearmHotkeysIfNeeded() {
        guard isRunning,
              !ShortcutCapture.isCapturing,
              AppFeature.vimKeyboard.isAvailable,
              UserDefaults.standard.bool(forKey: DefaultsKey.vimKeyboardEnabled) else { return }
        let defaults = UserDefaults.standard
        let active = VimKeyboardSupport.activeShortcuts(VimKeyboardSupport.shortcuts(defaults: defaults))
        // Force Carbon to release and reacquire every registration. A stale
        // non-nil EventHotKeyRef otherwise makes sync() incorrectly skip it.
        for hotkey in hotkeys.values { hotkey.unregister() }
        hotkeys.removeAll()
        escapeHotkey.unregister()
        let refused = register(active)
        refusedActions = refused
        escapeHotkey.onPress = { [weak self] in self?.clearMapping(userInitiated: true) }
        escapeHotkey.sync(enabled: true,
                          shortcut: VimKeyboardSupport.remapClearShortcut,
                          storageKey: VimKeyboardSupport.escapeHotkeyKey)
        registeredCount = active.count - refused.count
    }

    private static var nextHotkeyID: UInt32 = 900

    func syncWithPreferences() {
        let defaults = UserDefaults.standard
        let enabled = AppFeature.vimKeyboard.isAvailable
            && defaults.bool(forKey: DefaultsKey.vimKeyboardEnabled)
        let shortcuts = VimKeyboardSupport.shortcuts(defaults: defaults)
        let active = VimKeyboardSupport.activeShortcuts(shortcuts)
        unusableActions = VimKeyboardSupport.assignments(shortcuts).filter { !$0.isUsable }

        if enabled {
            let refused = register(active)
            refusedActions = refused
            escapeHotkey.onPress = { [weak self] in self?.clearMapping(userInitiated: true) }
            escapeHotkey.sync(enabled: true,
                              shortcut: VimKeyboardSupport.remapClearShortcut,
                              storageKey: VimKeyboardSupport.escapeHotkeyKey)
            registeredCount = active.count - refused.count
            isRunning = true
        } else {
            unregisterAll()
            registeredCount = 0
            isRunning = false
        }
        syncMapping(enabled: enabled
                    && defaults.bool(forKey: DefaultsKey.vimKeyboardModifierRemapEnabled))
    }

    /// Force-stops everything regardless of preference. The keystrokes go; the
    /// modifier remap deliberately does not, because it is a property of the
    /// keyboard and not of this turn: the escape hatch and the switch own it.
    func suspend() {
        unregisterAll()
        registeredCount = 0
        isRunning = false
    }

    // MARK: - Registration

    /// Registers every usable row. Returns the rows macOS refused, in table
    /// order, so the page can say which rows are silent instead of leaving the
    /// user to discover one by pressing a key that does nothing.
    @discardableResult
    private func register(_ active: [(VimKeyboardAction, GlobalShortcut)]) -> [VimKeyboardAction] {
        var kept = Set<VimKeyboardAction>()
        var refused: [VimKeyboardAction] = []
        for (action, shortcut) in active {
            kept.insert(action)
            let hotkey = hotkeys[action] ?? QuickToolHotkey(id: Self.nextHotkeyID + UInt32(VimKeyboardAction.allCases.firstIndex(of: action) ?? 0))
            hotkeys[action] = hotkey
            hotkey.onPress = { [weak self] in self?.perform(action) }
            if !hotkey.sync(enabled: true, shortcut: shortcut,
                            storageKey: VimKeyboardSupport.storageKey(action)) {
                refused.append(action)
            }
        }
        for (action, hotkey) in hotkeys where !kept.contains(action) {
            hotkey.unregister()
            hotkeys[action] = nil
        }
        return refused
    }

    private func unregisterAll() {
        for hotkey in hotkeys.values { hotkey.unregister() }
        hotkeys.removeAll()
        escapeHotkey.unregister()
        refusedActions = []
        macroGeneration += 1
    }

    // MARK: - Acting

    /// The action's keystrokes, posted to the frontmost application.
    ///
    /// Secure input (a password field, a secure window, the login window)
    /// suppresses everything: macOS will not accept a synthetic keystroke while
    /// it is on, and a key that fires and does nothing, in the middle of a
    /// password, is a keystroke the user cannot see.
    private func perform(_ action: VimKeyboardAction) {
        guard isRunning else { return }
        guard SecureInputMonitor.shared.holder == .off else {
            isPausedForSecureInput = true
            return
        }
        isPausedForSecureInput = false
        // Carbon can register a global shortcut without Accessibility, but
        // macOS will not deliver the synthetic keystroke to the foreground app.
        // Ask through the app's existing permission flow rather than silently
        // making every registered shortcut appear broken.
        guard AXIsProcessTrusted() else {
            Permissions.shared.requestAccessibility()
            return
        }
        guard let binding = VimKeyboardSupport.binding(for: action) else { return }
        switch binding.output {
        case .stroke(let stroke):
            post(stroke)
        case .strokes(let strokes):
            for stroke in strokes { post(stroke) }
        case .character(let text):
            postCharacters(text)
        case .macro(let strokes):
            runMacro(strokes)
        }
    }

    private func post(_ stroke: VimKeyStroke) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(keyboardEventSource: source,
                                 virtualKey: CGKeyCode(stroke.keyCode),
                                 keyDown: true),
              let up = CGEvent(keyboardEventSource: source,
                               virtualKey: CGKeyCode(stroke.keyCode),
                               keyDown: false) else { return }
        // No forced character string: a string on a shortcut event breaks the
        // menu key-equivalent dispatch of the target application, so the key
        // would arrive and do nothing. Navigation and keypad keys also need
        // their native Fn/numeric-pad flags; modifiers alone make many of the
        // emitted arrow and navigation keystrokes indistinguishable from the
        // wrong physical key to the receiving application.
        let flags = GlobalShortcut(keyCode: stroke.keyCode,
                                   modifiers: stroke.modifiers).syntheticEventFlags
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    /// Types text, the original's `keyStrokes`: the characters of the
    /// character actions are typed, not keystroked, which is why they arrive
    /// correctly on a layout that needs Option for them.
    ///
    /// Both events go out with the modifiers cleared. They are built from a HID
    /// system state source, which seeds an event's flags from the keyboard as it
    /// stands at that instant, and at that instant the movement key that fired
    /// the row is still under a finger: Control, or Caps Lock with the remap on,
    /// plus Shift on the shifted rows. A character left carrying that state
    /// reaches the target as Control+`&`, and a Cocoa text view reads a
    /// control-modified letter as a key-binding chord with no insertion, so the
    /// row fires, the hotkey answers, and the field takes nothing. The keystroke
    /// paths set their flags from the stroke they emit and so never inherit it.
    private func postCharacters(_ text: String) {
        let source = CGEventSource(stateID: .hidSystemState)
        for scalar in text.unicodeScalars {
            var utf16 = Array(String(scalar).utf16)
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true)
            else { continue }
            down.flags = []
            down.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
            down.post(tap: .cghidEventTap)
            guard let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
            else { continue }
            // Cleared here too: the keyDown just posted updated the source's
            // state, so the keyUp is seeded from it.
            up.flags = []
            up.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
            up.post(tap: .cghidEventTap)
        }
    }

    /// The timed sequence, one step every 0.06 s, as the original chains it.
    /// Posting a macro in one frame lands as a single event in most
    /// applications, which is the first step and nothing after it.
    private func runMacro(_ strokes: [VimKeyStroke]) {
        macroGeneration += 1
        let generation = macroGeneration
        for (index, stroke) in strokes.enumerated() {
            DispatchQueue.main.asyncAfter(
                deadline: .now() + VimKeyboardSupport.macroStepDelay * Double(index + 1)
            ) { [weak self] in
                guard let self, self.macroGeneration == generation, self.isRunning else { return }
                self.post(stroke)
            }
        }
    }

    // MARK: - The modifier remap

    private func syncMapping(enabled: Bool) {
        mappingGeneration += 1
        let generation = mappingGeneration
        mappingQueue.async { [weak self] in
            guard let self else { return }
            if enabled {
                self.applyMapping(generation: generation)
            } else {
                self.removeMapping(generation: generation)
            }
        }
    }

    private func applyMapping(generation: Int) {
        guard generation == mappingGeneration else { return }
        let report = runHID(["property", "--matching", "keyboard",
                             "--get", VimKeyboardSupport.mappingProperty])
        guard report.status == 0 else {
            publish(generation: generation) { self.mappingFailure = .systemRefused }
            return
        }
        // hidutil reports a separate UserKeyMapping table for each keyboard.
        // Only proceed when every matched keyboard has the same external table;
        // merging them would silently copy one device's mappings to another.
        guard let existing = SuperKeySupport.consistentMappings(
            report.output,
            property: VimKeyboardSupport.mappingProperty
        ) else {
            publish(generation: generation) { self.mappingFailure = .foreignMapping }
            return
        }
        // Preserve mappings owned by other tools/features, but refuse to take
        // over any of the four source keys this remap needs.
        if VimKeyboardSupport.hasMappingConflict(existing) {
            publish(generation: generation) { self.mappingFailure = .foreignMapping }
            return
        }
        let wanted = VimKeyboardSupport.mappingsWithOurs(existing)
        guard runHID(["property", "--matching", "keyboard",
                      "--set", VimKeyboardSupport.mappingArgument(wanted)]).status == 0 else {
            publish(generation: generation) { self.mappingFailure = .systemRefused }
            return
        }
        let readback = runHID(["property", "--matching", "keyboard",
                               "--get", VimKeyboardSupport.mappingProperty])
        guard generation == mappingGeneration, readback.status == 0,
              SuperKeySupport.mappingReportConfirms(readback.output, expected: wanted)
        else {
            publish(generation: generation) { self.mappingFailure = .systemRefused }
            return
        }
        publish(generation: generation) {
            self.mappingFailure = nil
            self.isMappingApplied = true
        }
    }

    private func removeMapping(generation: Int) {
        guard generation == mappingGeneration else { return }
        let report = runHID(["property", "--matching", "keyboard",
                             "--get", VimKeyboardSupport.mappingProperty])
        guard report.status == 0 else {
            publish(generation: generation) { self.mappingFailure = .systemRefused }
            return
        }
        guard let existing = SuperKeySupport.consistentMappings(
            report.output,
            property: VimKeyboardSupport.mappingProperty
        ) else {
            publish(generation: generation) { self.mappingFailure = .foreignMapping }
            return
        }
        let kept = VimKeyboardSupport.mappingsAfterRemovingOurs(existing)
        if VimKeyboardSupport.mappingsMatch(existing, kept) {
            publish(generation: generation) {
                self.isMappingApplied = false
                self.mappingFailure = nil
            }
            return
        }
        guard runHID(["property", "--matching", "keyboard",
                      "--set", VimKeyboardSupport.mappingArgument(kept)]).status == 0 else {
            publish(generation: generation) { self.mappingFailure = .systemRefused }
            return
        }
        let readback = runHID(["property", "--matching", "keyboard",
                               "--get", VimKeyboardSupport.mappingProperty])
        guard readback.status == 0,
              SuperKeySupport.mappingReportConfirms(readback.output, expected: kept)
        else {
            publish(generation: generation) { self.mappingFailure = .systemRefused }
            return
        }
        publish(generation: generation) {
            self.isMappingApplied = false
            self.mappingFailure = nil
        }
    }

    /// The escape hatch, the original's key. It removes only this feature's
    /// entries, so another writer's mapping survives being handed the keyboard
    /// back.
    private func clearMapping(userInitiated: Bool) {
        UserDefaults.standard.set(false, forKey: DefaultsKey.vimKeyboardModifierRemapEnabled)
        mappingGeneration += 1
        let generation = mappingGeneration
        mappingQueue.async { [weak self] in
            self?.removeMapping(generation: generation)
        }
        if userInitiated {
            Notifier.post(title: FeatureStrings.vimKeyboard(L10n.shared.language).mappingClearedTitle,
                          body: FeatureStrings.vimKeyboard(L10n.shared.language).mappingClearedBody)
        }
    }

    private func publish(generation: Int, _ change: @escaping () -> Void) {
        guard generation == mappingGeneration else { return }
        DispatchQueue.main.async {
            guard generation == self.mappingGeneration else { return }
            change()
        }
    }

    private func runHID(_ arguments: [String]) -> (status: Int32, output: String) {
        let result = BoundedProcessRunner.run("/usr/bin/hidutil", arguments,
                                              timeout: 3,
                                              maxOutputBytes: 4 * 1024 * 1024)
        return (result.status, String(decoding: result.output, as: UTF8.self))
    }
}

enum VimKeyboardMappingFailure: Equatable {
    /// Another tool owns the keyboard mapping, and this feature does not write
    /// over a table it does not own.
    case foreignMapping
    /// The system refused the read, the write, or the readback.
    case systemRefused
}
