// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// Spotify's own output volume: the slider in Spotify's window, 0...1.
///
/// macOS gives no client a per-application output volume. The muter was built
/// on the audio HAL's per-process volume and that was measured on this machine
/// (macOS 27.2.1, arm64) rather than assumed, because the shape of the failure
/// is a mute that never happens:
///
/// * the process objects the HAL publishes (`kAudioHardwarePropertyProcessObjectList`,
///   class `clnt`) answer `kAudioHardwareServiceDeviceProperty_VirtualMainVolume`
///   with `who?`, the code for "there is no such property";
/// * the private `auid` translation of a process id on an output device answers
///   `who?` for every running client, so there is no process object to address;
/// * addressing the volume at a process object on a device answers `who?`, and
///   addressing it at element 0 answers with the **device's** volume — the one
///   value this feature must never write, because muting Spotify must not mute
///   the Mac.
///
/// So the volume is written where the original writes it: Spotify's own
/// `sound volume`, an integer 0...100, over Apple Events. It is the player's
/// own control, so the device is never touched, and the value handed back is
/// the value Spotify had.
///
/// Apple Events are answered by the target, so every call here blocks its
/// thread until Spotify replies: call them off the main thread. The muter owns
/// one serial queue for this, which also keeps a fade's writes in the order the
/// fade produced them.
///
/// Nothing is ever sent to an application that is not running. An Apple Event
/// launches its target, so a muter that polls Spotify would open Spotify by
/// itself — the original's first warning, kept.
enum SpotifyAppVolume {
    /// Below this, the player is silent. A write of 0 and a reading of 0.004
    /// mean the same thing to a listener, and treating them differently makes a
    /// mute look like it failed when Spotify's slider is at zero.
    static let audibleFloor: Double = 0.005

    /// The bundle id of the Spotify that is running, `nil` when none is. One
    /// application owns the volume, so the poll carries this id through the
    /// read and every write of the episode it starts. The process ids behind it
    /// are not a handle to anything here: the volume is addressed by the
    /// application, and a pid would only invite a write to a process that has
    /// already been replaced.
    static func runningBundleID(in bundleIDs: Set<String>) -> String? {
        NSWorkspace.shared.runningApplications.first { application in
            guard let identifier = application.bundleIdentifier, bundleIDs.contains(identifier) else { return false }
            return !application.isTerminated
        }?.bundleIdentifier
    }

    /// Whether this exact Spotify is running and answerable.
    static func isRunning(bundleID: String) -> Bool {
        NSWorkspace.shared.runningApplications.contains { application in
            application.bundleIdentifier == bundleID && !application.isTerminated
        }
    }

    /// Asks macOS for permission to script Spotify. Undetermined shows the
    /// system prompt, attributed to this app; a refusal answers false without
    /// nagging. Called when the feature starts, off the main thread.
    @discardableResult
    static func consent(bundleID: String) -> Bool {
        AppleScriptRunner.consentToAutomate(bundleID: bundleID)
    }

    /// Spotify's current volume, 0...1, or `nil` when Spotify did not answer:
    /// not running, Automation refused, a build without the scripting property,
    /// a player wedged mid-reply. `nil` means write nothing, and the caller says
    /// so on the page rather than guessing a volume.
    static func volume(bundleID: String) -> Double? {
        guard let source = volumeReadSource(for: bundleID) else { return nil }
        let answer = AppleScriptRunner.runDetailed(source)
        guard answer.ok else { return nil }
        let text = answer.output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let percent = Double(text) else { return nil }
        return SpotifyAdMuterSupport.playerVolume(fromPercent: percent)
    }

    /// Writes Spotify's volume. `false` means Spotify did not accept it, so a
    /// caller never reports a silence it did not achieve.
    @discardableResult
    static func setVolume(_ volume: Double, bundleID: String) -> Bool {
        guard let percent = SpotifyAdMuterSupport.playerPercent(for: volume),
              let source = volumeWriteSource(for: bundleID, percent: percent) else { return false }
        return AppleScriptRunner.run(source).ok
    }

    // MARK: - The scripts

    /// The target line, built from a bundle id this feature supplies itself.
    /// `nil` for anything that is not a plain identifier, so no caller can put
    /// script text into the target by way of a preference.
    private static func target(for bundleID: String) -> String? {
        guard !bundleID.isEmpty,
              bundleID.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == "_" })
        else { return nil }
        return "tell application id \"\(bundleID)\""
    }

    private static func volumeReadSource(for bundleID: String) -> String? {
        guard isRunning(bundleID: bundleID), let target = target(for: bundleID) else { return nil }
        return """
        \(target)
            return sound volume
        end tell
        """
    }

    private static func volumeWriteSource(for bundleID: String, percent: Int) -> String? {
        guard isRunning(bundleID: bundleID), let target = target(for: bundleID) else { return nil }
        return """
        \(target)
            set sound volume to \(percent)
        end tell
        """
    }
}
