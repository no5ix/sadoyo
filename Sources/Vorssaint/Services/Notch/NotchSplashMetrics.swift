// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// What the engine measured, in the engine's own words, for one reading.
///
/// The three measuring cards each show two figures and two lines: the speed of
/// the work in hand, and the average over the whole of the engine's running.
/// The engine answers the speed of the work in hand directly when it carries a
/// batch block, and a figure taken from the engine cannot drift from the
/// engine's own idea of what it is doing. A build that carries no batch block -
/// the schema the server answers now - still reports its cumulative counters,
/// the tokens moved and the wall time the engine spent moving them, and over a
/// window of readings their difference is the throughput of that window, which
/// `NotchSplashRateTracker` measures. The window, its minimum span and its
/// division guards belong to the app, and they exist to answer nothing rather
/// than to invent a number: a window whose engine clock did not move, a counter
/// begun again, and an engine that is not the one the window began in all
/// answer no figure.
///
/// A batch block the server marks valid is a well-formed measurement, not a
/// promise that the batch is running now: an engine at rest keeps the rate of
/// the batch it finished last, and answers a lifetime average beside it. So the
/// figures of the present are asked of the reading's activity as well: the
/// endpoint says what it has in hand, and a figure of the present is kept only
/// while it says it has something in hand. The same rule keeps a measured rate -
/// a window of counters outlives the work it measured, and a window measured
/// over an engine at rest is a figure of what the engine has done.
///
/// Four rules keep the cards honest, and all four are about absence:
///
/// * A field the server does not carry is nil, and its line and its figure are
///   left empty. A card with no figures says it has no measurements.
/// * A batch the server marks not valid, and a rate that is not a number, are
///   not measurements of the present, and the current line stays empty. The
///   measured rate takes a batch block's place only when the server answers
///   none, and only over a reading that says the engine has work in hand.
/// * Nothing is carried forward as if it were current. A reading that has gone
///   stale, and a session begun over an engine that is not the one the last
///   reading came from, leave the figures empty until a reading answers; the
///   chart's line stops, and does not continue on the strength of the last
///   figure it had.
/// * A number that is not in the reading is never invented: no zero, no
///   smoothing, no filling of a gap.
struct NotchSplashLiveMetrics: Equatable {
    /// The decode batch in hand, tokens per second, as the engine timed it.
    var decode: Double?
    /// The prefill batch in hand, tokens per second.
    var prefill: Double?
    /// Time to first token, in seconds, at the two percentiles the engine names.
    var ttftP50: Double?
    var ttftP95: Double?

    static let empty = NotchSplashLiveMetrics()

    /// The figures of one reading. A batch the server marks not valid leaves
    /// that current figure nil, and the measured rate of the window is taken in
    /// a batch block's place only when the server answers none at all. The
    /// averages beside them are read from the status by the card, not copied
    /// into these.
    ///
    /// `present` is the reading's own answer about the engine's present: work in
    /// hand on any of the counts the endpoint keeps. A batch rate measured over an
    /// engine that says it has nothing in hand is the last batch's, so its current
    /// figure is left empty: a valid measurement is not proof that it is running.
    /// A measured rate is kept by the same rule, because a window of counters can
    /// reach back over a stretch the engine no longer has in hand, and by the
    /// batch's own rule about its number: a measured rate that is not finite and
    /// positive is no figure of the present. The percentiles of finished requests
    /// are not figures of the present at all, and the reading of them does not
    /// depend on `present`.
    static func current(_ metrics: NotchSplashStatus.Metrics, present: Bool,
                        measuredDecode: Double? = nil,
                        measuredPrefill: Double? = nil) -> NotchSplashLiveMetrics {
        NotchSplashLiveMetrics(
            decode: present
                ? (metrics.hasCurrentDecodeBatch ? metrics.currentDecodeBatchTokensPerSecond
                    : stripDecodeSpeed(current: measuredDecode)) : nil,
            prefill: present
                ? (metrics.hasCurrentPrefillBatch ? metrics.currentPrefillBatchTokensPerSecond
                    : stripDecodeSpeed(current: measuredPrefill)) : nil,
            ttftP50: NotchSplashSupport.ttftSeconds(milliseconds: metrics.ttftMilliseconds),
            ttftP95: NotchSplashSupport.ttftSeconds(milliseconds: metrics.ttftP95Milliseconds)
        )
    }

