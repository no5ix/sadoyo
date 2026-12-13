// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The arithmetic of a closing island, measured the long way.
///
/// Dictation opens and closes the island at twice its resting width, and
/// twice that again with the live translation on, so its springs travel
/// farther than any other presentation's. The motion's duration is found by
/// sampling, and the samples are asked for in the turn that installs the
/// spring, on the thread the island's material follows: a scan that ran to
/// the two second ceiling for every presentation spent most of its samples on
/// a motion that had already ended.
struct NotchMotionCollapseTests {
    static func run(_ suite: TestSuite) {
        settlingTimeEndsEarlyWithTheSameAnswer(suite)
        settlingHorizonIsTheSpringsNotTheCeiling(suite)
        carriedFramesEndWhereTheMotionEnds(suite)
        materialLeadsTheShapeByOneFrame(suite)
    }

    /// A motion is settled when every side stays within half a point of its
    /// target. Past twice the slowest spring no side swings again, so the scan
    /// ends at its first settled sample; the answer is the full scan's.
    private static func settlingTimeEndsEarlyWithTheSameAnswer(_ suite: TestSuite) {
        let travels: [(CGSize, CGSize, Bool)] = [
            // A dictation closing, its translation doubled width and height.
            (CGSize(width: 1600, height: 140), CGSize(width: 200, height: 32), false),
            // The same dictation opening.
            (CGSize(width: 200, height: 32), CGSize(width: 1600, height: 140), false),
            // A strip fitting a reading, and a bare cutout.
            (CGSize(width: 1200, height: 32), CGSize(width: 1210, height: 32), true),
            (CGSize(width: 200, height: 32), CGSize(width: 200, height: 32), false),
            // A page closing a little way.
            (CGSize(width: 640, height: 420), CGSize(width: 620, height: 32), false),
        ]
        for (from, to, steady) in travels {
            let quick = NotchMotion.settlingTime(from: from, to: to, steady: steady)
            let scanned = settlingTimeByScanning(from: from, to: to, steady: steady)
            suite.expect(abs(quick - scanned) < 1.0 / 240,
                         "settling \(from.width) x \(from.height) to \(to.width) x \(to.height) "
                             + "answers \(quick), the full scan answers \(scanned)")
        }
    }

    /// The full scan to the ceiling, kept here so the horizon cannot drift
    /// into a shorter motion than the island runs.
    private static func settlingTimeByScanning(from: CGSize, to: CGSize, steady: Bool) -> TimeInterval {
        let step = 1.0 / 240
        var settled = step
        var time = step
        while time < 2 {
            let size = NotchMotion.size(at: time, from: from, to: to, steady: steady)
            if abs(size.width - to.width) > NotchMotion.settledDistance
                || abs(size.height - to.height) > NotchMotion.settledDistance {
                settled = time + step
            }
            time += step
        }
        return settled
    }

    /// The horizon a scan may stop at: twice the springs it runs, which is
    /// well inside the two second ceiling, and far outside the swing.
    private static func settlingHorizonIsTheSpringsNotTheCeiling(_ suite: TestSuite) {
        let from = CGSize(width: 1600, height: 140)
        let to = CGSize(width: 200, height: 32)
        let horizon = NotchMotion.settlingHorizon(from: from, to: to)
        suite.expect(horizon > NotchMotion.duration(from: from, to: to),
                     "the horizon lies past the swing, so no motion is cut short")
        suite.expect(horizon < 1.5, "the horizon is the springs, not the ceiling: \(horizon)s")
        suite.expect(NotchMotion.settlingTime(from: from, to: to) <= horizon + 1.0 / 240,
                     "the settling time is answered inside the horizon")
        let centred = NotchMotion.settlingHorizon(from: from, to: to, offsetting: true)
        suite.expect(centred >= horizon, "a centre still travelling keeps the scan alive")
    }

    /// A retarget of an island already moving samples the motion it is in.
    /// Its frames end at the target, as the motion's own settling does.
    private static func carriedFramesEndWhereTheMotionEnds(_ suite: TestSuite) {
        let begin: CFTimeInterval = 100
        let from = CGSize(width: 1600, height: 140)
        let to = CGSize(width: 900, height: 90)
        let timeline = NotchMotionTimeline(from: from, to: to, begin: begin)
        let frames = timeline.frames()
        suite.expect(frames.sizes.count >= 2, "a retarget is sampled")
        suite.expect(frames.sizes.last == to, "its frames end exactly at the target")
        suite.expect(frames.keyTimes.first == 0 && frames.keyTimes.last == 1, "its frames span its duration")
        suite.expect(frames.duration > 0 && frames.duration < 1.5,
                     "the retarget's duration is its springs, not the ceiling: \(frames.duration)s")
        let monotonicallyClosing = zip(frames.sizes, frames.sizes.dropFirst()).allSatisfy {
            $0.width >= $1.width - 0.001 && $0.height >= $1.height - 0.001 }
        suite.expect(monotonicallyClosing, "a shrinking island's samples never swing back out")
    }

    /// The island's material follows a display link on the main thread while
    /// its silhouette moves on the render server. It aims one frame ahead, so
    /// a dropped tick must not aim two frames ahead of a shape that kept
    /// going: the jump and snap back is what a closing island looks like when
    /// the main thread is busy.
    private static func materialLeadsTheShapeByOneFrame(_ suite: TestSuite) {
        let interval = 1.0 / 120
        let calm = NotchMotion.backdropAim(target: 1.0, timestamp: 1.0 - interval, interval: interval)
        suite.expect(abs(calm - (1.0 + interval)) < 1e-9, "the material aims one frame past the tick")
        let dropped = NotchMotion.backdropAim(target: 1.0, timestamp: 1.0 - 2 * interval, interval: interval)
        suite.expect(abs(dropped - (1.0 + interval)) < 1e-9,
                     "a dropped tick does not push the material two frames ahead of the shape")
        suite.expect(NotchMotion.backdropAim(target: 1.0, timestamp: 1.0, interval: 0) == 1.0,
                     "a tick with no reported interval aims at the screen it is preparing")
        suite.expect(NotchMotion.backdropAim(target: 1.0, timestamp: 1.5, interval: interval) == 1.0,
                     "a tick that arrives late is not aimed backwards")
    }
}
