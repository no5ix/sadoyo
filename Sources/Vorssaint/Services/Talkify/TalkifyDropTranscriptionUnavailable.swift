// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

#if !canImport(FoundationModels)
import Combine
import Foundation

/// Compatibility facade for SDKs that do not contain the macOS 26 speech APIs.
@MainActor
@available(macOS 26.0, *)
final class TalkifyDropTranscriptionController: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var progress: Double?
    @Published private(set) var statusMessage: String?
    var onComplete: (@MainActor (TalkifyStagedTranscript, String, Int, TimeInterval) -> Void)?

    func transcribe(
        _ url: URL,
        localeIdentifier: String,
        preference: TalkifyTranscriptDestination.Preference,
        chosenFolder: URL?
    ) {
        statusMessage = "Build SADOYO with the macOS 26 SDK to transcribe files."
    }

    func cancel() {}
}
#endif
