// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// The trackpad gestures, each with its own switch. They are one
/// feature: a single event tap watches the trackpad's gesture stream, and the
/// recognizers below decide what a gesture means.
enum TrackpadGesture: String, CaseIterable, Codable {
    /// The native two-finger double-tap (Look Up & Data Detectors) passes
    /// through to macOS when enabled.
    case middleClick
    /// A clockwise two-finger circle closes the current window.
    case closeWindow
    /// A counterclockwise two-finger circle quits the current application.
    case quitApplication
    /// Two quick three-finger taps send the shortcut the user recorded.
    case threeFingerDoubleTap
    /// Two quick four-finger taps send the shortcut the user recorded.
    case fourFingerDoubleTap
}

extension TrackpadGesture {
    /// The finger count a double-tap gesture is armed for, nil for the
    /// gestures read from the system's own gesture stream. The count is what
    /// the middle click's tap mode has to be told about: a double tap is built
    /// out of two of its single taps.
    var doubleTapFingerCount: Int? {
        switch self {
        case .threeFingerDoubleTap: return 3
        case .fourFingerDoubleTap: return 4
        case .middleClick, .closeWindow, .quitApplication: return nil
        }
    }
}

/// Where a gesture event's pointer sits. The original gesture layer left the
/// screen edges to the hot-corner and hot-edge layer, so the same bands stay
/// quiet here: a circle started against the menu bar, the Dock, or a screen
/// edge is not a window command.
enum TrackpadGestureZone: Equatable {
    /// Not on any screen: the event belongs to whoever asked for it.
    case offScreen
    /// A screen edge band. A rotation that ends here is swallowed, because
    /// the user was clearly rotating and letting macOS rotate a PDF or a map
    /// halfway through a circle we already ate would be worse, and it does
    /// nothing of its own.
    case edge
    /// The open middle of a screen, where the gestures act.
    case open
}

/// What one contact frame decided about a finger-count double tap.
enum TrackpadDoubleTapOutcome: Equatable {
    /// Nothing decided: a touch is in progress, or the pad emptied between two
    /// taps that are still within the gap.
    case idle
    /// A clean tap ended and is kept as the first half of a pair.
    case firstTap
    /// A second clean tap ended inside the gap: send the shortcut.
    case fired
    /// The touch that ended was not a tap (too long, a swipe, a pinch, a finger
    /// that joined or left): the pair it belonged to is over.
    case notATap
    /// The first tap aged past the gap without a partner.
    case expired
}

/// What the rotation recognizer decided about one rotate event.
enum TrackpadRotationDecision: Equatable {
    /// Under the threshold: keep collecting, and swallow the event so the
    /// application never sees a half-finished circle.
    case accumulating
    /// Past the threshold, clockwise: close the current window.
    case closeWindow
    /// Past the threshold, counterclockwise: quit the current application.
    case quitApplication
    /// Past the threshold in a band where that direction does nothing. The
    /// accumulator reset and the event is swallowed.
    case ignored
    /// The pointer is on no screen, so nothing was recognized and the event
    /// passes through untouched.
    case passThrough
}

enum TrackpadGestureSupport {
    // MARK: - Rotation

    /// Degrees of accumulated rotation that decide the gesture. The slack is
    /// deliberate: a plain two-finger scroll emits no rotation at all, and a
    /// wobble nets out near zero, so an ordinary trackpad move cannot fire a
    /// window command.
    static let rotationThresholdDegrees: Double = 38

    /// Rotate events are summed over this sliding window. Long enough that a
    /// slow circle reaches the threshold at any speed, short enough that the
    /// previous circle is not still counted during the next one.
    static let rotationWindow: TimeInterval = 1

    /// The sign convention of `NSEvent.rotation`: positive turns
    /// counterclockwise and negative turns clockwise, so the running total
    /// picks the gesture by its sign.
    static func rotationDecision(summedDegrees: Double) -> TrackpadRotationDecision {
        guard summedDegrees.isFinite else { return .accumulating }
        if summedDegrees > rotationThresholdDegrees { return .quitApplication }
        if summedDegrees < -rotationThresholdDegrees { return .closeWindow }
        return .accumulating
    }

