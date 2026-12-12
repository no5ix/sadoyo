// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Carbon.HIToolbox
import Foundation

/// Temporarily reserves the unmodified arrow keys while a dictation session
/// with Prompt Shaping is active. Carbon hotkeys consume only those two keys;
/// no additional CGEvent tap is installed.
@MainActor
final class TalkifyPromptArrowHotkeys {
    var onPrevious: (() -> Void)?
    var onNext: (() -> Void)?

    private static let signature: OSType = 0x54414C4B // 'TALK'
    private var eventHandler: EventHandlerRef?
    private var previous: EventHotKeyRef?
    private var next: EventHotKeyRef?

    @discardableResult
    func setEnabled(_ enabled: Bool) -> Bool {
        guard enabled else {
            stop()
            return true
        }
        if previous != nil, next != nil { return true }
        stop()
        guard installHandler() else { stop(); return false }

        let previousID = EventHotKeyID(signature: Self.signature, id: 1)
        let nextID = EventHotKeyID(signature: Self.signature, id: 2)
        var previousRef: EventHotKeyRef?
        var nextRef: EventHotKeyRef?
        let previousStatus = RegisterEventHotKey(
            UInt32(kVK_LeftArrow), 0, previousID, GetEventDispatcherTarget(), 0, &previousRef
        )
        let nextStatus = RegisterEventHotKey(
            UInt32(kVK_RightArrow), 0, nextID, GetEventDispatcherTarget(), 0, &nextRef
        )
        guard previousStatus == noErr, nextStatus == noErr,
              let previousRef, let nextRef else {
            if let previousRef { UnregisterEventHotKey(previousRef) }
            if let nextRef { UnregisterEventHotKey(nextRef) }
            stop()
            return false
        }
        previous = previousRef
        next = nextRef
        return true
    }

    func stop() {
        if let previous { UnregisterEventHotKey(previous) }
        if let next { UnregisterEventHotKey(next) }
        previous = nil
        next = nil
        if let eventHandler {
            RemoveEventHandler(eventHandler)
        }
        eventHandler = nil
    }

    @discardableResult
    private func installHandler() -> Bool {
        guard eventHandler == nil else { return true }
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let status = InstallEventHandler(
            GetEventDispatcherTarget(),
            { _, event, userData -> OSStatus in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &id
                )
                guard status == noErr, id.signature == TalkifyPromptArrowHotkeys.signature else {
                    return OSStatus(eventNotHandledErr)
                }
                let owner = Unmanaged<TalkifyPromptArrowHotkeys>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async {
                    if id.id == 1 { owner.onPrevious?() }
                    if id.id == 2 { owner.onNext?() }
                }
                return noErr
            },
            1,
            &spec,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandler
        )
        return status == noErr && eventHandler != nil
    }
}
