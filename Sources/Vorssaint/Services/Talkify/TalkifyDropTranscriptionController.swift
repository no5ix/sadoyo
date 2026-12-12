// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

#if canImport(FoundationModels)
import Combine
import Foundation

/// Runs one independent file-transcription job and writes its result without
/// touching the live microphone recognizer or its prewarmed sessions.
@MainActor
@available(macOS 26.0, *)
final class TalkifyDropTranscriptionController: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var progress: Double?
    @Published private(set) var statusMessage: String?

    private let service = TalkifyFileTranscriptionService()
    private var task: Task<Void, Never>?
    private var generation = 0
    var onComplete: (@MainActor (TalkifyStagedTranscript, String, Int, TimeInterval) -> Void)?

    func transcribe(
        _ url: URL,
        localeIdentifier: String
    ) {
        guard TalkifyRuntime.canEnable else {
            statusMessage = TalkifyAvailability.unavailableMessage
            return
        }
        guard !isRunning else {
            statusMessage = "A file is already being transcribed."
            return
        }
        guard TalkifyMediaFileTypes.isTranscribable(url: url) else {
            statusMessage = "Choose an audio or video file."
            return
        }

        generation += 1
        let requestID = generation
        isRunning = true
        progress = 0
        statusMessage = nil
        let controller = self
        task = Task { [controller, service] in
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let transcript = try await service.transcribe(
                    url: url,
                    localeIdentifier: localeIdentifier,
                    onProgress: { fraction in
                        Task { @MainActor in
                            guard controller.generation == requestID else { return }
                            controller.progress = fraction
                        }
                    }
                )
                try Task.checkCancellation()
                guard controller.generation == requestID else { throw CancellationError() }
                let staged = try TalkifyStagedTranscript.stage(text: transcript.text, source: url)
                controller.statusMessage = "Transcript ready."
                controller.onComplete?(staged, transcript.text, transcript.wordCount, transcript.duration)
            } catch is CancellationError {
                controller.statusMessage = "Transcription cancelled."
            } catch {
                if controller.generation == requestID {
                    controller.statusMessage = "Transcription failed: \(error.localizedDescription)"
                }
            }
            controller.isRunning = false
            controller.progress = nil
            controller.task = nil
        }
    }

    func cancel() {
        generation += 1
        task?.cancel()
        if isRunning { statusMessage = "Cancelling transcription…" }
    }
}
#endif
