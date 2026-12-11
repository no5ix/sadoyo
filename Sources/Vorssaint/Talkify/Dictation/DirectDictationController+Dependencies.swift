// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.
import AppKit

/// Injectable speech, insertion, permission, HUD, and usage boundaries for
/// Direct Dictation, following the TalkifyTextInsertionService.Dependencies
/// template: a struct of closures with a live default, so the controller's
/// begin guards, outcome routing, and cancellation races can run against
/// fakes instead of a live microphone, Accessibility, and pasteboard.
@available(macOS 26.0, *)
extension TalkifyDirectDictationController {
  struct Dependencies {
    // Speech recognition, wrapping the TalkifySpeechRecognitionService actor.
    let setDownloadHandler: @Sendable (
      @escaping @Sendable (TalkifySpeechRecognitionService.ModelDownload) -> Void
    ) async -> Void
    let resolveLocale: @Sendable (String?) async throws -> Locale
    let supportedLocale: @Sendable (String) async -> Locale?
    let retainOnly: @Sendable ([Locale]) async -> Void
    let prewarm: @Sendable (Locale) async throws -> Void
    let startRecognition: @Sendable (
      Locale,
      _ updateHandler: @escaping @Sendable (TalkifySpeechRecognitionService.Update) -> Void,
      _ failureHandler: @escaping @Sendable (String) -> Void,
      _ levelHandler: @escaping @Sendable (Float) -> Void
    ) async throws -> Void
    let finishRecognition: @Sendable () async throws -> String
    let cancelRecognition: @Sendable () async -> Void
    let shutDownRecognition: @Sendable () async -> Void

    /// Translation, whole. A collaborator rather than a seam: it has its own
    /// seam one layer down, and Settings talks to it directly.
    let translation: TalkifyTranslationCoordinator

    // Text insertion.
    let captureFocusedTarget: @MainActor () -> TalkifyTextInsertionService.Target?
    let insertText: @MainActor (
      String, TalkifyTextInsertionService.Target?, TalkifyInsertionDestination
    ) async -> TalkifyTextInsertionService.InsertionOutcome

    // Permissions and the dialogs that explain them.
    let requestMicrophoneAccess: @Sendable () async -> Bool
    let requestSpeechAccess: @Sendable () async -> Bool
    let requestAccessibilityAccess: @MainActor () -> Void
    let hasAccessibilityAccess: @MainActor () -> Bool
    let isPermissionAlertPresenting: @MainActor () -> Bool
    let showAccessibilitySetupAlert: @MainActor () -> Void
    let showRelaunchAlert: @MainActor () -> Void

    // The HUD surface dictation drives.
    let showListening: @MainActor (
      _ displayID: CGDirectDisplayID?,
      _ isLatched: Bool,
      _ settings: TalkifyDictationSessionSettings,
      _ languageTag: String?
    ) -> Void
    let showLatched: @MainActor () -> Void
    let showLiveText: @MainActor (_ committed: String, _ volatile: String) -> Void
    let showFinalizing: @MainActor () -> Void
    /// The visible shaping phase: the HUD stays up saying which prompt is
    /// rewriting the finished words instead of dismissing into silence.
    let showShaping: @MainActor (_ promptName: String) -> Void
    /// The recording-time caption naming the session's current shaping pick;
    /// nil clears it.
    let showShapingChoice: @MainActor (_ label: String?) -> Void
    let showMessage: @MainActor (String, CGDirectDisplayID?) -> Void
    let showModelDownload: @MainActor (String?) -> Void
    let showAudioLevel: @MainActor (Float) -> Void
    let hideHUD: @MainActor () -> Void
    let playPasteSound: @MainActor () -> Void

    /// Arms and disarms the tap's bare-arrow capture. The live tap lives
    /// inside the controller, which drives it directly beside this call;
    /// the closure is the seam that lets tests see the toggling.
    let setShapingCycleCaptureEnabled: @MainActor (Bool) -> Void

    // Usage aggregation.
    let recordSession: @MainActor (
      _ wordCount: Int, _ speakingDuration: TimeInterval
    ) async -> Void

    // Transcription history, written only while its setting is on.
    let recordHistory: @Sendable (
      _ text: String,
      _ translation: TalkifyDictationHistoryStore.Translation?,
      _ source: String?,
      _ folder: URL
    ) async -> Void

