// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.
/// The waveform looks the user can choose, each mimicking a reference
/// implementation, all fed by the same live level history:
/// - Article: "Writing a High-Performance Audio Wave in SwiftUI" — the
///   original bar architecture.
/// - Silver: our styling of the same bars.
/// - Capsules / Chart Line / Chart Area: jonathanjr3/AudioWaveform's chart
///   types (Chart Line carries its own conveyor renderer and treatment).
/// - Dots / Curve: lkora/WaveformScrubber's DotDrawer and BezierCurveDrawer.
/// - Filled: AudioKit/Waveform's min/max region.
///
/// The classic Siri 9 multi-wave Talkify prototyped here is gone: the artwork
/// it was built to sit beside carries no license, and the view is deleted. A
/// stored 'Siri Wave' pick resolves to no case, and `TalkifySettings` reads
/// that back as `.chartLine`, the default.
///
/// rawValue is the UserDefaults value existing picks are stored under —
/// renaming a case silently resets that preference.
// Deliberately not availability-gated: this is Settings-visible data, and
// the Talkify settings page is built and rendered on macOS 14.
enum TalkifyHUDWaveformStyle: String, CaseIterable {
  case article = "Article"
  case silver = "Silver"
  case capsules = "Capsules"
  case chartLine = "Chart Line"
  case chartArea = "Chart Area"
  case dots = "Dots"
  case curve = "Curve"
  case filled = "Filled"
}
