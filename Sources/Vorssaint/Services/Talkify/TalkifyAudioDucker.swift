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
///
/// The CoreAudio property calls are round trips to the audio driver: on a USB
/// or Bluetooth output they can hold the calling thread for tens of
/// milliseconds. Direct Dictation restores its duck in the same turn that
/// installs the island's closing spring, on the thread that spring's material
/// follows and its settle is answered, so the device work is handed to
/// `schedule` and runs off the caller. The volume written is the volume this
/// session last applied, and ducking and restoring keep their order.
final class TalkifyAudioDuckingSession: @unchecked Sendable {
    /// One serial queue for every device reading and writing, so a restore
    /// asked for by a finished session is answered before the next session's
    /// duck is applied.
    private static let driverQueue = DispatchQueue(label: "com.sadoyo.talkify.audio-ducking", qos: .utility)

    private let lock = NSLock()
    private let schedule: (@escaping () -> Void) -> Void
    private let drain: () -> Void
    private let defaultDevice: () -> AudioDeviceID?
    private let readVolume: (AudioDeviceID) -> Float?
    private let writeVolume: (AudioDeviceID, Float) -> Bool
    private var ducked: (device: AudioDeviceID, original: Float, applied: Float)?
    private var closed = false

    init(
        defaultDevice: @escaping () -> AudioDeviceID? = TalkifyAudioDucker.defaultOutputDevice,
        readVolume: @escaping (AudioDeviceID) -> Float? = TalkifyAudioDucker.volume(of:),
        writeVolume: @escaping (AudioDeviceID, Float) -> Bool = { device, value in
            TalkifyAudioDucker.setVolume(value, of: device)
        },
        schedule: @escaping (@escaping () -> Void) -> Void = { work in
            TalkifyAudioDuckingSession.driverQueue.async(execute: work)
        },
        drain: @escaping () -> Void = { TalkifyAudioDuckingSession.driverQueue.sync { } }
    ) {
        self.defaultDevice = defaultDevice
        self.readVolume = readVolume
        self.writeVolume = writeVolume
        self.schedule = schedule
        self.drain = drain
    }

    var isDucked: Bool {
        lock.lock(); defer { lock.unlock() }
        return ducked != nil
    }

    func duck(to fraction: Float = TalkifyAudioDucker.duckedFraction) {
        schedule { [self] in
            guard let device = defaultDevice(), let current = readVolume(device), current > 0 else { return }
            let target = current * min(max(fraction, 0), 1)
            lock.lock()
            // Claimed here so a session that ended before this ran cannot
            // lower a volume its own restore has already put back, and a session
            // that has closed never ducks at all.
            let claims = !closed && ducked == nil
            lock.unlock()
            guard claims, writeVolume(device, target) else { return }
            lock.lock()
            ducked = (device, current, target)
            lock.unlock()
        }
    }

    func restore() { schedule { [self] in restoreNow() } }

    /// Ends the session for good, answering the device on the calling thread.
    /// A duck belongs to a session: work a queue still holds for it is refused
    /// from here, and the work already queued is emptied on this thread before
    /// the volume is answered. A duck that lands after the restore is a volume
    /// left low for every app that outlives the process, and a process that is
    /// ending cannot wait for a queue that never runs again.
    func close() {
        lock.lock()
        closed = true
        lock.unlock()
        drain()
        restoreNow()
    }

    /// Restores on the calling thread. A process that is ending cannot wait
    /// for a queue: a volume left low outlives the process that lowered it, so
    /// the duck of a session ended by termination is answered here.
    func restoreNow() {
        lock.lock()
        let ducked = self.ducked
        self.ducked = nil
        lock.unlock()
        guard let ducked, let current = readVolume(ducked.device),
              abs(current - ducked.applied) < 0.001 else { return }
        _ = writeVolume(ducked.device, ducked.original)
    }
}
