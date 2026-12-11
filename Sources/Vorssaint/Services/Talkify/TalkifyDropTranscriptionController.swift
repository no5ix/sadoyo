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
    private var task: Task<Void, Never>?\n    private var generation = 0
    var onComplete: (@MainActor (URL) -> Void)?

    func transcribe(
        _ url: URL,
        localeIdentifier: String,
        preference: TalkifyTranscriptDestination.Preference,
        chosenFolder: URL?
    ) {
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
        task = Task { [weak self, service] in
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let transcript = try await service.transcribe(
                    url: url,
                    localeIdentifier: localeIdentifier,
                    onProgress: { fraction in
                        Task { @MainActor [weak self] in
                            guard self?.generation == requestID else { return }
                            self?.progress = fraction
                        }
                    }
                )
                try Task.checkCancellation()
                guard self?.generation == requestID else { throw CancellationError() }
                let destination = TalkifyTranscriptDestination.resolve(
                    for: url,
                    preference: preference,
                    chosenFolder: chosenFolder
                )
                try FileManager.default.createDirectory(
                    at: destination.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try Data(transcript.text.utf8).write(to: destination, options: .atomic)
                self?.statusMessage = "Transcript saved as \(destination.lastPathComponent)."
                self?.onComplete?(destination)
            } catch is CancellationError {
                self?.statusMessage = "Transcription cancelled."
            } catch {
                if self?.generation == requestID {
                    self?.statusMessage = "Transcription failed: \(error.localizedDescription)"
                }
            }
            self?.isRunning = false
            self?.progress = nil
            self?.task = nil
        }
    }

    func cancel() {
        generation += 1
        task?.cancel()
        if isRunning { statusMessage = "Cancelling transcription…" }
    }
}
#endif
