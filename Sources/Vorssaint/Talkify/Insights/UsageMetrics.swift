// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.
import Foundation
import NaturalLanguage

struct TalkifyUsageDay: Codable, Comparable, Hashable, Identifiable, Sendable {
  let year: Int
  let month: Int
  let day: Int

  var id: String {
    String(format: "%04d-%02d-%02d", year, month, day)
  }

  init(date: Date, calendar: Calendar) {
    let components = calendar.dateComponents([.year, .month, .day], from: date)
    year = components.year ?? 0
    month = components.month ?? 0
    day = components.day ?? 0
  }

  func date(in calendar: Calendar) -> Date? {
    calendar.date(from: DateComponents(year: year, month: month, day: day))
  }

  func weekday(in calendar: Calendar) -> Int? {
    date(in: calendar).map { calendar.component(.weekday, from: $0) }
  }

  static func < (lhs: TalkifyUsageDay, rhs: TalkifyUsageDay) -> Bool {
    (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
  }
}

struct TalkifyDailyUsage: Codable, Equatable, Identifiable, Sendable {
  var day: TalkifyUsageDay
  var wordCount: Int
  var speakingDuration: TimeInterval
  var sessionCount: Int

  var id: TalkifyUsageDay { day }
}

struct TalkifyUsageDocument: Codable, Equatable, Sendable {
  static let currentVersion = 1

  var version: Int
  var days: [TalkifyDailyUsage]

  init(version: Int = currentVersion, days: [TalkifyDailyUsage] = []) {
    self.version = version
    self.days = days
  }
}

struct TalkifyUsageSummary: Equatable, Sendable {
  let totalWords: Int
  let completedSessions: Int
  let totalSpeakingDuration: TimeInterval
  let averageWordsPerMinute: Double
  let averageWordsPerSession: Double
  let currentStreak: Int
  let longestStreak: Int
}

struct TalkifyUsageTimelineDay: Equatable, Identifiable, Sendable {
  let day: TalkifyUsageDay
  let date: Date
  let wordCount: Int
  let sessionCount: Int

  var id: TalkifyUsageDay { day }
}

struct TalkifyUsageMomentum: Equatable, Sendable {
  let currentWordCount: Int
  let previousWordCount: Int
  let activeDayCount: Int
  let sessionCount: Int

  var wordChange: Double? {
    guard previousWordCount > 0 else { return nil }
    return Double(currentWordCount - previousWordCount) / Double(previousWordCount)
  }
}

struct TalkifyUsageHeatmapDay: Equatable, Identifiable, Sendable {
  let day: TalkifyUsageDay
  let wordCount: Int
  let isFuture: Bool

  var id: TalkifyUsageDay { day }
}

enum TalkifyUsageMetrics {
  static func localCalendar() -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    return calendar
  }

  static func wordCount(in text: String) -> Int {
    let tokenizer = NLTokenizer(unit: .word)
    tokenizer.string = text

    var count = 0
    tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { _, _ in
      count += 1
      return true
    }
    return count
  }

  static func summary(
    for document: TalkifyUsageDocument,
    referenceDate: Date,
    calendar: Calendar
  ) -> TalkifyUsageSummary {
    let totalWords = document.days.reduce(0) { result, usage in
      result + max(usage.wordCount, 0)
    }
    let completedSessions = document.days.reduce(0) { result, usage in
      result + max(usage.sessionCount, 0)
    }
    let totalDuration = document.days.reduce(0) { result, usage in
      result + max(usage.speakingDuration, 0)
    }
    let averageWordsPerMinute = totalDuration > 0
      ? Double(totalWords) / (totalDuration / 60)
      : 0
    let averageWordsPerSession = completedSessions > 0
      ? Double(totalWords) / Double(completedSessions)
      : 0
    let streaks = streaks(
      in: document.days,
      referenceDate: referenceDate,
      calendar: calendar
    )

    return TalkifyUsageSummary(
      totalWords: totalWords,
      completedSessions: completedSessions,
      totalSpeakingDuration: totalDuration,
      averageWordsPerMinute: averageWordsPerMinute,
      averageWordsPerSession: averageWordsPerSession,
      currentStreak: streaks.current,
      longestStreak: streaks.longest
    )
  }

  static func timeline(
    for document: TalkifyUsageDocument,
    referenceDate: Date,
    calendar: Calendar,
    dayCount: Int = 14
  ) -> [TalkifyUsageTimelineDay] {
    guard dayCount > 0 else { return [] }

    let today = calendar.startOfDay(for: referenceDate)
    let totals = totalsByDay(in: document.days)

    return (0..<dayCount).compactMap { index in
      let offset = index - (dayCount - 1)
      guard let date = calendar.date(byAdding: .day, value: offset, to: today) else {
        return nil
      }
      let day = TalkifyUsageDay(date: date, calendar: calendar)
      let dayTotals = totals[day, default: DayTotals()]
      return TalkifyUsageTimelineDay(
        day: day,
        date: date,
        wordCount: dayTotals.wordCount,
        sessionCount: dayTotals.sessionCount
      )
    }
  }

