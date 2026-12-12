// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

@MainActor
final class TalkifyTranscriptOffer {
    static let shared = TalkifyTranscriptOffer()

    private let settings: TalkifySettings
    private var staged: TalkifyStagedTranscript?
    private var spent: TalkifyStagedTranscript?
    private var sessionID: UUID?
    private var timer: Task<Void, Never>?
    private var isDragging = false

    init(settings: TalkifySettings? = nil) {
        self.settings = settings ?? .shared
    }

    func present(_ staged: TalkifyStagedTranscript, text: String, wordCount: Int, duration: TimeInterval) {
        guard commit() else {
            _ = try? staged.commit(
                preference: settings.transcriptDestination,
                chosenFolder: settings.transcriptFolderURL
            )
            return
        }
        self.staged = staged
        let sessionID = UUID()
        guard NotchService.shared.acquireTalkifyPresentation(sessionID: sessionID) else {
            do {
                _ = try staged.commit(
                    preference: settings.transcriptDestination,
                    chosenFolder: settings.transcriptFolderURL
                )
                self.staged = nil
            } catch {
                TalkifyLog.delivery.error("could not save transcript while Notch was occupied: \(error.localizedDescription, privacy: .public)")
            }
            return
        }
        self.sessionID = sessionID
        update(text: text, wordCount: wordCount, duration: duration, remaining: 1, hovered: false)
        startTimer(text: text, wordCount: wordCount, duration: duration)
    }

    @discardableResult
    func commit() -> Bool {
        timer?.cancel()
        timer = nil
        if let staged {
            do {
                _ = try staged.commit(
                    preference: settings.transcriptDestination,
                    chosenFolder: settings.transcriptFolderURL
                )
                self.staged = nil
            } catch {
                TalkifyLog.delivery.error("could not commit staged transcript: \(error.localizedDescription, privacy: .public)")
                return false
            }
        }
        spent?.discard()
        spent = nil
        release()
        return true
    }

    func handle(_ event: TalkifyTranscriptDragView.Event) {
        switch event {
        case .hover(let inside):
            guard !isDragging, staged != nil else { return }
            if inside {
                timer?.cancel()
                timer = nil
                update(remaining: 0, hovered: true)
            } else {
                update(remaining: 1, hovered: false)
                startTimer()
            }
        case .clicked:
            copy()
        case .dragBegan:
            isDragging = true
            timer?.cancel()
            timer = nil
            update(remaining: 0, hovered: false)
        case .dragEnded(let handled):
            isDragging = false
            guard handled, let staged else {
                update(remaining: 1, hovered: false)
                startTimer()
                return
            }
            spent?.discard()
            spent = staged
            self.staged = nil
            release()
        }
    }

    private func copy() {
        guard let staged,
              let text = try? String(contentsOf: staged.url, encoding: .utf8) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        staged.discard()
        self.staged = nil
        showMessage("Transcript copied")
    }

    private func startTimer(
        text: String? = nil,
        wordCount: Int? = nil,
        duration: TimeInterval? = nil
    ) {
        timer?.cancel()
        let snapshot = NotchService.shared.talkifyPresentation
        let transcript = text ?? snapshot?.transcriptText ?? ""
        let words = wordCount ?? snapshot?.transcriptWordCount ?? 0
        let seconds = duration ?? snapshot?.transcriptDuration ?? 0
        timer = Task { [weak self] in
            let ticks = 100
            for tick in 0...ticks {
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled, let self, self.staged != nil else { return }
                self.update(
                    text: transcript,
                    wordCount: words,
                    duration: seconds,
                    remaining: 1 - Double(tick) / Double(ticks),
                    hovered: false
                )
            }
            guard !Task.isCancelled, let self else { return }
            self.timer = nil
            self.expire()
        }
    }

    private func expire() {
        guard let staged else {
            release()
            return
        }
        do {
            let destination = try staged.commit(
                preference: settings.transcriptDestination,
                chosenFolder: settings.transcriptFolderURL
            )
            self.staged = nil
            showMessage("Saved \(destination.lastPathComponent)")
        } catch {
            TalkifyLog.delivery.error("could not save offered transcript: \(error.localizedDescription, privacy: .public)")
            // Keep the staged file available for copy/drag and retry the save
            // rather than dropping the only remaining copy of the transcript.
            update(remaining: 1, hovered: false)
            startTimer()
        }
    }

    private func showMessage(_ message: String) {
        guard let sessionID else { return }
        var snapshot = TalkifyHUDSnapshot(sessionID: sessionID, phase: .message)
        snapshot.message = message
        NotchService.shared.updateTalkifyPresentation(sessionID: sessionID, snapshot: snapshot)
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.release()
        }
    }

    private func update(
        text: String? = nil,
        wordCount: Int? = nil,
        duration: TimeInterval? = nil,
        remaining: Double,
        hovered: Bool
    ) {
        guard let sessionID,
              var snapshot = NotchService.shared.talkifyPresentation,
              snapshot.sessionID == sessionID else { return }
        snapshot.phase = .transcriptReady
        if let text { snapshot.transcriptText = text }
        if let wordCount { snapshot.transcriptWordCount = wordCount }
        if let duration { snapshot.transcriptDuration = duration }
        snapshot.transcriptURL = staged?.url
        snapshot.transcriptRemaining = min(max(remaining, 0), 1)
        snapshot.transcriptHovered = hovered
        NotchService.shared.updateTalkifyPresentation(sessionID: sessionID, snapshot: snapshot)
    }

    private func release() {
        timer?.cancel()
        timer = nil
        guard let sessionID else { return }
        self.sessionID = nil
        NotchService.shared.releaseTalkifyPresentation(sessionID: sessionID)
    }
}
