// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Small Notch presentation adapter for non-dictation Talkify feedback. It
/// uses the same session-aware lease as dictation and cannot replace an active
/// dictation presentation.
@MainActor
final class TalkifyHUDPresenter {
    private var messageSessionID: UUID?
    private var dismissalTask: Task<Void, Never>?

    func showMessage(_ message: String) {
        show(message: message, persistent: false)
    }

    func showPersistentMessage(_ message: String) {
        show(message: message, persistent: true)
    }

    func dismissMessage() {
        dismissalTask?.cancel()
        dismissalTask = nil
        guard let sessionID = messageSessionID else { return }
        messageSessionID = nil
        NotchService.shared.releaseTalkifyPresentation(sessionID: sessionID)
    }

    private func show(message: String, persistent: Bool) {
        dismissMessage()
        let sessionID = UUID()
        guard NotchService.shared.acquireTalkifyPresentation(sessionID: sessionID) else { return }

        var snapshot = TalkifyHUDSnapshot(sessionID: sessionID, phase: .message)
        snapshot.message = message
        NotchService.shared.updateTalkifyPresentation(sessionID: sessionID, snapshot: snapshot)
        messageSessionID = sessionID

        guard !persistent else { return }
        dismissalTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.dismissMessage()
        }
    }
}
