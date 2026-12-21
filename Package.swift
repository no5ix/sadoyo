// swift-tools-version:5.9
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import PackageDescription

let package = Package(
    name: "Vorssaint",
    platforms: [.macOS(.v14)],
    targets: [
        .systemLibrary(
            name: "HIDEventSystem",
            path: "Sources/HIDEventSystem"
        ),
        .systemLibrary(
            name: "VMStatisticsCompat",
            path: "Sources/VMStatisticsCompat"
        ),
        .executableTarget(
            name: "Vorssaint",
            dependencies: ["VMStatisticsCompat", "HIDEventSystem"],
            path: "Sources/Vorssaint"
        ),
        // OpenClip's (GPL-3.0-or-later) selection popup sources, vendored
        // under ThirdParty/OpenClip. The app assembles them through build.sh's
        // module builder (Swift side + ObjC bridge) and links them into the
        // Vorssaint executable; this target exists only so editors index the
        // Swift sources.
        .target(
            name: "OpenClipKit",
            path: "ThirdParty/OpenClip/Sources/OpenClip"
        ),
        // Sill's (Apache-2.0) iOS Remote Desktop host sources, vendored under
        // ThirdParty/VV/Sources for the VV feature. The app assembles them
        // through build.sh's module builder; this target exists only for
        // editor indexing.
        .target(
            name: "VVKits",
            path: "ThirdParty/VV/Sources",
            exclude: ["VVKits.xcframework", "README.md"]
        ),
        // swift-toml (MIT), vendored under ThirdParty/OmniWM/Vendor for the
        // OmniWM feature's TOML parser. build.sh compiles the Swift and C++
        // sides into static libraries, the same shape as the OpenClipKit and
        // VVKits targets above; this target exists only for editor indexing.
        .target(
            name: "TOML",
            path: "ThirdParty/OmniWM/Vendor/swift-toml/Sources/TOML"
        ),
        // OmniWM's (GPL-2.0-only) tiling-window-manager sources, vendored
        // under ThirdParty/OmniWM for the OmniWM feature. build.sh assembles
        // them through ThirdParty/OmniWM/build-omniwm.sh; this target exists
        // only for editor indexing.
        .target(
            name: "OmniWMKit",
            path: "ThirdParty/OmniWM/Sources",
            exclude: ["README.md"],
            sources: ["OmniWM", "OmniWMIPC", "OmniWMAutomation", "OmniWMShellCore",
                "OmniWMCatalog", "OmniWMMetadata", "OmniWMWiFiSPI", "OmniWMLauncherSPI",
                "OmniWMAudioTap", "OmniWMLayerCorners", "OmniWMMaterialColor",
                "OmniWMScriptHost", "OmniWMLuau", "GhosttyKit", "CTomlPlusPlus"]
        )
    ]
)
