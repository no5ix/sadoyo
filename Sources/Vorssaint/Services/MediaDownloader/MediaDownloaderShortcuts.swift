// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import Foundation

/// An in-window key combination, as the ported MediaDownloader window
/// records and matches it. The shape is the standalone app's HotKeyShortcut:
/// a key code plus the four shortcut modifiers, shown as key caps.
struct MediaDownloaderKeyShortcut: Codable, Equatable {
    let keyCode: UInt16
    let modifierRawValue: UInt

    init(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) {
        self.keyCode = keyCode
        modifierRawValue = modifiers.shortcutModifiers.rawValue
    }

    var modifiers: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: modifierRawValue).shortcutModifiers
    }

    func matches(_ event: NSEvent) -> Bool {
        event.keyCode == keyCode && event.modifierFlags.shortcutModifiers == modifiers
    }

    var displayText: String {
        let key = Self.keyDisplayName(for: keyCode)
        let prefix = [
            modifiers.contains(.control) ? "⌃" : nil,
            modifiers.contains(.option) ? "⌥" : nil,
            modifiers.contains(.shift) ? "⇧" : nil,
            modifiers.contains(.command) ? "⌘" : nil
        ]
        .compactMap { $0 }
        .joined(separator: " ")

        return prefix.isEmpty ? key : "\(prefix) \(key)"
    }

    private static func keyDisplayName(for keyCode: UInt16) -> String {
        switch keyCode {
        case 36, 76:
            return "↩"
        case 49:
            return "Space"
        case 48:
            return "Tab"
        case 51:
            return "Delete"
        case 53:
            return "Esc"
        case 0:
            return "A"
        case 1:
            return "S"
        case 2:
            return "D"
        case 3:
            return "F"
        case 4:
            return "H"
        case 5:
            return "G"
        case 6:
            return "Z"
        case 7:
            return "X"
        case 8:
            return "C"
        case 9:
            return "V"
        case 11:
            return "B"
        case 12:
            return "Q"
        case 13:
            return "W"
        case 14:
            return "E"
        case 15:
            return "R"
        case 16:
            return "Y"
        case 17:
            return "T"
        case 18:
            return "1"
        case 19:
            return "2"
        case 20:
            return "3"
        case 21:
            return "4"
        case 22:
            return "6"
        case 23:
            return "5"
        case 25:
            return "9"
        case 26:
            return "7"
        case 28:
            return "8"
        case 29:
            return "0"
        case 31:
            return "O"
        case 32:
            return "U"
        case 34:
            return "I"
        case 35:
            return "P"
        case 37:
            return "L"
        case 38:
            return "J"
        case 40:
            return "K"
        case 45:
            return "N"
        case 46:
            return "M"
        default:
            return "Key \(keyCode)"
        }
    }
}

extension NSEvent.ModifierFlags {
    var shortcutModifiers: NSEvent.ModifierFlags {
        intersection([.command, .shift, .option, .control])
    }
}

/// The two shortcuts the download window answers while it is focused.
/// The standalone app's third shortcut (activate app) is the feature's
/// GlobalShortcut show-window key in Sadoyo.
enum MediaDownloaderWindowShortcut: String, CaseIterable {
    case copy
    case openTrim

    var defaultsKey: String {
        switch self {
        case .copy: return DefaultsKey.mediaDownloaderCopyShortcut
        case .openTrim: return DefaultsKey.mediaDownloaderTrimShortcut
        }
    }

    var defaultShortcut: MediaDownloaderKeyShortcut {
        switch self {
        case .copy:
            return MediaDownloaderKeyShortcut(keyCode: 36, modifiers: [])
        case .openTrim:
            return MediaDownloaderKeyShortcut(keyCode: 36, modifiers: [.command])
        }
    }
}

extension Notification.Name {
    /// Posted when any of the feature's three shortcuts is recorded, so the
    /// live window and the global registration re-read them.
    static let mediaDownloaderShortcutsDidChange = Notification.Name("SadoyoMediaDownloaderShortcutsDidChange")
}

/// The GlobalShortcut matching the ported window needs: a key code and the
/// four shortcut modifiers, straight off a focused NSEvent.
extension GlobalShortcut {
    func matches(nsevent event: NSEvent) -> Bool {
        Int64(event.keyCode) == keyCode
            && GlobalShortcutModifiers(eventFlags: event.modifierFlags.shortcutModifiers) == modifiers
    }
}

/// The global show-window shortcut, registered through Carbon the way every
/// Sadoyo feature registers one: on the event dispatcher target, with a
/// unique four-character signature, answering `eventNotHandledErr` for
/// foreign hotkeys so the dispatcher keeps walking the handler chain.
/// The event plumbing is the ported app's GlobalHotKeyManager.
final class MediaDownloaderGlobalHotKey {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
    }

    deinit {
        unregister()
    }

    func register(_ shortcut: GlobalShortcut) {
        unregister()

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let handlerStatus = InstallEventHandler(
            GetEventDispatcherTarget(),
            { _, event, userData in
                guard let userData else {
                    return OSStatus(eventNotHandledErr)
                }

                var hotKeyID = EventHotKeyID()
                if let event {
                    GetEventParameter(
                        event,
                        EventParamName(kEventParamDirectObject),
                        EventParamType(typeEventHotKeyID),
                        nil,
                        MemoryLayout<EventHotKeyID>.size,
                        nil,
                        &hotKeyID
                    )
                }

                guard hotKeyID.signature == MediaDownloaderGlobalHotKey.hotKeySignature,
                      hotKeyID.id == MediaDownloaderGlobalHotKey.hotKeyID else {
                    return OSStatus(eventNotHandledErr)
                }

                let manager = Unmanaged<MediaDownloaderGlobalHotKey>
                    .fromOpaque(userData)
                    .takeUnretainedValue()

                DispatchQueue.main.async {
                    manager.action()
                }

                return noErr
            },
            1,
            &eventSpec,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandlerRef
        )

        guard handlerStatus == noErr else {
            NSLog("Media Downloader: failed to install global hotkey handler: \(handlerStatus)")
            return
        }

        let hotKeyID = EventHotKeyID(
            signature: Self.hotKeySignature,
            id: Self.hotKeyID
        )

        let hotKeyStatus = RegisterEventHotKey(
            shortcut.carbonKeyCode,
            shortcut.carbonModifiers,
            hotKeyID,
            GetEventDispatcherTarget(),
            0,
            &hotKeyRef
        )

        if hotKeyStatus != noErr {
            NSLog("Media Downloader: failed to register show-window shortcut \(shortcut.displayString): \(hotKeyStatus)")
            removeEventHandler()
        }
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }

        removeEventHandler()
    }

    private func removeEventHandler() {
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    private static let hotKeyID: UInt32 = 1
    private static let hotKeySignature: OSType = {
        let scalars = Array("MDLR".unicodeScalars).map(\.value)
        return scalars.reduce(0) { ($0 << 8) + OSType($1) }
    }()
}
