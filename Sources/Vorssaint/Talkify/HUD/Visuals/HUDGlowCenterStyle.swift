// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.
/// What lives inside the Edge Glow's shape while listening, a Settings pick.
///
/// The rotating orb Talkify prototyped here is gone: its `siri-*` imagesets
/// carry no license and imitate Apple's Siri artwork, so the case and the view
/// are deleted. A stored "Siri Orb" pick resolves to no case, and
/// `TalkifySettings` reads that back as `.particles`, the default — an old
/// pick degrades to the shipped look rather than crashing or showing nothing.
///
/// rawValue is the UserDefaults value existing picks are stored under.
// Deliberately not availability-gated: this is Settings-visible data, and
// the Talkify settings page is built and rendered on macOS 14.
enum TalkifyHUDGlowCenterStyle: String, CaseIterable {
  /// The compute-pipeline particle cloud chasing the beam's sweeping
  /// origin (TalkifyHUDParticleCloudView).
  case particles = "Particles"
}
