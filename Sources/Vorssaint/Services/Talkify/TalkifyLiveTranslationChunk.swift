// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Splits finalized speech into bounded translation inputs while retaining the
/// exact original source substring consumed by each chunk. Translation input is
/// normalized for Apple's framework; source coverage is never normalized.
enum TalkifyLiveTranslationChunk {
    static let maxCharacters = 200

    struct Piece: Equatable {
        let translationInput: String
        let consumedSource: String
        let remainder: String
    }

    /// Takes whole whitespace-delimited words up to the character limit.
    /// Whitespace between words remains in consumedSource; translationInput
    /// uses a single separator. A single oversized word is kept intact.
    static func next(from source: String, limit: Int = maxCharacters) -> Piece {
        guard !source.isEmpty else {
            return Piece(translationInput: "", consumedSource: "", remainder: "")
        }

        var cursor = source.startIndex
        while cursor < source.endIndex, source[cursor].isWhitespace {
            cursor = source.index(after: cursor)
        }
        guard cursor < source.endIndex else {
            return Piece(translationInput: "", consumedSource: source, remainder: "")
        }

        var words: [Substring] = []
        var translationCharacterCount = 0
        var lastConsumedEnd = cursor
        while cursor < source.endIndex {
            let wordStart = cursor
            while cursor < source.endIndex, !source[cursor].isWhitespace {
                cursor = source.index(after: cursor)
            }
            let word = source[wordStart..<cursor]
            let candidateCount = translationCharacterCount + word.count + (words.isEmpty ? 0 : 1)
            if !words.isEmpty, candidateCount > max(1, limit) { break }
            words.append(word)
            translationCharacterCount = candidateCount
            lastConsumedEnd = cursor

            if cursor == source.endIndex { break }
            var nextWord = cursor
            while nextWord < source.endIndex, source[nextWord].isWhitespace {
                nextWord = source.index(after: nextWord)
            }
            if nextWord == source.endIndex {
                lastConsumedEnd = source.endIndex
                break
            }
            cursor = nextWord
        }

        return Piece(
            translationInput: words.map(String.init).joined(separator: " "),
            consumedSource: String(source[..<lastConsumedEnd]),
            remainder: String(source[lastConsumedEnd...])
        )
    }

    static func join(_ existing: String, _ added: String, separator: String = " ") -> String {
        let head = existing.trimmingCharacters(in: .whitespacesAndNewlines)
        let tail = added.trimmingCharacters(in: .whitespacesAndNewlines)
        if head.isEmpty { return tail }
        if tail.isEmpty { return head }
        return head + separator + tail
    }
}