    /// The rotation recognizer's state: the rotate events of the last second,
    /// signed-summed, cleared the instant a circle is recognized.
    struct RotationAccumulator {
        private(set) var samples: [(degrees: Double, at: TimeInterval)] = []

        mutating func reset() { samples.removeAll(keepingCapacity: true) }

        /// Feeds one rotate event's rotation delta in degrees and answers what
        /// the running total means. The total is recomputed from the whole
        /// window every time, so rotations that cancel each other out never
        /// reach the threshold.
        mutating func consume(degrees: Double, at now: TimeInterval) -> TrackpadRotationDecision {
            guard degrees.isFinite else { return .accumulating }
            samples.append((degrees, now))
            // Events older than the window are dropped from the front, the way
            // a queue is: the gesture that produced them is over.
            while let first = samples.first, now - first.at > rotationWindow {
                samples.removeFirst()
            }
            let total = samples.reduce(0) { $0 + $1.degrees }
            let decision = Self.decision(for: total)
            if decision != .accumulating {
                // One firing per gesture: the next circle has to travel the
                // whole threshold from zero.
                reset()
            }
            return decision
        }

        static func decision(for total: Double) -> TrackpadRotationDecision {
            rotationDecision(summedDegrees: total)
        }
    }

    // MARK: - Pointer bands

    /// Width of the left, right, top and bottom bands, in points.
    static let edgeBandWidth: CGFloat = 8

    /// How far in from the sides the top and bottom bands stop, leaving the
    /// corners to the corners and clearing the Dock's usual reach.
    static let edgeBandInset: CGFloat = 88

    /// The band a gesture's pointer falls in, across every screen. `screens`
    /// are full frames in CoreGraphics coordinates, the space
    /// `CGEvent.location` and `NSEvent.mouseLocation`-flipped points use.
    static func zone(pointer: CGPoint, screens: [CGRect]) -> TrackpadGestureZone {
        guard let frame = screens.first(where: { $0.contains(pointer) }) else { return .offScreen }
        let local = CGPoint(x: pointer.x - frame.minX, y: pointer.y - frame.minY)
        if local.x <= edgeBandWidth || local.x >= frame.width - edgeBandWidth { return .edge }
        let insideHorizontally = local.x > edgeBandInset && local.x < frame.width - edgeBandInset
        if insideHorizontally
            && (local.y <= edgeBandWidth || local.y >= frame.height - edgeBandWidth) {
            return .edge
        }
        return .open
    }

    /// Whether a recognized rotation acts, given where the pointer was.
    static func rotationDecision(_ decision: TrackpadRotationDecision,
                                 zone: TrackpadGestureZone) -> TrackpadRotationDecision {
        switch (decision, zone) {
        case (.passThrough, _), (.accumulating, _):
            return decision
        case (.closeWindow, .open):
            return .closeWindow
        case (.quitApplication, .open):
            return .quitApplication
        default:
            // Recognized over an edge band, or on no screen: the circle is
            // spent and nothing happens.
            return .ignored
        }
    }

    // MARK: - Two-finger double-tap

    /// Applications where a middle click is destructive: in an editor the
    /// middle button pastes at the caret (and closes a tab in some), so the
    /// double-tap becomes what an editor's own "open the definition here"
    /// means: a click at the pointer, then the Go to Definition key.
    ///
    /// The original matched display names, which follow the system language,
    /// so both forms are accepted: the bundle identifier first, and the
    /// display name as a fallback for a copy installed under a different id.
    static let editorBundleIDs: Set<String> = [
        "com.microsoft.VSCode",
        "com.microsoft.VSCodeInsiders",
        "com.visualstudio.code.oss",
        "com.jetbrains.WebStorm",
        "com.jetbrains.pycharm",
        "com.jetbrains.CLion",
        "com.jetbrains.intellij",
        "com.jetbrains.intellij.ce",
        "com.jetbrains.rider",
    ]

