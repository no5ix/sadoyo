// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// The Vim-like global keyboard: a flat hotkey layer over the whole system,
/// plus the optional HID remap that makes Caps Lock the movement key.
///
/// The hotkeys are one keyboard event tap that matches the exact modifier set
/// and key of each binding and answers it with the keystroke the original sent,
/// swallowing the original press so the application never sees Control+H as
/// well as receiving the left arrow. It is one tap for all 49 bindings: a
/// Carbon hotkey per binding would be 49 registrations that could silently
/// collide with the shortcuts already on the machine.
///
/// The remap is separate and off by default. It permutes the left-hand
/// modifiers for every app on the Mac and lasts until it is cleared, so it is
/// its own switch, it refuses to touch a source something else has already
/// mapped, and it clears itself on the next launch if the process died while
/// the mapping was up.
final class VimKeyboardService: ObservableObject {
    static let shared = VimKeyboardService()

    @Published private(set) var isRunning = false
    /// Set when the remap could not be applied, so Settings can say why instead
    /// of leaving the user wondering why Caps Lock is not their movement key.
    @Published private(set) var remapFailure: VimRemapFailure?

    enum VimRemapFailure: Equatable {
        /// Caps Lock or one of the left modifiers is already mapped by another
        /// feature or by System Settings; this feature will not overwrite it.
        case conflict
        /// The system refused the mapping change.
        case systemRefused
    }

    private let lifecycleLock = NSLock()
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var tapThread: Thread?
    private var tapRunLoop: CFRunLoop?
    private var shouldStopTapThread = false
    private var lifecycleGeneration: UInt = 0
    private var remapApplied = false

    private let hidutilPath = "/usr/bin/hidutil"
    private let keyboardMatch = "keyboard"
    private let mappingProperty = "UserKeyMapping"
    private let remapQueue = DispatchQueue(label: "com.vorssaint.vim-keyboard-remap")
    private let macroQueue = DispatchQueue(label: "com.vorssaint.vim-keyboard-macro", qos: .userInteractive)

    private init() {}

    // MARK: - Preferences

    func syncWithPreferences() {
        let enabled = AppFeature.vimKeyboard.isAvailable
            && UserDefaults.standard.bool(forKey: DefaultsKey.vimKeyboardEnabled)
        let remapWanted = enabled
            && UserDefaults.standard.bool(forKey: DefaultsKey.vimKeyboardModifierRemapEnabled)
        if enabled {
            start()
        } else {
            stop()
        }
        // The remap is reconciled whether or not the tap runs, so turning the
        // switch off always takes the mapping back down.
        remapQueue.async { [weak self] in
            self?.reconcileRemap(wanted: remapWanted)
        }
    }

    /// Force-stops regardless of preference: Cleaning Mode and the permission
    /// reset must not leave a tap swallowing keystrokes.
    func suspend() { stop() }

    // MARK: - The tap

    private func start() {
        lifecycleLock.withLock {
            lifecycleGeneration &+= 1
            guard tapThread == nil else { return }
            shouldStopTapThread = false
        }
        let thread = Thread { [weak self] in self?.runTap() }
        thread.name = "Vorssaint Vim Keyboard"
        thread.qualityOfService = .userInteractive
        lifecycleLock.withLock { tapThread = thread }
        thread.start()
    }