    /// The decode speed the island's strip shows: the batch in hand, and nothing
    /// beside it. The closed island is a reading of what the engine is doing, so
    /// an engine with no batch in hand has no speed to show, and the engine's
    /// average over the whole of its running is never taken in the batch's place:
    /// it is a figure of what the engine has done, and it outlives every quiet
    /// stretch. The card of four readings is where the two are shown apart, and
    /// it keeps the average while the engine rests.
    static func stripDecodeSpeed(current: Double?) -> Double? {
        guard let current, current.isFinite, current > 0 else { return nil }
        return current
    }
}

// MARK: - The window of counters

/// The throughput of a window of readings, measured from the engine's own
/// cumulative counters.
///
/// The endpoint answers a lifetime average - `decode_tokens_per_second` says
/// what the model has moved across the whole of its running - and it moves too
/// slowly to read as the machine's behaviour now. A build that carries no batch
/// block reports the tokens moved and the wall time the engine spent moving
/// them: `decode_output_tokens` over `decode_wall_ms`, and
/// `prefill_input_tokens` over `prefill_wall_ms`. Between the first and the
/// last mark of a window those counters make the throughput of that window:
/// the engine's own numbers, read over the engine's own clock.
///
/// Five cases keep the figure honest, and each of them is a reading and not a
/// number:
///
/// * An engine that is not the one the window began in - a restart, an address
///   that moved - empties the window, because a difference across two engines
///   is not a measurement of either.
/// * A counter that came in below the mark it stood at is a counter begun
///   again, and empties the window for the same reason. It is never subtracted.
/// * A window in which the engine's own clock did not move is a window in
///   which no work was done: nothing is being decoded, and the figure is
///   missing, and not zero.
/// * A window too short to carry a rate - one reading, a few milliseconds -
///   answers nothing, because the figure it would give is a spike and not a
///   throughput.
/// * The same counters twice add no mark, so a server that is asked again
///   while it does nothing cannot thicken a line.
struct NotchSplashRateTracker: Equatable {
    /// One reading of the counters, at the moment it was answered.
    struct Reading: Equatable {
        let at: Date
        let instanceKey: String
        let decodeTokens: Int64?
        let decodeWallMilliseconds: Double?
        let prefillTokens: Int64?
        let prefillWallMilliseconds: Double?
    }

    /// One mark of the counters, kept for the window.
    private struct Mark: Equatable {
        let at: Date
        let decodeTokens: Int64?
        let decodeWall: Double?
        let prefillTokens: Int64?
        let prefillWall: Double?
    }

    /// The last measured throughput of each kind, and nil when nothing in the
    /// window measures one.
    private(set) var decode: Double?
    private(set) var prefill: Double?

    private var marks: [Mark] = []
    private var instanceKey: String?

    /// The window a rate is measured over: long enough that a single short
    /// generation does not read as a sustained throughput, short enough that a
    /// change in the engine shows.
    static let window: TimeInterval = 60
    /// A span of readings shorter than this carries no rate: the figure it
    /// would give is one batch's speed, which is the spike the window exists
    /// to avoid.
    static let minimumSpan: TimeInterval = 2
    /// A wall-time difference shorter than this carries no rate: the division
    /// is then a ratio of milliseconds, and one token turns it into a
    /// four-figure throughput.
    static let minimumWallMilliseconds = 250.0
    /// Marks kept, so a server read a second apart is a bounded array and not
    /// a growing one.
    static let maximumMarks = 240

    var isEmpty: Bool { marks.isEmpty }
    /// How many marks the window holds, which is what a rate is measured over.
    var markCount: Int { marks.count }

