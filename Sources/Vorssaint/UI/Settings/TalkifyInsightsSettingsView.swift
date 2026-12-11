// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Local-only usage metrics shared with the dictation controller.
struct TalkifyInsightsSettingsView: View {
    @State private var tracker = TalkifyUsageTracker.shared

    private var summary: TalkifyUsageSummary { tracker.summary() }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                metric("Words dictated", value: summary.totalWords.formatted())
                metric("Sessions", value: summary.completedSessions.formatted())
                metric("Speaking time", value: "\(Int(summary.totalSpeakingDuration / 60)) min")
                metric("Average pace", value: "\(Int(summary.averageWordsPerMinute.rounded())) WPM")
                metric("Current streak", value: "\(summary.currentStreak) days")
                metric("Longest streak", value: "\(summary.longestStreak) days")
            }

            GroupBox("Last 14 days") {
                VStack(spacing: 7) {
                    ForEach(tracker.timeline(dayCount: 14)) { day in
                        HStack {
                            Text(day.date.formatted(date: .abbreviated, time: .omitted))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(day.wordCount.formatted())
                                .monospacedDigit()
                            Text("words")
                                .foregroundStyle(.secondary)
                        }
                        .font(.callout)
                    }
                }
                .padding(.vertical, 4)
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
