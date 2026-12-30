// Adapted from Talkify by Tornike Gomareli.
// Copyright (c) 2026 Tornike Gomareli. Licensed under the MIT License.
// See ThirdPartyNotices/Talkify-MIT-LICENSE.
//
// SADOYO keeps this reducer independent of AppKit, SwiftUI, and services so
// gesture timing and session races can be tested without a live microphone.

import Foundation

/// The Direct Dictation session's state machine as a pure reducer: actions
/// in, state transition inside, effects out. No clocks (instants ride in on
/// actions), no services, no tasks — which is what makes the gesture and
/// race rules (quick-tap latching, finish-queued-while-starting,
/// escape-while-starting, the never-auto-stop rule) unit-testable
/// (TalkifyDictationSessionMachineTests).
///
/// DirectDictationController owns the impure half: it translates monitor
/// events into actions, runs the begin guards, and executes the returned
/// effects against the speech service, HUD, and insertion. Async completions
/// come back as new actions. (ADR-0006: MV + local reducers.)
struct TalkifyDictationSessionMachine {
  enum Gesture: Equatable {
    case held(startedAt: ContinuousClock.Instant)
    case latched

    var isLatched: Bool {
      if case .latched = self { return true }
      return false
    }
  }

  enum State: Equatable {
    case idle
    case starting(Gesture)
    case recording(Gesture)
    case finishing
    case cancelling
  }

  enum Action: Equatable {
    case triggerPressed(now: ContinuousClock.Instant)
    case triggerReleased(now: ContinuousClock.Instant)
    case menuToggled(now: ContinuousClock.Instant)
    /// Escape ends the session through the same finish path as the stop
    /// gesture, but the transcript is discarded: nothing is inserted.
    case escapePressed(now: ContinuousClock.Instant)
    case readAloudPressed
    /// The controller's begin guards (prepared, permissions, secure
    /// field) passed and the target is captured.
    case beginApproved
    case beginRejected
    case recognitionStarted(now: ContinuousClock.Instant)
    /// Recognition failed while starting, finishing, or mid-session.
    /// `wasCancelled` covers the torn-down start task.
    case recognitionFailed(wasCancelled: Bool)
    case updateReceived
    /// The terminal reset after a finish inserted, a cancel completed,
    /// or a failure was shown.
    case sessionEnded
  }

  enum Effect: Equatable {
    /// Run the begin guards; feed back `beginApproved` or `beginRejected`.
    case checkAndBegin
    case beginRecognition
    /// End recognition and close the island. `deliversText: false` is
    /// the Escape path: the finalization and closing run, the transcript
    /// is dropped.
    case finishRecognition(speakingDuration: TimeInterval, deliversText: Bool)
    case cancelRecognition
    case setEscapeCapture(Bool)
    case showListening(latched: Bool)
    case showLatched
    case showLiveText
    case showFinalizing
    case notifyRecording(Bool)
    case triggerReadAloud
  }

  /// Releasing the trigger before this counts as a quick tap and latches
  /// the session (CONTEXT.md).
  static let tapThreshold = Duration.milliseconds(250)

  private(set) var state = State.idle

  private var pendingGesture: Gesture?
  private var finishWhenStarted = false
  private var finishDeliversText = true
  private var recordingStartedAt: ContinuousClock.Instant?

  var isSessionActive: Bool {
    state != .idle
  }

  mutating func reduce(_ action: Action) -> [Effect] {
    switch action {
    case let .triggerPressed(now):
      return triggerPressed(now: now)
    case let .triggerReleased(now):
      return triggerReleased(now: now)
    case let .menuToggled(now):
      return menuToggled(now: now)
    case let .escapePressed(now):
      return escapePressed(now: now)
    case .readAloudPressed:
      return state == .idle ? [.triggerReadAloud] : []
    case .beginApproved:
      return beginApproved()
    case .beginRejected:
      pendingGesture = nil
      return []
    case let .recognitionStarted(now):
      return recognitionStarted(now: now)
    case let .recognitionFailed(wasCancelled):
      return recognitionFailed(wasCancelled: wasCancelled)
    case .updateReceived:
      return updateReceived()
    case .sessionEnded:
      return reset()
    }
  }

