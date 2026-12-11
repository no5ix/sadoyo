// Adapted from Talkify by Tornike Gomareli.
// Copyright (c) 2026 Tornike Gomareli. Licensed under the MIT License.
// See ThirdPartyNotices/Talkify-MIT-LICENSE.

import CoreAudio
import Foundation

/// Lowers the current output device while Direct Dictation listens and restores
/// it only if the user has not changed the volume in the meantime.
enum TalkifyAudioDucker {
    static let duckedFraction: Float = 0.2

    static func defaultOutputDevice() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID
        )
        guard status == noErr, deviceID != kAudioObjectUnknown else { return nil }
        return deviceID
    }

    private static func volumeAddress() -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    static func volume(of device: AudioDeviceID) -> Float? {
        var address = volumeAddress()
        guard AudioObjectHasProperty(device, &address) else { return nil }
        var value = Float(0)
        var size = UInt32(MemoryLayout<Float>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else {
            return nil
        }
        return value
    }

    @discardableResult
    static func setVolume(_ value: Float, of device: AudioDeviceID) -> Bool {
        var address = volumeAddress()
        guard AudioObjectHasProperty(device, &address) else { return false }
        var settable = DarwinBoolean(false)
        guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr,
              settable.boolValue else { return false }
        var value = min(max(value, 0), 1)
        let size = UInt32(MemoryLayout<Float>.size)
        return AudioObjectSetPropertyData(device, &address, 0, nil, size, &value) == noErr
    }
}

/// A single owned duck. The device is captured at start because the default
/// output can change while dictation is active.
@MainActor
final class TalkifyAudioDuckingSession {
    private var ducked: (device: AudioDeviceID, original: Float, applied: Float)?

    private let defaultDevice: () -> AudioDeviceID?
    private let readVolume: (AudioDeviceID) -> Float?
    private let writeVolume: (AudioDeviceID, Float) -> Bool

    init(
        defaultDevice: @escaping () -> AudioDeviceID? = TalkifyAudioDucker.defaultOutputDevice,
        readVolume: @escaping (AudioDeviceID) -> Float? = TalkifyAudioDucker.volume(of:),
        writeVolume: @escaping (AudioDeviceID, Float) -> Bool = { device, value in
            TalkifyAudioDucker.setVolume(value, of: device)
        }
    ) {
        self.defaultDevice = defaultDevice
        self.readVolume = readVolume
        self.writeVolume = writeVolume
    }

    var isDucked: Bool { ducked != nil }

    func duck(to fraction: Float = TalkifyAudioDucker.duckedFraction) {
        guard ducked == nil,
              let device = defaultDevice(),
              let current = readVolume(device),
              current > 0 else { return }
        let target = current * min(max(fraction, 0), 1)
        guard writeVolume(device, target) else { return }
        ducked = (device, current, target)
    }

    func restore() {
        guard let ducked else { return }
        self.ducked = nil
        guard let current = readVolume(ducked.device),
              abs(current - ducked.applied) < 0.001 else { return }
        _ = writeVolume(ducked.original, of: ducked.device)
    }
}
