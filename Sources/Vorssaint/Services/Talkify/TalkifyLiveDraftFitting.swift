// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation
import NaturalLanguage

/// Decides how many of the newest draft words a live row can draw at the width
/// the island gives it.
///
/// Talkify's original HUD is a fixed surface, so its draft is a fixed window of
/// eight words. SADOYO draws the same rows inside the island, whose width grows
/// with the HUD scale, with the live phase, and again with live translation.
/// A fixed word count therefore keeps the words at the old width while the row
/// widens, so the number of words has to follow the measured row width.
enum TalkifyLiveDraftFitting {
    /// Talkify's original eight-word live draft, used when no width is known.
    static let defaultTokenLimit = 8

    /// A ceiling so an unusually wide island cannot make one row render a
    /// page. CJK draft words are single characters, so the ceiling counts
    /// tokens generously.
    static let maximumTokenLimit = 64

    /// The words of a draft, partitioned the way the row draws them: each entry
    /// carries the whitespace that follows it, so their widths sum to the line.
    static func tokens(committed: String, volatile: String) -> [String] {
        let joined = committed + volatile
        guard !joined.isEmpty else { return [] }
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = joined
        var ranges: [Range<String.Index>] = []
        tokenizer.enumerateTokens(in: joined.startIndex..<joined.endIndex) { range, _ in
            ranges.append(range)
            return true
        }
        guard !ranges.isEmpty else { return [joined] }
        return ranges.enumerated().map { index, range in
            let end = index + 1 < ranges.count ? ranges[index + 1].lowerBound : joined.endIndex
            return String(joined[range.lowerBound..<end])
        }
    }

    /// How many newest words fit `availableWidth` at `font`. The newest word is
    /// always included; a width of zero keeps Talkify's fixed window.
    static func tokenLimit(committed: String,
                           volatile: String,
                           font: NSFont,
                           availableWidth: CGFloat,
                           tokens words: [String]? = nil) -> Int {
        let words = words ?? tokens(committed: committed, volatile: volatile)
        guard !words.isEmpty else { return 0 }
        guard availableWidth > 0 else { return min(defaultTokenLimit, words.count) }
        var used: CGFloat = 0
        var limit = 0
        for word in words.reversed() {
            let width = measuredWidth(of: word, font: font)
            if limit >= 1 && used + width > availableWidth { break }
            used += width
            limit += 1
            if limit >= maximumTokenLimit { break }
        }
        return limit
    }

    private static func measuredWidth(of word: String, font: NSFont) -> CGFloat {
        ceil(NSAttributedString(string: word, attributes: [.font: font]).size().width)
    }
}
