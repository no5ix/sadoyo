// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import AudioToolbox
import CoreAudio
import Foundation

/// One application's own output volume, on every output device carrying it.
///
/// The original set Spotify's volume through Spotify's own scripting
/// (`sound volume`), which exists only because Spotify implements it, and which
/// moves the slider in Spotify's window. This writes the same thing where macOS
/// keeps it: the per-application volume the Sound control panel and every mixer
/// are built on, addressed by the process, on the device playing it. No
/// scripting, no AppleScript timeout, no dependence on a player that chooses to
/// publish a volume property.
///
/// Nothing here reaches the device's own volume: muting Spotify must not mute
/// the Mac. When a process has no per-application object on any output device
/// the answer is "no", and the caller leaves the audio alone.
enum SpotifyAppVolume {
    /// The selector that translates a process id into the process's own audio
    /// object on a device: the four-character code `auid`, the selector the
    /// Sound control panel uses, and not in the SDK headers.
    private static let createAudioTypeID: AudioObjectPropertySelector = 0x61756964 // 'auid'

    /// `kAudioHardwareServiceDeviceProperty_VirtualMainVolume` addressed at the
    /// process's audio object, which is the element the mixer's slider writes.
    private static let volumeSelector: AudioObjectPropertySelector =
        kAudioHardwareServiceDeviceProperty_VirtualMainVolume

    /// Below this, the player is silent. A write of 0 and a reading of 0.001
    /// mean the same thing to a listener, and treating them differently makes a
    /// mute look like it failed when the slider is at zero.
    static let audibleFloor: Double = 0.005

    /// The process's current output volume, 0...1, or `nil` when the process
    /// has no per-application volume anywhere: not running, not producing
    /// audio, or on a device that does not expose one.
    static func volume(forPID pid: pid_t) -> Double? {
        var readings: [Float32] = []
        for device in outputDevices() {
            guard let object = audioObject(forPID: pid, on: device),
                  let value = readVolume(on: device, object: object) else { continue }
            readings.append(value)
        }
        guard !readings.isEmpty else { return nil }
        // A process is heard on one device at a time; where it is heard on
        // more than one, the loudest is the one a listener is hearing.
        return Double(readings.map { min(1, max(0, $0)) }.max() ?? 0)
    }

    /// Writes the volume on every output device carrying the process, and says
    /// whether any device accepted it, so a caller can tell "silenced" from
    /// "there was nothing to silence".
    @discardableResult
    static func setVolume(_ volume: Double, forPID pid: pid_t) -> Bool {
        guard volume.isFinite else { return false }
        let value = Float32(min(1, max(0, volume)))
        var written = false
        for device in outputDevices() {
            guard let object = audioObject(forPID: pid, on: device),
                  isVolumeSettable(on: device, object: object),
                  writeVolume(value, on: device, object: object) else { continue }
            written = true
        }
        return written
    }

    /// The process ids of the running applications in `bundleIDs`.
    static func processIDs(bundledAs bundleIDs: Set<String>) -> [pid_t] {
        NSWorkspace.shared.runningApplications.compactMap { application in
            guard let identifier = application.bundleIdentifier,
                  bundleIDs.contains(identifier),
                  !application.isTerminated else { return nil }
            return application.processIdentifier
        }
    }

    // MARK: - The per-application volume element

