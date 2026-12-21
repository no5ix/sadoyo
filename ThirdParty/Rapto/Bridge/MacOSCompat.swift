// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Sadoyo: availability shims for the macOS 26-only Liquid Glass controls.
// Rapto's Xcode project targets macOS 26; Sadoyo's deployment target is
// macOS 14. Every patched site lives inside the theme's `.liquidGlass`
// branch, so on older systems these render the closest standard controls
// (bordered-prominent / bordered buttons, a regularMaterial surface) and the
// theme's own `.neumorphism` fallback is untouched. Marked at each call site
// with a `Sadoyo:` comment, the same convention as the other vendored trees.
import SwiftUI

extension View {
    @ViewBuilder
    func raptoGlassProminentButton() -> some View {
        if #available(macOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    func raptoGlassButton() -> some View {
        if #available(macOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }
}
