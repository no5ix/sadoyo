// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Charts
import SwiftUI

/// Local-only usage metrics shared with the dictation controller.
struct TalkifyInsightsSettingsView: View {
    @State private var tracker = TalkifyUsageTracker.shared

    private var summary: TalkifyUsageSummary { tracker.summary() }

    var body: some View {
        let timeline = tracker.timeline(dayCount: 14)
        let heatmap = tracker.heatmap(weekCount: 16)
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                metric("Words dictated", value: summary.totalWords.formatted())
                metric("Sessions", value: summary.completedSessions.formatted())
                metric("Speaking time", value: "\(Int(summary.totalSpeakingDuration / 60)) min")
                metric("Average pace", value: "\(Int(summary.averageWordsPerMinute.rounded())) WPM")
                metric("Current streak", value: "\(summary.currentStreak) days")
                metric("Longest streak", value: "\(summary.longestStreak) days")
            }

            GroupBox("Words per day · Last 14 days") {
                if timeline.allSatisfy({ $0.wordCount == 0 }) {
                    ContentUnavailableView("No dictation data yet", systemImage: "chart.bar", description: Text("Complete a dictation session to see your daily word count."))
                        .frame(minHeight: 130)
                } else {
                    Chart {
                        ForEach(timeline) { day in
                            BarMark(
                                x: .value("Date", day.date, unit: .day),
                                y: .value("Words", day.wordCount)
                            )
                            .foregroundStyle(Color.accentColor.gradient)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                        }
                    }
                    .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { AxisValueLabel(format: .dateTime.month(.abbreviated).day()) } }
                    .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) }
                    .frame(height: 160)
                }
            }

            GroupBox("Sessions per day") {
                Chart {
                    ForEach(timeline) { day in
                        LineMark(
                            x: .value("Date", day.date, unit: .day),
                            y: .value("Sessions", day.sessionCount)
                        )
                        .interpolationMethod(.monotone)
                        PointMark(
                            x: .value("Date", day.date, unit: .day),
                            y: .value("Sessions", day.sessionCount)
                        )
                    }
                }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { AxisValueLabel(format: .dateTime.month(.abbreviated).day()) } }
                .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) }
                .frame(height: 140)
            }

            GroupBox("Activity · Last 16 weeks") {
                ScrollView(.horizontal) {
                    LazyHGrid(rows: Array(repeating: GridItem(.fixed(10), spacing: 3), count: 7), spacing: 3) {
                        ForEach(heatmap) { day in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(day.isFuture || day.wordCount == 0
                                    ? Color.secondary.opacity(0.12)
                                    : Color.accentColor.opacity(min(0.25 + Double(day.wordCount) / 1000, 1)))
                                .frame(width: 10, height: 10)
                                .accessibilityLabel("\(day.day.id): \(day.wordCount) words")
                        }
                    }
                    .frame(height: 88, alignment: .leading)
                }
                .scrollIndicators(.hidden)
            }

            if let error = tracker.errorMessage {
                Text("Insights could not be loaded: \(error)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text("Insights are stored locally in Application Support/Talkify/usage.json. They contain usage totals, not transcript text.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .task { await tracker.load() }
    }

    private func metric(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
    }
}
