// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.
import Foundation
import Observation

@MainActor
@Observable
final class TalkifyUsageTracker {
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
    calendar: Calendar = TalkifyUsageMetrics.localCalendar()
  ) -> [TalkifyUsageHeatmapDay] {
    TalkifyUsageMetrics.heatmap(
      for: document,
      referenceDate: referenceDate,
      calendar: calendar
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