    /// One reading, which may open a window, extend it, close it, or empty it.
    mutating func observe(_ reading: Reading) {
        // An engine that is not the one the window was measured in.
        if instanceKey != nil, instanceKey != reading.instanceKey { reset() }
        instanceKey = reading.instanceKey

        let mark = Mark(at: reading.at,
                        decodeTokens: reading.decodeTokens,
                        decodeWall: finite(reading.decodeWallMilliseconds),
                        prefillTokens: reading.prefillTokens,
                        prefillWall: finite(reading.prefillWallMilliseconds))
        // The same counters again: nothing moved, so nothing new is measured
        // and no mark is added, whatever the clock says - a poll of a server
        // that has not moved is one measurement, not two. The window is asked
        // again: a rate that has aged out of it is over, and an idle stretch
        // is answered by nothing and not by the last figure it left behind.
        if let last = marks.last, last.at <= mark.at, sameCounters(last, mark) {
            trim(to: mark.at)
            decode = measure(field: .decode)
            prefill = measure(field: .prefill)
            return
        }
        if let last = marks.last, last.at >= mark.at { return }
        // A counter below the mark it stood at is a counter begun again: the
        // window is emptied, and this reading is where the measuring starts.
        if let last = marks.last, wentBackwards(last, mark) { marks.removeAll() }
        marks.append(mark)
        trim(to: mark.at)
        decode = measure(field: .decode)
        prefill = measure(field: .prefill)
    }

    /// A figure the window does not measure: a restart, a session begun over a
    /// running engine, a server that stopped answering.
    mutating func reset() {
        marks.removeAll()
        instanceKey = nil
        decode = nil
        prefill = nil
    }

    // MARK: The measuring

    private enum Field {
        case decode, prefill
    }

    private static func counters(_ field: Field) -> (Mark) -> (Int64?, Double?) {
        switch field {
        case .decode: return { ($0.decodeTokens, $0.decodeWall) }
        case .prefill: return { ($0.prefillTokens, $0.prefillWall) }
        }
    }

    /// The two counters a rate needs, of one mark: nil when the mark lacks
    /// either, which is a server that does not report the field.
    private static func pair(_ field: Field, _ mark: Mark) -> (tokens: Int64, wall: Double)? {
        let read = counters(field)(mark)
        guard let tokens = read.0, let wall = read.1, tokens >= 0 else { return nil }
        return (tokens, wall)
    }

    /// The rate of the window: the tokens moved between the oldest and newest
    /// marks that carry both counters, over the wall time the engine says it
    /// spent moving them. Nil is the honest answer for a window that measures
    /// nothing, and every idle stretch is one of these: the engine's own clock
    /// did not move, so nothing was decoded.
    private func measure(field: Field) -> Double? {
        guard let first = marks.first(where: { Self.pair(field, $0) != nil }),
              let last = marks.reversed().first(where: { Self.pair(field, $0) != nil }),
              first.at != last.at,
              let from = Self.pair(field, first), let to = Self.pair(field, last) else {
            return nil
        }
        let span = last.at.timeIntervalSince(first.at)
        let wall = to.wall - from.wall
        let moved = to.tokens - from.tokens
        guard span >= Self.minimumSpan, wall >= Self.minimumWallMilliseconds, moved >= 0 else {
            return nil
        }
        let rate = Double(moved) / wall * 1000
        guard rate.isFinite, rate >= 0 else { return nil }
        return rate
    }

    private func finite(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value >= 0 else { return nil }
        return value
    }

    private func sameCounters(_ before: Mark, _ after: Mark) -> Bool {
        before.decodeTokens == after.decodeTokens
            && before.decodeWall == after.decodeWall
            && before.prefillTokens == after.prefillTokens
            && before.prefillWall == after.prefillWall
    }

    /// A counter, or a wall clock, that came in below where it stood.
    private func wentBackwards(_ before: Mark, _ after: Mark) -> Bool {
        func below(_ previous: Double?, _ next: Double?) -> Bool {
            guard let previous, let next else { return false }
            return next < previous
        }
        func below(_ previous: Int64?, _ next: Int64?) -> Bool {
            guard let previous, let next else { return false }
            return next < previous
        }
        return below(before.decodeWall, after.decodeWall) || below(before.prefillWall, after.prefillWall)
            || below(before.decodeTokens, after.decodeTokens) || below(before.prefillTokens, after.prefillTokens)
    }

    private mutating func trim(to date: Date) {
        let from = date.addingTimeInterval(-Self.window)
        if let first = marks.first, first.at < from { marks.removeAll { $0.at < from } }
        if marks.count > Self.maximumMarks { marks.removeFirst(marks.count - Self.maximumMarks) }
    }
}
