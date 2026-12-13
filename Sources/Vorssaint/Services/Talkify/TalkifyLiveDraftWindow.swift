// Adapted from Talkify by Tornike Gomareli.
// Copyright (c) 2026 Tornike Gomareli. Licensed under the MIT License.
// See ThirdPartyNotices/Talkify-MIT-LICENSE.
//
// SADOYO keeps this window independent of AppKit and SwiftUI so the live
// draft's word budget can be tested against measured widths without a HUD.

import Foundation
import NaturalLanguage

/// The visible suffix of a live draft. Stable token identities let only new
/// and departing words animate, matching Talkify's Edge Glow + Draft HUD.
struct TalkifyRecentDraftWindow: Equatable {
    /// Talkify's original eight words, used when the row's width is unknown.
    static let wordLimit = TalkifyLiveDraftFitting.defaultTokenLimit

    struct VisibleToken: Equatable, Identifiable {
        let id: Int
        let text: String
    }

    let tokenCount: Int
    let evictionOffset: Int
    let visibleTokens: [VisibleToken]

    func advances(from previous: Self) -> Bool {
        tokenCount > previous.tokenCount || evictionOffset > previous.evictionOffset
    }

    /// `maxTokens` is the row's word budget: Talkify's eight words in its fixed
    /// surface, and as many words as fit once the island reports a width.
    init(committed: String, volatile: String, maxTokens: Int = Self.wordLimit) {
        let words = TalkifyLiveDraftFitting.tokens(committed: committed, volatile: volatile)
        tokenCount = words.count
        guard !words.isEmpty else {
            evictionOffset = 0
            visibleTokens = []
            return
        }

        let limit = max(1, min(maxTokens, words.count))
        let firstVisible = words.count - limit
        // Every word carries the whitespace behind it, so the words dropped at
        // the leading edge add up to the offset they were evicted by.
        evictionOffset = words[0..<firstVisible].reduce(0) { $0 + $1.count }
        visibleTokens = (firstVisible..<words.count).map { index in
            VisibleToken(id: index, text: words[index])
        }
    }
}
