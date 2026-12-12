// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.
import Foundation
import os

/// Where the app says what it is doing.
///
/// It exists because it did not. When dictation stopped hearing anything on
/// Bluetooth, `AVAudioEngine` had stopped itself and said so to nobody: the
/// system log held not one line from this process, and finding it took four
/// throwaway binaries reproducing the audio stack outside the app (#129).
///
/// **Nothing that carries what the user said goes through here.** No
/// transcripts, no drafts, no clipboard contents, no prompt text, no dropped
/// file names. CONTEXT.md promises no history beyond the local usage metrics,
/// and a log holding dictated words breaks that promise whatever the level it
/// is written at, because `log show` reads them all.
///
/// `Logger` redacts interpolated values unless they are marked public, which
/// makes the safe thing the default. The rule on top of it: only durations,
/// states, locale identifiers, counts and error descriptions are ever marked
/// public, and anything derived from what was said is left redacted or simply
/// not logged. A length is fine; the text of that length is not.
enum TalkifyLog {
  /// The bundle the app is running as: Sadoyo owns its log domain, and the
  /// Developer variant is answered in the Developer domain. The categories are
  /// the feature's own, so a query for this feature's rows is unchanged.
  private static let subsystem = Bundle.main.bundleIdentifier ?? "com.sadoyo.app"

  /// Sessions beginning and ending, and how they ended.
  static let session = Logger(subsystem: subsystem, category: "session")
  /// The microphone: the engine, the audio route, and the rebuilds it forces.
  static let audio = Logger(subsystem: subsystem, category: "audio")
  /// Recognition: preparing a model, downloading one, finishing a transcript.
  static let speech = Logger(subsystem: subsystem, category: "speech")
  /// What becomes of finished text: shaping, translation, insertion.
  static let delivery = Logger(subsystem: subsystem, category: "delivery")
  /// The HUD shape: who holds it, and how the window layer answers.
  static let hud = Logger(subsystem: subsystem, category: "hud")
}
