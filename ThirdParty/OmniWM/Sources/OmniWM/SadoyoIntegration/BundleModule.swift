// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
//
// Sadoyo integration shim. SwiftPM generates the `Bundle.module` resource
// accessor for its own builds; Sadoyo compiles this module with swiftc, so
// the accessor is provided here. Resources (brand images, ShellDefault,
// ShellApps, script headers, now-playing.pl) are staged by build.sh into
// OmniWMResources.bundle inside the app bundle.

import Foundation

extension Bundle {
    /// Mirrors SwiftPM's generated accessor for static builds: prefer the
    /// staged resource bundle, fall back to the app bundle.
    static var module: Bundle {
        if let url = Bundle.main.url(forResource: "OmniWMResources", withExtension: "bundle"),
           let resources = Bundle(url: url) {
            return resources
        }
        return Bundle.main
    }
}
