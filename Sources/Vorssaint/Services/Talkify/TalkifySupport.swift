// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The platform policy for Talkify, in one place.
///
/// Talkify dictates through Apple's Speech analyzer (`SpeechAnalyzer`,
/// `SpeechTranscriber`, `AssetInventory`), shapes prompts through
/// FoundationModels, and translates with the Translation framework: all of
/// them are macOS 26 declarations, and every one of them is Apple Silicon
/// only. Sadoyo itself still runs on macOS 14, so the feature is gated here
/// and every activation path — the settings switch, the coordinator, the
/// trigger monitor, the speech service, the drop pipeline — asks this type
/// before it starts anything. The settings page is the one place that must
/// render on an older system, and it renders this policy as a warning.
enum TalkifySupport {
    /// The oldest system release the feature runs on.
    static let requiredMajorVersion = 26

    /// Apple Silicon, read the way the system reports it. Sadoyo is built
    /// arm64, so an Intel Mac never runs this binary; the check is what a
    /// process translated by Rosetta reports, which is the case that can
    /// really reach a Mac without the audio-speech hardware the feature needs.
    static var isAppleSilicon: Bool {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("hw.optional.arm64", &value, &size, nil, 0) == 0 else { return false }
        return value == 1
    }

    /// The policy on its own, so a test can state the rule for a system the
    /// machine running the test does not have.
    static func isSupported(majorVersion: Int, isAppleSilicon: Bool) -> Bool {
        majorVersion >= requiredMajorVersion && isAppleSilicon
    }

    static func isSupported(on process: ProcessInfo, isAppleSilicon: Bool) -> Bool {
        isSupported(majorVersion: process.operatingSystemVersion.majorVersion,
                    isAppleSilicon: isAppleSilicon)
    }

    static var isSupported: Bool {
        isSupported(on: .processInfo, isAppleSilicon: isAppleSilicon)
    }

    /// The switch, and the Dynamic Island the feature presents inside. The
    /// island owns the only window Talkify draws into, so an island that is
    /// off leaves the feature with nowhere to show a session.
    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        NotchSupport.isEnabled(in: defaults)
            && defaults.bool(forKey: DefaultsKey.talkifyEnabled)
    }

    /// Enabled and runnable: the only state in which any Talkify service may
    /// start, register a trigger, open the microphone, or hold a presentation.
    static func isReady(in defaults: UserDefaults = .standard) -> Bool {
        isSupported && isEnabled(in: defaults)
    }

    /// Why the switch is off, in order of what would stop the feature first.
    static func blocker(in defaults: UserDefaults = .standard) -> TalkifySupport.Blocker? {
        if !isSupported { return .platform }
        if !NotchSupport.isEnabled(in: defaults) { return .islandOff }
        if !defaults.bool(forKey: DefaultsKey.talkifyEnabled) { return .off }
        return nil
    }

    enum Blocker {
        /// The system or the hardware is too old for the feature at all.
        case platform
        /// The Dynamic Island, which is where a session is drawn, is off.
        case islandOff
        /// The person has not turned the feature on.
        case off
    }
}