    static let editorDisplayNames: Set<String> = [
        "Code", "WebStorm", "PyCharm", "Clion", "CLion",
        "IntelliJ IDEA", "IntelliJ IDEA CE", "Rider",
    ]

    static func isEditorApplication(bundleID: String?, displayName: String?) -> Bool {
        if let bundleID, editorBundleIDs.contains(bundleID) { return true }
        if let displayName, editorDisplayNames.contains(displayName) { return true }
        return false
    }

    // MARK: - Three- and four-finger double tap
    //
    //  macOS has no gesture of its own that reports a three- or four-finger
    //  double tap: the system's gesture stream offers the two-finger
    //  double-tap (smartMagnify) and the two-finger circle (rotate) and
    //  nothing that counts fingers. Finger counts come from MultitouchSupport
    //  contact frames, read once for the app by MultitouchContactRelay, and a
    //  double tap is assembled here out of two taps of exactly the gesture's
    //  finger count.
    //
    //  The limits are the middle-click tap mode's own numbers on purpose
    //  (MiddleClickSupport.tapMaxDuration and friends): the pad, the finger
    //  counts and what counts as a swipe or a pinch are the same, and two
    //  features that disagree about what a tap is would make the pad feel
    //  broken. MiddleClickSupport is not part of this file's test build, so
    //  the numbers are restated and the tests here pin them.

    /// A touch of the right count that lasts longer than this is a rest or a
    /// press, not a tap.
    static let doubleTapMaxTapDuration: TimeInterval = 0.35

    /// How far the fingers' average position may travel (normalized trackpad
    /// units) in one tap. A four-finger horizontal swipe is macOS's own Space
    /// switch and travels far past this.
    static let doubleTapMovementLimit: Float = 0.03

    /// How much the fingers' spread may change in one tap: a pinch keeps its
    /// centroid still, so the movement limit alone would let Launchpad and
    /// show-desktop fire a shortcut.
    static let doubleTapSpreadChangeLimit: Float = 0.04

    /// The quiet the first tap may be followed by. Past it the second tap is a
    /// new gesture's beginning, not the second half of this one. Measured from
    /// the end of the first tap to the start of the second, so the second tap's
    /// own travel time is not charged to the gap.
    static let doubleTapMaxGap: TimeInterval = 0.30

    /// What one contact frame did to one finger count's double tap.
    static func doubleTapDecision(hasOpenTap: Bool,
                                  tapDuration: TimeInterval,
                                  maxMovement: Float,
                                  maxSpreadChange: Float,
                                  disqualified: Bool,
                                  gapSinceFirstTap: TimeInterval?) -> TrackpadDoubleTapOutcome {
        guard hasOpenTap else {
            // Nothing to judge: a lone first tap that has aged past the gap
            // stops being the first half of anything.
            if let gapSinceFirstTap, gapSinceFirstTap > doubleTapMaxGap { return .expired }
            return .idle
        }
        guard !disqualified,
              tapDuration > 0, tapDuration <= doubleTapMaxTapDuration,
              maxMovement <= doubleTapMovementLimit,
              maxSpreadChange <= doubleTapSpreadChangeLimit else {
            // A swipe, a pinch, a press, a touch that gained a finger: this is
            // not a tap, so the pair it belonged to is over.
            return .notATap
        }
        guard let gapSinceFirstTap else { return .firstTap }
        return gapSinceFirstTap <= doubleTapMaxGap ? .fired : .firstTap
    }

    /// One finger count's double tap: two taps of exactly that many fingers,
    /// the pad empty in between for less than the gap. The counts are 3 and 4,
    /// each with its own accumulator, because a frame that carries three
    /// fingers must not be judged as a four-finger touch that lost a finger.
    struct DoubleTapAccumulator {
        /// The finger count this accumulator recognizes: 3 or 4.
        let fingers: Int
        private var openTap: OpenTap?
        private var firstTapEndedAt: TimeInterval?

