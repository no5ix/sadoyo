// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import Foundation
import SwiftUI

/// The running Talkify: the services a dictation setup needs, wired to each
/// other and to Sadoyo, and started as one unit.
///
/// Every type here speaks macOS 26 — the speech analyzer, the translation
/// session, the language models, the shaders — so the whole runtime is
/// gated, and `TalkifyCoordinator` keeps it behind an untyped slot so Sadoyo
/// itself still builds and runs on macOS 14. The runtime is created when the
/// feature is enabled on a system that supports it and destroyed when it is
/// not: nothing here ever decides on its own whether it should exist.
///
/// The pieces are Talkify's, and the boundaries Sadoyo owns are injected:
/// the session is drawn by `TalkifyNotchStage` (Sadoyo's island, not a panel
/// of Talkify's), the words land through Talkify's own insertion service
/// whose paste is declared to Sadoyo's clipboard history, and the keys a
/// session holds take Sadoyo's global clipboard shortcut out of the way and
/// give it back.
@MainActor
@available(macOS 26.0, *)
final class TalkifyRuntime {
    let settings: TalkifySettings
    let stage: TalkifyNotchStage
    let dictation: TalkifyDirectDictationController
    let readAloud: TalkifyReadAloudController
    let drop: TalkifyDropTranscriptionController
    let usage: TalkifyUsageTracker

    private let hud: TalkifyDictationHUDController
    private var cancellables: Set<AnyCancellable> = []
    private var sessionActive = false

    init(settings: TalkifySettings) {
        self.settings = settings
        stage = TalkifyNotchStage(settings: settings)
        hud = TalkifyDictationHUDController(stage: stage, settings: settings)
        usage = TalkifyUsageTracker()
        insertion = TalkifyRuntime.makeTextInsertionService()
        dictation = TalkifyDirectDictationController(
            settings: settings,
            hudController: hud,
            usageTracker: usage,
            textInsertionService: insertion,
            isPermissionAlertPresenting: { TalkifyPermissionAlert.isPresenting },
            showAccessibilitySetupAlert: { TalkifyPermissionAlert.requestAccessibilitySetup() },
            showRelaunchAlert: { TalkifyPermissionAlert.requestRelaunch() }
        )
        readAloud = TalkifyReadAloudController(
            settings: settings,
            hudController: hud,
            translation: dictation.translation,
            textInsertion: insertion
        )
        dropHUD = TalkifyDropHUDController(stage: stage)
        drop = TalkifyDropTranscriptionController(settings: settings, hud: dropHUD)
    }

    /// Insertion with one Sadoyo-specific boundary: the synthetic paste a
    /// session performs is declared to the clipboard history before it
    /// happens, so the words the user dictated do not arrive in the history
    /// as a copy they never made. The history's own suppression window covers
    /// the paste and the restore of the user's clipboard that follows it.
    private static func makeTextInsertionService() -> TalkifyTextInsertionService {
        var dependencies = TalkifyTextInsertionService.Dependencies.live
        let paste = dependencies.postPasteShortcut
        dependencies.postPasteShortcut = {
            SuxClipboardHistoryService.shared.suppressSyntheticCapture(
                for: 1.5,
                expectedPasteboardChanges: 4
            )
            return paste()
        }
        return TalkifyTextInsertionService(dependencies: dependencies)
    }

    private let insertion: TalkifyTextInsertionService
    private let dropHUD: TalkifyDropHUDController

    func start() {
        Task { await usage.load() }

        // A session owns the keyboard it watches: the push-to-talk key, the
        // latch, Escape, the shaping cycle. Sadoyo's global clipboard shortcut
        // lives in the system's hot-key manager, outside that tap, so it is
        // let go for the length of the session and taken back after.
        dictation.onRecordingStateChange = { [weak self] isRecording, _ in
            self?.setSessionActive(isRecording)
        }
        dictation.onReadAloudTriggered = { [weak readAloud] in
            readAloud?.toggle()
        }

        // Two of the island's pages own keyboard text. While one of them has
        // the keys, the session's tap must not consume what the user is typing
        // there, so the tap is suspended for exactly that state and awake for
        // every other page: an open, read-only island keeps the trigger key
        // working, which is the state the user is in most of the day.
        NotchService.shared.$expanded
            .combineLatest(NotchService.shared.$panelIsKey, NotchService.shared.$selected)
            .receive(on: RunLoop.main)
            .sink { [weak self] expanded, isKey, selected in
                self?.dictation.setEventHandlingSuspended(
                    expanded && isKey && Self.ownsKeyboardText(selected)
                )
            }
            .store(in: &cancellables)

        // The preferences are Talkify's own, and a session captures a
        // snapshot of them when it starts; bindings and languages, which are
        // standing state rather than per-session state, are re-applied by
        // applyStandingPreferences, which the coordinator calls when the
        // preferences move.
        dictation.start()
        applyDropTarget()
    }

    func stop() {
        cancellables.removeAll()
        // `stop` ends any session under way, closes the translation session,
        // and gives up the key; `readAloud.stop` releases the speaker.
        dictation.stop()
        readAloud.stop()
        drop.stop()
        // The page is the island's: giving up the runtime gives it back.
        stage.orderWindowOut()
        setSessionActive(false)
    }

    /// The island pages that type: the clipboard page's search field and the
    /// scratchpad's editor. Both are edited in place in the island's window,
    /// which holds the keys while it is key.
    private static func ownsKeyboardText(_ module: NotchModule) -> Bool {
        module == .clipboard || module == .scratchpad
    }

    /// The island is one drop target.
    ///
    /// Sadoyo's island takes a file dragged to the top of the screen for its
    /// own media and file tools, and Talkify's Drop Transcription answers the
    /// same gesture at the same place. Two targets opening under one drag is a
    /// target the user cannot aim at, so the island's own target wins while it
    /// is armed and Drop Transcription stands down. The watcher is a global
    /// read-only event monitor: standing down removes it entirely rather than
    /// leaving it in the stream.
    private func applyDropTarget() {
        if NotchService.shared.targetsMediaDrop {
            drop.stop()
        } else {
            drop.start()
        }
    }

    /// Re-applies the preferences that are standing state: the key bindings,
    /// and the languages the recognizer keeps ready. A session already under
    /// way keeps the snapshot it started with; these are the pieces that
    /// outlive one session, and the coordinator says when they have moved.
    func applyStandingPreferences() {
        dictation.applyKeyBindings()
        dictation.applyLanguages()
        applyDropTarget()
    }

    private func setSessionActive(_ active: Bool) {
        guard active != sessionActive else { return }
        sessionActive = active
        TalkifyGlobalAvailability.setSessionActive(active)
    }
}
