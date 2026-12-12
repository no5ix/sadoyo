// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

#if !canImport(FoundationModels)
import Foundation

@available(macOS 26.0, *)
extension TalkifyPromptShapingService.Client {
    static var live: Self {
        Self(
            unavailabilityReason: {
                "This build does not include the FoundationModels framework."
            },
            respond: { _, _ in
                throw NSError(domain: "TalkifyPromptShaping", code: 1)
            }
        )
    }
}
#endif