    // The beta prompt shaping pass; passthrough on any failure.
    let shapeText: @Sendable (
      _ text: String, _ prompt: TalkifyShapingPrompt
    ) async -> String

    /// Builds the production boundaries around the live services the
    /// controller previously constructed itself.
    ///
    /// The three alert closures are parameters, not defaults. Talkify showed
    /// them through its own `PermissionAlert`, which owns a window and the
    /// app's relaunch; Sadoyo owns its alert surface, its windows and its
    /// lifecycle, so the composition root supplies them and Layer A never
    /// names a Sadoyo type. They are deliberately required: a silent default
    /// would leave a session that cannot insert text with no explanation.
    @MainActor
    static func live(
      hudController: TalkifyDictationHUDController,
      usageTracker: TalkifyUsageTracker,
      textInsertionService: TalkifyTextInsertionService,
      isPermissionAlertPresenting: @escaping @MainActor () -> Bool,
      showAccessibilitySetupAlert: @escaping @MainActor () -> Void,
      showRelaunchAlert: @escaping @MainActor () -> Void
    ) -> Self {
      let speechService = TalkifySpeechRecognitionService()
      let historyStore = TalkifyDictationHistoryStore()

      return Self(
        setDownloadHandler: { await speechService.setDownloadHandler($0) },
        resolveLocale: { try await speechService.resolveLocale(identifier: $0) },
        supportedLocale: { await speechService.supportedLocale(identifier: $0) },
        retainOnly: { await speechService.retainOnly(locales: $0) },
        prewarm: { try await speechService.prewarm(locale: $0) },
        startRecognition: { locale, updateHandler, failureHandler, levelHandler in
          try await speechService.start(
            locale: locale,
            updateHandler: updateHandler,
            failureHandler: failureHandler,
            levelHandler: levelHandler
          )
        },
        finishRecognition: { try await speechService.finish() },
        cancelRecognition: { await speechService.cancel() },
        shutDownRecognition: { await speechService.shutDown() },
        translation: TalkifyTranslationCoordinator(
          service: TalkifyTranslationService(client: .live)
        ),
        captureFocusedTarget: { textInsertionService.captureFocusedTarget() },
        insertText: { await textInsertionService.insert($0, into: $1, destination: $2) },
        requestMicrophoneAccess: { await TalkifyPermissionService.requestMicrophoneAccess() },
        requestSpeechAccess: { await TalkifyPermissionService.requestSpeechAccess() },
        requestAccessibilityAccess: { TalkifyPermissionService.requestAccessibilityAccess() },
        hasAccessibilityAccess: { TalkifyPermissionService.hasAccessibilityAccess },
        isPermissionAlertPresenting: isPermissionAlertPresenting,
        showAccessibilitySetupAlert: showAccessibilitySetupAlert,
        showRelaunchAlert: showRelaunchAlert,
        showListening: { displayID, isLatched, settings, languageTag in
          hudController.showListening(
            on: displayID,
            isLatched: isLatched,
            settings: settings,
            languageTag: languageTag
          )
        },
        showLatched: { hudController.showLatched() },
        showLiveText: { hudController.showLiveText($0, volatile: $1) },
        showFinalizing: { hudController.showFinalizing() },
        showShaping: { hudController.showShaping(with: $0) },
        showShapingChoice: { hudController.showShapingChoice($0) },
        showMessage: { hudController.showMessage($0, on: $1) },
        showModelDownload: { hudController.showModelDownload($0) },
        showAudioLevel: { hudController.showAudioLevel($0) },
        hideHUD: { hudController.hide() },
        playPasteSound: { hudController.playPasteSound() },
        // The controller toggles its own tap; nothing else has to.
        setShapingCycleCaptureEnabled: { _ in },
        recordSession: {
          await usageTracker.recordSession(wordCount: $0, speakingDuration: $1)
        },
        recordHistory: { text, translation, source, folder in
          // A history write must never cost the session its insertion; a
          // full disk or revoked folder loses the entry, not the words.
          try? await historyStore.record(
            text,
            translation: translation,
            from: source,
            in: folder
          )
        },
        shapeText: { text, prompt in
          await TalkifyPromptShapingService(client: .live).shape(text, with: prompt)
        }
      )
    }
  }
}