  static func momentum(
    for document: TalkifyUsageDocument,
    referenceDate: Date,
    calendar: Calendar
  ) -> TalkifyUsageMomentum {
    let days = timeline(
      for: document,
      referenceDate: referenceDate,
      calendar: calendar,
      dayCount: 14
    )
    let previousDays = days.prefix(7)
    let currentDays = days.suffix(7)

    return TalkifyUsageMomentum(
      currentWordCount: currentDays.reduce(0) { $0 + $1.wordCount },
      previousWordCount: previousDays.reduce(0) { $0 + $1.wordCount },
      activeDayCount: currentDays.count { $0.wordCount > 0 },
      sessionCount: currentDays.reduce(0) { $0 + $1.sessionCount }
    )
  }

  static func heatmap(
    for document: TalkifyUsageDocument,
    referenceDate: Date,
    calendar: Calendar,
    weekCount: Int = 16
  ) -> [TalkifyUsageHeatmapDay] {
    guard weekCount > 0 else { return [] }

    let today = calendar.startOfDay(for: referenceDate)
    guard let currentWeekStart = calendar.dateInterval(
      of: .weekOfYear,
      for: today
    )?.start,
    let firstDay = calendar.date(
      byAdding: .weekOfYear,
      value: -(weekCount - 1),
      to: currentWeekStart
    ) else {
      return []
    }

    let wordsByDay = document.days.reduce(into: [TalkifyUsageDay: Int]()) { result, usage in
      result[usage.day, default: 0] += max(usage.wordCount, 0)
    }

    return (0..<(weekCount * 7)).compactMap { offset in
      guard let date = calendar.date(byAdding: .day, value: offset, to: firstDay) else {
        return nil
      }
      let day = TalkifyUsageDay(date: date, calendar: calendar)
      return TalkifyUsageHeatmapDay(
        day: day,
        wordCount: wordsByDay[day, default: 0],
        isFuture: calendar.compare(date, to: today, toGranularity: .day) == .orderedDescending
      )
    }
  }

  private static func streaks(
    in days: [TalkifyDailyUsage],
    referenceDate: Date,
    calendar: Calendar
  ) -> (current: Int, longest: Int) {
    let activeDays = Set(days.lazy.filter {
      $0.sessionCount > 0 && $0.wordCount > 0
    }.map(\.day))
    guard !activeDays.isEmpty else { return (0, 0) }

    let sortedDays = activeDays.sorted()
    var longest = 1
    var run = 1

    for index in sortedDays.indices.dropFirst() {
      let previous = sortedDays[sortedDays.index(before: index)]
      if day(after: previous, calendar: calendar) == sortedDays[index] {
        run += 1
        longest = max(longest, run)
      } else {
        run = 1
      }
    }

    let today = TalkifyUsageDay(date: referenceDate, calendar: calendar)
    let startDay: TalkifyUsageDay?
    if activeDays.contains(today) {
      startDay = today
    } else if let yesterday = day(before: today, calendar: calendar),
         activeDays.contains(yesterday) {
      startDay = yesterday
    } else {
      startDay = nil
    }

    var current = 0
    var cursor = startDay
    while let day = cursor, activeDays.contains(day) {
      current += 1
      cursor = self.day(before: day, calendar: calendar)
    }

    return (current, longest)
  }

  private struct DayTotals {
    var wordCount = 0
    var sessionCount = 0
  }

  private static func totalsByDay(in days: [TalkifyDailyUsage]) -> [TalkifyUsageDay: DayTotals] {
    days.reduce(into: [TalkifyUsageDay: DayTotals]()) { result, usage in
      result[usage.day, default: DayTotals()].wordCount += max(usage.wordCount, 0)
      result[usage.day, default: DayTotals()].sessionCount += max(usage.sessionCount, 0)
    }
  }

  private static func day(after day: TalkifyUsageDay, calendar: Calendar) -> TalkifyUsageDay? {
    adjustedDay(day, value: 1, calendar: calendar)
  }

  private static func day(before day: TalkifyUsageDay, calendar: Calendar) -> TalkifyUsageDay? {
    adjustedDay(day, value: -1, calendar: calendar)
  }

  private static func adjustedDay(
    _ day: TalkifyUsageDay,
    value: Int,
    calendar: Calendar
  ) -> TalkifyUsageDay? {
    guard let date = day.date(in: calendar),
       let adjustedDate = calendar.date(byAdding: .day, value: value, to: date) else {
      return nil
    }
    return TalkifyUsageDay(date: adjustedDate, calendar: calendar)
  }
}