        private struct OpenTap {
            let start: TimeInterval
            var center: (x: Float, y: Float)?
            var startSpread: Float?
            var maxMovement: Float = 0
            var maxSpreadChange: Float = 0
            /// A normal multi-finger tap releases contacts one at a time.
            /// Once the count drops, a return to the full count means a finger
            /// rejoined and the gesture is no longer a clean tap.
            var isLifting = false
            /// Set when a finger joined/rejoined or the frame carried no
            /// readable position.
            var disqualified = false
        }

        init(fingers: Int) {
            self.fingers = fingers == 3 || fingers == 4 ? fingers : 0
        }

        /// True between the first tap ending and the second tap beginning.
        func hasPendingFirstTap(at now: TimeInterval) -> Bool {
            guard let firstTapEndedAt else { return false }
            return now - firstTapEndedAt <= TrackpadGestureSupport.doubleTapMaxGap
        }

        mutating func reset() {
            openTap = nil
            firstTapEndedAt = nil
        }

        /// Feeds one contact frame and answers what it decided. `geometry` is
        /// nil when the framework's touch layout moved and the positions could
        /// not be read, which disqualifies the touch: a double tap that sends a
        /// shortcut must not be guessed.
        mutating func consume(fingerCount: Int,
                              geometry: (center: (x: Float, y: Float), spread: Float)?,
                              at now: TimeInterval) -> TrackpadDoubleTapOutcome {
            guard fingers > 0, fingerCount >= 0 else { return .idle }

            if fingerCount == 0 {
                let outcome = Self.decision(hasOpenTap: openTap != nil,
                                            tap: openTap,
                                            endedAt: now,
                                            firstTapEndedAt: firstTapEndedAt)
                openTap = nil
                switch outcome {
                case .fired, .notATap, .expired:
                    firstTapEndedAt = nil
                case .firstTap:
                    firstTapEndedAt = now
                case .idle:
                    if let endedAt = firstTapEndedAt, now - endedAt > doubleTapMaxGap {
                        firstTapEndedAt = nil
                    }
                }
                return outcome
            }

            if fingerCount > fingers {
                // A fifth finger on a four-finger gesture: the touch is not
                // this gesture's, and neither is the tap that came before it.
                reset()
                return .idle
            }
            if fingerCount < fingers {
                // Contacts do not necessarily lift in the same frame. Keep
                // the candidate alive while the remaining fingers leave; a
                // later return to the full count is what disqualifies it.
                if var open = openTap {
                    open.isLifting = true
                    openTap = open
                }
                return .idle
            }
            if var open = openTap {
                if open.isLifting {
                    open.disqualified = true
                }
                if let geometry {
                    if let start = open.center {
                        open.maxMovement = max(open.maxMovement,
                                               abs(geometry.center.x - start.x),
                                               abs(geometry.center.y - start.y))
                    }
                    if let startSpread = open.startSpread {
                        open.maxSpreadChange = max(open.maxSpreadChange,
                                                   abs(geometry.spread - startSpread))
                    }
                } else {
                    open.disqualified = true
                }
                openTap = open
                return .idle
            }
            openTap = OpenTap(start: now,
                              center: geometry?.center,
                              startSpread: geometry?.spread,
                              disqualified: geometry == nil)
            return .idle
        }

        /// The judgement of a finished touch, kept as a function over the
        /// numbers so the thresholds can be tested without a trackpad.
        private static func decision(hasOpenTap: Bool,
                             tap: OpenTap?,
                             endedAt: TimeInterval,
                             firstTapEndedAt: TimeInterval?) -> TrackpadDoubleTapOutcome {
            doubleTapDecision(hasOpenTap: hasOpenTap,
                              tapDuration: tap.map { endedAt - $0.start } ?? 0,
                              maxMovement: tap?.maxMovement ?? 0,
                              maxSpreadChange: tap?.maxSpreadChange ?? 0,
                              disqualified: tap?.disqualified ?? true,
                              gapSinceFirstTap: firstTapEndedAt.map { (tap?.start ?? endedAt) - $0 })
        }
    }
}
