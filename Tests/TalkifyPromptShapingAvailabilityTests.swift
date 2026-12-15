// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
#if canImport(FoundationModels)
import FoundationModels

/// The availability-to-sentence map that Settings shows beside the Prompt
/// Shaping toggle.
///
/// Regression: a Mac in an Apple Intelligence configuration that does not
/// ship the on-device model (the China-region configuration is one) reports
/// `.deviceNotEligible`. It fell through to the catch-all "Apple Intelligence
/// is not available on this Mac" while Settings showed no reason at all, so
/// shaping silently inserted transcripts as spoken with no diagnosis. Each
/// reason must say what to fix, and the not-eligible wording must not blame
/// hardware that is eligible.
enum TalkifyPromptShapingAvailabilityTests {
    static func run(_ suite: TestSuite) {
        guard #available(macOS 26.0, *) else { return }
        let reason = TalkifyPromptShapingService.Client.unavailabilityReason(for:)
        suite.expect(reason(.available) == nil,
                     "an available model gives no reason")
        suite.expect(reason(.unavailable(.appleIntelligenceNotEnabled))
                        == "Turn on Apple Intelligence in System Settings to use prompt shaping",
                     "the not-enabled reason points at System Settings")
        suite.expect(reason(.unavailable(.modelNotReady))
                        == "Apple Intelligence is still preparing its model",
                     "the not-ready reason says the model is preparing")
        let eligible = reason(.unavailable(.deviceNotEligible))
        suite.expect(eligible == "Apple's on-device model is not available in this Apple Intelligence setup",
                     "the not-eligible reason names the model and the setup")
        suite.expect(eligible.map { !$0.contains("this Mac") } ?? false,
                     "the not-eligible reason does not blame the hardware")
        // Nearby cases a future SDK could add must keep the catch-all's promise.
        suite.expect(reason(.unavailable(.modelNotReady)) != nil
                        && reason(.unavailable(.appleIntelligenceNotEnabled)) != nil,
                     "every named unavailability reason produces a sentence")
    }
}
#endif