    private func runTap() {
        let runLoop = CFRunLoopGetCurrent()
        lifecycleLock.withLock { tapRunLoop = runLoop }
        let shouldStopBefore = lifecycleLock.withLock { shouldStopTapThread }
        guard !shouldStopBefore else { clearTapThread(); return }

        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
            | CGEventMask(1 << CGEventType.keyUp.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let service = Unmanaged<VimKeyboardService>.fromOpaque(userInfo).takeUnretainedValue()
                return service.handle(type: type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            clearTapThread()
            publishRunning(false)
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        lifecycleLock.withLock {
            self.tap = tap
            self.runLoopSource = source
        }
        CFRunLoopAddSource(runLoop, source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        let shouldStop = lifecycleLock.withLock { shouldStopTapThread }
        if shouldStop {
            CGEvent.tapEnable(tap: tap, enable: false)
        } else {
            publishRunning(true)
            CFRunLoopRun()
        }

        CGEvent.tapEnable(tap: tap, enable: false)
        CFRunLoopRemoveSource(runLoop, source, .commonModes)
        CFMachPortInvalidate(tap)
        let restart = clearTapThread()
        if restart { start() } else { publishRunning(false) }
    }

    private func clearTapThread() -> Bool {
        lifecycleLock.withLock {
            tap = nil
            runLoopSource = nil
            tapThread = nil
            tapRunLoop = nil
            shouldStopTapThread = false
            return false
        }
    }

    private func stop() {
        let (port, source, runLoop) = lifecycleLock.withLock { () -> (CFMachPort?, CFRunLoopSource?, CFRunLoop?) in
            shouldStopTapThread = true
            let current = (tap, runLoopSource, tapRunLoop)
            return current
        }
        if let port { CGEvent.tapEnable(tap: port, enable: false) }
        if let source, let runLoop {
            CFRunLoopRemoveSource(runLoop, source, .commonModes)
            CFRunLoopStop(runLoop)
        }
        publishRunning(false)
    }

    private func publishRunning(_ running: Bool) {
        DispatchQueue.main.async { [weak self] in
            self?.isRunning = running
        }
    }

    // MARK: - The HID remap

    /// Brings the mapping in line with the switch: apply it when wanted and not
    /// yet up, take it down when not wanted, and clear a mapping left behind by
    /// a process that died while it was applied.
    private func reconcileRemap(wanted: Bool) {
        let markerSaysApplied = UserDefaults.standard.bool(forKey: DefaultsKey.vimKeyboardRemapApplied)
        if markerSaysApplied, !remapApplied {
            // A previous run died with the mapping up. Clear it before anything
            // else, so the keyboard is never left permuted by a dead process.
            clearRemapNow()
        }
        if wanted {
            guard !remapApplied else { return }
            applyRemapNow()
        } else if remapApplied || markerSaysApplied {
            clearRemapNow()
        }
    }

    /// The virtual key codes this feature maps, as HID usages. Kept as a set so
    /// a source another feature already owns can be recognised and left alone.
    private static let remapSources: Set<UInt64> = Set(VimKeyboardSupport.remapPairs.map { $0.source })

    private func applyRemapNow() {
        let existing = readExistingMappings()
        // Refuse to overwrite a source something else has mapped. A mapping this
        // feature applied before is recognised by the marker and is replaced;
        // anything else on these sources belongs to Super Key, System Settings
        // or the user, and is never silently displaced.
        let ownedPreviously = UserDefaults.standard.bool(forKey: DefaultsKey.vimKeyboardRemapApplied)
        let conflicts = existing.contains { pair in
            Self.remapSources.contains(pair.source)
                && !(ownedPreviously && VimKeyboardSupport.remapPairs.contains(where: { $0.source == pair.source && $0.destination == pair.destination }))
        }
        guard !conflicts else {
            publishRemapFailure(.conflict)
            return
        }
        let merged = existing.filter { !Self.remapSources.contains($0.source) }
            + VimKeyboardSupport.remapPairs.map {
                VimKeyboardSupport.MappingPair(source: $0.source, destination: $0.destination)
            }
        guard setMappings(merged) else {
            publishRemapFailure(.systemRefused)
            return
        }
        remapApplied = true
        UserDefaults.standard.set(true, forKey: DefaultsKey.vimKeyboardRemapApplied)
        publishRemapFailure(nil)
    }

    private func clearRemapNow() {
        let existing = readExistingMappings()
        let remaining = existing.filter { !Self.remapSources.contains($0.source) }
        if !remaining.isEmpty || !existing.isEmpty {
            // Only rewrite when something was actually removed, so a clear never
            // touches a mapping it does not own.
            _ = setMappings(remaining)
        }
        remapApplied = false
        UserDefaults.standard.set(false, forKey: DefaultsKey.vimKeyboardRemapApplied)
        publishRemapFailure(nil)
    }

    private func publishRemapFailure(_ failure: VimRemapFailure?) {
        DispatchQueue.main.async { [weak self] in self?.remapFailure = failure }
    }

    // MARK: - hidutil

    private func readExistingMappings() -> [VimKeyboardSupport.MappingPair] {
        let report = Shell.run(hidutilPath, ["property", "--matching", keyboardMatch, "--get", mappingProperty])
        guard report.status == 0 else { return [] }
        return VimKeyboardSupport.parseMappings(report.output)
    }

    private func setMappings(_ pairs: [VimKeyboardSupport.MappingPair]) -> Bool {
        let argument = VimKeyboardSupport.mappingArgument(pairs)
        let write = Shell.run(hidutilPath, ["property", "--matching", keyboardMatch, "--set", argument])
        guard write.status == 0 else { return false }
        // Read back: a write that the system accepted but did not keep (a
        // keyboard that arrived without the mapping) must not read as applied.
        let readback = readExistingMappings()
        return pairs.allSatisfy { kept in readback.contains(kept) }
    }

    // MARK: - The callback (tap thread)

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            let current = lifecycleLock.withLock { shouldStopTapThread ? nil : tap }
            if SessionActivity.shared.isActive, AXIsProcessTrusted(), let current {
                CGEvent.tapEnable(tap: current, enable: true)
            } else if current != nil {
                DispatchQueue.main.async { [weak self] in self?.syncWithPreferences() }
            }
            return Unmanaged.passUnretained(event)
        }

        // Keys this app posts (a macro step, a retyped snippet) are not a
        // binding to answer again.
        guard type == .keyDown || type == .keyUp, !OwnKeyEvent.isPosted(event) else {
            return Unmanaged.passUnretained(event)
        }
        let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags
        guard let binding = VimKeyboardSupport.binding(matching: flags, keyCode: keyCode) else {
            return Unmanaged.passUnretained(event)
        }

        switch binding.action {
        case .clearRemap:
            // The escape hatch works even with the tap's feature switch off in
            // spirit: it always takes the remap back down.
            remapQueue.async { [weak self] in self?.clearRemapNow() }
        case .keyStroke(let key, let modifiers):
            Self.postKey(key, modifiers: modifiers)
        case .type(let text):
            Self.postText(text)
        case .macro(let steps):
            runMacro(steps)
        }

        // The original press is swallowed: the application gets the answer, not
        // the Control+H that triggered it. The matching key-up is swallowed too,
        // so no stray release reaches the application.
        return nil
    }

    private func runMacro(_ steps: [VimKeyboardSupport.MacroStep]) {
        macroQueue.async { [weak self] in
            guard let self else { return }
            for step in steps {
                if step.delayBefore > 0 {
                    Thread.sleep(forTimeInterval: step.delayBefore)
                }
                // A stop mid-macro must not keep posting into an app the user
                // has moved on from.
                guard self.lifecycleLock.withLock({ self.tap != nil || self.isRunning }) else { return }
                Self.postKey(step.keyCode, modifiers: step.modifiers)
            }
        }
    }

    // MARK: - Posting keystrokes

    /// Sends one keystroke the way the original's `keyStroke` did: a press and
    /// a release with the modifier set, marked as this app's so the tap (and
    /// every other tap in the app) recognises it and does not answer it again.
    static func postKey(_ keyCode: CGKeyCode, modifiers: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else { return }
        // No forced Unicode string on a shortcut: it breaks menu key-equivalent
        // dispatch in the target app.
        down.flags = modifiers
        up.flags = modifiers
        mark(down)
        mark(up)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    /// Types a literal character the way `keyStrokes` did.
    static func postText(_ text: String) {
        let source = CGEventSource(stateID: .hidSystemState)
        for scalar in text.unicodeScalars {
            var utf16 = UTF16Char(scalar.value)
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
            else { continue }
            down.keyboardSetUnicodeString(stringLength: 1, unicodeString: &utf16)
            up.keyboardSetUnicodeString(stringLength: 1, unicodeString: &utf16)
            mark(down)
            mark(up)
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }

    private static func mark(_ event: CGEvent) {
        event.setIntegerValueField(.eventSourceUserData, value: OwnKeyEvent.vimKeyboardMarker)
        event.setIntegerValueField(.eventSourceUnixProcessID, value: Int64(getpid()))
    }
}