  private mutating func triggerPressed(now: ContinuousClock.Instant) -> [Effect] {
    switch state {
    case .idle:
      pendingGesture = .held(startedAt: now)
      return [.checkAndBegin]
    case .starting(.latched):
      finishWhenStarted = true
      return []
    case .recording(.latched):
      return finish(now: now, delivering: true)
    case .starting(.held), .recording(.held), .finishing, .cancelling:
      return []
    }
  }

  private mutating func triggerReleased(now: ContinuousClock.Instant) -> [Effect] {
    switch state {
    case let .starting(.held(startedAt)):
      if startedAt.duration(to: now) < Self.tapThreshold {
        state = .starting(.latched)
        return [.showLatched]
      }
      finishWhenStarted = true
      return []
    case let .recording(.held(startedAt)):
      if startedAt.duration(to: now) < Self.tapThreshold {
        state = .recording(.latched)
        return [.showLatched]
      }
      return finish(now: now, delivering: true)
    case .idle, .starting(.latched), .recording(.latched), .finishing, .cancelling:
      return []
    }
  }

  private mutating func menuToggled(now: ContinuousClock.Instant) -> [Effect] {
    switch state {
    case .idle:
      pendingGesture = .latched
      return [.checkAndBegin]
    case .starting:
      finishWhenStarted = true
      return []
    case .recording:
      return finish(now: now, delivering: true)
    case .finishing, .cancelling:
      return []
    }
  }

  /// Escape reuses the stop gesture's path: a recording session finalizes
  /// and closes like a release, and a session that is still starting
  /// queues that finish. The transcript is discarded.
  private mutating func escapePressed(now: ContinuousClock.Instant) -> [Effect] {
    switch state {
    case .idle, .finishing, .cancelling:
      return []
    case .starting:
      finishWhenStarted = true
      finishDeliversText = false
      return []
    case .recording:
      return finish(now: now, delivering: false)
    }
  }

  private mutating func beginApproved() -> [Effect] {
    guard state == .idle, let gesture = pendingGesture else { return [] }
    pendingGesture = nil
    state = .starting(gesture)
    finishWhenStarted = false
    finishDeliversText = true
    recordingStartedAt = nil
    return [
      .setEscapeCapture(true),
      .showListening(latched: gesture.isLatched),
      .notifyRecording(true),
      .beginRecognition,
    ]
  }

  private mutating func recognitionStarted(now: ContinuousClock.Instant) -> [Effect] {
    switch state {
    case let .starting(gesture):
      state = .recording(gesture)
      recordingStartedAt = now
      if finishWhenStarted {
        return finish(now: now, delivering: finishDeliversText)
      }
      // A recording session ends only on an explicit gesture, Escape, or a
      // hard recognition failure. Nothing in the reducer times it out.
      return []
    case .idle, .recording, .finishing, .cancelling:
      return []
    }
  }

  private mutating func recognitionFailed(wasCancelled: Bool) -> [Effect] {
    if wasCancelled {
      return reset()
    }
    guard isSessionActive else { return [] }
    state = .cancelling
    return [
      .setEscapeCapture(false),
      .cancelRecognition,
    ]
  }

  private mutating func updateReceived() -> [Effect] {
    guard isSessionActive else { return [] }

    // The recognizer emits its final results while the session finishes;
    // the band already says "Finalizing…" and must not flash the draft.
    if state == .finishing {
      return []
    }
    return [.showLiveText]
  }

  private mutating func finish(now: ContinuousClock.Instant, delivering: Bool) -> [Effect] {
    guard case .recording = state else { return [] }
    let speakingDuration = recordingStartedAt.map {
      Self.timeInterval(for: $0.duration(to: now))
    } ?? 0
    state = .finishing
    return [
      .setEscapeCapture(false),
      .showFinalizing,
      .finishRecognition(speakingDuration: speakingDuration, deliversText: delivering),
    ]
  }

  private mutating func reset() -> [Effect] {
    state = .idle
    pendingGesture = nil
    finishWhenStarted = false
    finishDeliversText = true
    recordingStartedAt = nil
    return [.setEscapeCapture(false), .notifyRecording(false)]
  }

  private static func timeInterval(for duration: Duration) -> TimeInterval {
    let components = duration.components
    return Double(components.seconds) + Double(components.attoseconds) / 1e18
  }
}