    private static func volumeAddress(_ object: AudioObjectID) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: volumeSelector,
                                   mScope: kAudioObjectPropertyScopeOutput,
                                   mElement: object)
    }

    private static func readVolume(on device: AudioObjectID, object: AudioObjectID) -> Float32? {
        var address = volumeAddress(object)
        var size = UInt32(MemoryLayout<Float32>.size)
        var value = Float32(0)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static func writeVolume(_ value: Float32, on device: AudioObjectID,
                                    object: AudioObjectID) -> Bool {
        var address = volumeAddress(object)
        var size = UInt32(MemoryLayout<Float32>.size)
        var payload = value
        return withUnsafePointer(to: &payload) { pointer in
            AudioObjectSetPropertyData(device, &address, 0, nil, size, pointer) == noErr
        }
    }

    /// Asked, not assumed: an element that exists and refuses writes answers
    /// here, instead of failing a write that a mute sequence would report as a
    /// silence it never achieved.
    private static func isVolumeSettable(on device: AudioObjectID, object: AudioObjectID) -> Bool {
        var address = volumeAddress(object)
        var settable = DarwinBoolean(false)
        guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr else { return false }
        return settable.boolValue
    }

    // MARK: - Devices

    private static func outputDevices() -> [AudioObjectID] {
        var size = UInt32(0)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject),
                                             &address, 0, nil, &size) == noErr,
              size >= UInt32(MemoryLayout<AudioObjectID>.size) else { return [] }
        var devices = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        var readSize = size
        var query = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                               mScope: kAudioObjectPropertyScopeGlobal,
                                               mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &query,
                                         0, nil, &readSize, &devices) == noErr else { return [] }
        return devices.filter(hasOutput)
    }

    private static func hasOutput(_ device: AudioObjectID) -> Bool {
        var size = UInt32(0)
        var query = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamConfiguration,
                                               mScope: kAudioObjectPropertyScopeOutput,
                                               mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyDataSize(device, &query, 0, nil, &size) == noErr,
              size >= UInt32(MemoryLayout<AudioBufferList>.size) else { return false }
        // `AudioBufferList` is a variable-length C struct: read the payload
        // into a byte buffer of the size CoreAudio asked for, then walk the
        // header and the buffers out of that, bounded by the bytes read.
        let bytes = UnsafeMutableRawPointer.allocate(
            byteCount: Int(size),
            alignment: max(MemoryLayout<AudioBufferList>.alignment, MemoryLayout<AudioObjectID>.alignment))
        defer { bytes.deallocate() }
        var readSize = size
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamConfiguration,
                                                 mScope: kAudioObjectPropertyScopeOutput,
                                                 mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &readSize, bytes) == noErr,
              readSize >= UInt32(MemoryLayout<AudioBufferList>.size) else { return false }
        let header = bytes.assumingMemoryBound(to: AudioBufferList.self).pointee
        let headerSize = MemoryLayout<AudioBufferList>.size
        let stride = MemoryLayout<AudioBuffer>.size
        for index in 0..<Int(header.mNumberBuffers) {
            let offset = headerSize + stride * index
            guard offset + stride <= Int(readSize) else { break }
            if bytes.advanced(by: offset).assumingMemoryBound(to: AudioBuffer.self)
                .pointee.mNumberChannels > 0 { return true }
        }
        return false
    }

    /// The process's own audio object on a device, by translating the process
    /// id through CoreAudio. Zero means the process is not being heard here.
    private static func audioObject(forPID pid: pid_t, on device: AudioObjectID) -> AudioObjectID? {
        let input = UnsafeMutablePointer<pid_t>.allocate(capacity: 1)
        let output = UnsafeMutablePointer<AudioObjectID>.allocate(capacity: 1)
        defer {
            input.deinitialize(count: 1); input.deallocate()
            output.deinitialize(count: 1); output.deallocate()
        }
        input.initialize(to: pid)
        output.initialize(to: 0)
        var translation = AudioValueTranslation(
            mInputData: UnsafeMutableRawPointer(input),
            mInputDataSize: UInt32(MemoryLayout<pid_t>.size),
            mOutputData: UnsafeMutableRawPointer(output),
            mOutputDataSize: UInt32(MemoryLayout<AudioObjectID>.size))
        var address = AudioObjectPropertyAddress(mSelector: createAudioTypeID,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<AudioValueTranslation>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil,
                                         &size,
                                         &translation) == noErr else { return nil }
        let resolved = output.pointee
        return resolved == 0 ? nil : resolved
    }
}
