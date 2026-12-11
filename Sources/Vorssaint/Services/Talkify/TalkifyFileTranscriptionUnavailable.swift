// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

#if !canImport(FoundationModels)
import Foundation

/// Keeps the optional file-transcription API compilable with older SDKs.
@available(macOS 26.0, *)
actor TalkifyFileTranscriptionService {
    struct Transcript: Sendable {
        let text: String
        let duration: TimeInterval
    }

    enum Failure: LocalizedError {
        case unavailable
        var errorDescription: String? { "Build SADOYO with the macOS 26 SDK to transcribe files." }
    }

    func transcribe(
        url: URL,
        localeIdentifier: String,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> Transcript {
        throw Failure.unavailable
    }
}
#endif
