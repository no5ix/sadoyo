// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.
/// What the HUD does when the draft outgrows one line. CONTEXT.md flags this
/// as undecided; all three variants stay selectable until the pick is made
/// by feel.
enum TalkifyHUDLongDraftStyle: String, CaseIterable {
  /// One line, newest words visible, head truncated.
  case tailOnly = "Tail Only"
  /// Text wraps and the shape grows downward with it, capped at a few
  /// lines. The host window is already sized for the cap.
  case growDown = "Grow Down"
  /// One line whose font shrinks as the draft grows, truncating only after
  /// the scale floor is hit.
  case shrinkToFit = "Shrink to Fit"
}
