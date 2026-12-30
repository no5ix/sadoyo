// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The live translated row's tail translation: the source is split into
/// word-bounded chunks and the translated results are joined. The chunk
/// stays near sentence length - 250-410 ms per warm on-device sentence on
/// this machine - so a long tail is caught up chunk by chunk and the
/// translator is never handed the whole draft at once.
enum TalkifyLiveTranslationChunk {
    /// The most source characters one translation call is given.
    static let maxCharacters = 200

    /// The leading whole words of `tail` that fit in `limit` characters, and
    /// the remainder. Leading whitespace is dropped; a single word longer
    /// than `limit` is the whole chunk.
    static func next(from tail: String, limit: Int = maxCharacters) -> (chunk: String, remainder: String) {
        var rest = tail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rest.isEmpty else { return ("", "") }
        var chunk = ""
        while !rest.isEmpty {
            let word = String(rest.prefix { !$0.isWhitespace })
            guard !word.isEmpty else { break }  // whitespace-only remainder
            let following = String(rest.dropFirst(word.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            let candidate = chunk.isEmpty ? word : chunk + " " + word
            if !chunk.isEmpty, candidate.count > limit { break }
            chunk = candidate
            rest = following
        }
        return (chunk, rest)
    }

    /// Appends a translated chunk to the row's translation so far.
    static func join(_ existing: String, _ added: String) -> String {
        let head = existing.trimmingCharacters(in: .whitespacesAndNewlines)
        let tail = added.trimmingCharacters(in: .whitespacesAndNewlines)
        if head.isEmpty { return tail }
        if tail.isEmpty { return head }
        return head + " " + tail
    }
}
