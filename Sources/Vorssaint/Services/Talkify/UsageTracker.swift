// Adapted from Talkify by Tornike Gomareli.
// Copyright (c) 2026 Tornike Gomareli. Licensed under the MIT License.
// See ThirdPartyNotices/Talkify-MIT-LICENSE.

import Foundation
import Observation

@MainActor
@Observable
final class TalkifyUsageTracker {
  static let shared = TalkifyUsageTracker()
  private let store: TalkifyUsageStore

  private(set) var document = TalkifyUsageDocument()
  private(set) var errorMessage: String?

  init(store: TalkifyUsageStore = TalkifyUsageStore()) {
    self.store = store
  }

  func load() async {
    do {
      document = try await store.load()
      errorMessage = nil
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func recordSession(
    wordCount: Int,
    speakingDuration: TimeInterval,
    at date: Date = .now,
    calendar: Calendar = TalkifyUsageMetrics.localCalendar()
  ) async {
    guard wordCount > 0 else { return }

    do {
      document = try await store.recordSession(
        wordCount: wordCount,
        speakingDuration: speakingDuration,
        at: date,
        calendar: calendar
      )
      errorMessage = nil
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func summary(
    referenceDate: Date = .now,
    calendar: Calendar = TalkifyUsageMetrics.localCalendar()
  ) -> TalkifyUsageSummary {
    TalkifyUsageMetrics.summary(
      for: document,
      referenceDate: referenceDate,
      calendar: calendar
    )
  }

  func heatmap(
    referenceDate: Date = .now,
    calendar: Calendar = TalkifyUsageMetrics.localCalendar(),
    weekCount: Int = 16
  ) -> [TalkifyUsageHeatmapDay] {
    TalkifyUsageMetrics.heatmap(
      for: document,
      referenceDate: referenceDate,
      calendar: calendar,
      weekCount: weekCount
    )
  }

  func timeline(
    referenceDate: Date = .now,
    calendar: Calendar = TalkifyUsageMetrics.localCalendar(),
    dayCount: Int = 14
  ) -> [TalkifyUsageTimelineDay] {
    TalkifyUsageMetrics.timeline(
      for: document,
      referenceDate: referenceDate,
      calendar: calendar,
      dayCount: dayCount
    )
  }

  func momentum(
    referenceDate: Date = .now,
    calendar: Calendar = TalkifyUsageMetrics.localCalendar()
  ) -> TalkifyUsageMomentum {
    TalkifyUsageMetrics.momentum(
      for: document,
      referenceDate: referenceDate,
      calendar: calendar
    )
  }
}
