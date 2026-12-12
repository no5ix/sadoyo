// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

#if !canImport(FoundationModels)
import Foundation

/// Compile-time compatibility surface for the macOS 15 SDK build. The real
/// SpeechAnalyzer implementation is compiled when building with the macOS 26
/// SDK. TalkifyAvailability remains false here, so this stub can never record.
actor TalkifySpeechRecognitionService {
    struct Update: Sendable {
        let finalizedText: String
        let volatileText: String
        var displayText: String { finalizedText + volatileText }
    }

    struct ModelDownload: Sendable {
        let locale: Locale
        let fraction: Double?
    }

    enum RecognitionError: LocalizedError {
        case unavailable
        var errorDescription: String? { "Talkify requires the macOS 26 SDK." }
    }

    func setDownloadHandler(_ handler: @escaping @Sendable (ModelDownload) -> Void) {}

    func resolveLocale(identifier: String?) async throws -> Locale {
        throw RecognitionError.unavailable
    }

    func supportedLocale(identifier: String) async -> Locale? { nil }

    func retainOnly(locales: [Locale]) async {}

    func prewarm(locale: Locale) async throws {
        throw RecognitionError.unavailable
    }

    func start(
        locale: Locale,
        updateHandler: @escaping @Sendable (Update) -> Void,
        failureHandler: @escaping @Sendable (String) -> Void,
        levelHandler: (@Sendable (Float) -> Void)? = nil
    ) async throws {
        throw RecognitionError.unavailable
    }

    func finish() async throws -> String {
        throw RecognitionError.unavailable
    }

    func cancel() async {}
    func shutDown() async {}
}
#endif
