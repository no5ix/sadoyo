// swift-tools-version: 6.2
// SPDX-License-Identifier: GPL-2.0-only
// OmniWM sources are (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM,
// GPL-2.0-only. This manifest is Sadoyo's vendoring wrapper: it builds the
// upstream OmniWM engine as a static library that the Sadoyo app links, in
// place of upstream's executable app product. See NOTICE.

import PackageDescription

let package = Package(
    name: "OmniWMKit",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(name: "OmniWMKit", type: .static, targets: ["OmniWM"]),
        .library(name: "OmniWMNowPlaying", type: .dynamic, targets: ["OmniWMNowPlaying"])
    ],
    dependencies: [
        .package(path: "Vendor/swift-toml")
    ],
    targets: [
        // No-op stub of Ghostty's embedder API (upstream ships a Zig-built
        // GhosttyKit.xcframework that Sadoyo does not build). ghostty_init
        // fails, so OmniWM's Ghostty terminal provider disables itself and
        // the Kitty/Foot quake providers keep working.
        .target(
            name: "GhosttyKit",
            path: "GhosttyKit",
            publicHeadersPath: "include"
        ),
        .target(
            name: "OmniWMAutomation",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "OmniWMIPC",
            dependencies: ["OmniWMAutomation"],
            path: "Sources/OmniWMIPC",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "OmniWMLayerCorners",
            path: "Sources/OmniWMLayerCorners"
        ),
        .target(
            name: "OmniWMAudioTap",
            path: "Sources/OmniWMAudioTap"
        ),
        .target(
            name: "OmniWMNowPlaying",
            path: "Sources/OmniWMNowPlaying",
            linkerSettings: [
                .linkedFramework("Foundation")
            ]
        ),
        .target(
            name: "OmniWMLauncherSPI",
            path: "Sources/OmniWMLauncherSPI"
        ),
        .target(
            name: "OmniWMWiFiSPI",
            path: "Sources/OmniWMWiFiSPI",
            linkerSettings: [
                .linkedFramework("CoreWLAN")
            ]
        ),
        .target(
            name: "OmniWMLuau",
            path: "Sources/OmniWMLuau",
            exclude: ["LICENSE.txt", "lua_LICENSE.txt", "VERSION", "Bytecode/src/BytecodeGraph.cpp"],
            cxxSettings: [
                .headerSearchPath("Common/include"),
                .headerSearchPath("Ast/include"),
                .headerSearchPath("Bytecode/include"),
                .headerSearchPath("Compiler/include"),
                .headerSearchPath("VM/include"),
                .headerSearchPath("VM/src"),
                .unsafeFlags(["-O2"], .when(configuration: .debug))
            ]
        ),
        .target(
            name: "OmniWMScriptHost",
            dependencies: ["OmniWMLuau"],
            path: "Sources/OmniWMScriptHost",
            cxxSettings: [
                .headerSearchPath("../OmniWMLuau/Ast/include"),
                .headerSearchPath("../OmniWMLuau/Common/include"),
                .unsafeFlags(["-O2"], .when(configuration: .debug))
            ]
        ),
        .target(
            name: "OmniWMMetadata",
            dependencies: ["OmniWMScriptHost"]
        ),
        .target(
            name: "OmniWMCatalog",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "OmniWMMaterialColor",
            path: "Sources/OmniWMMaterialColor",
            cxxSettings: [
                .headerSearchPath(".")
            ]
        ),
        .target(
            name: "OmniWMShellCore",
            path: "Sources/OmniWMShellCore",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "OmniWM",
            dependencies: [
                "GhosttyKit",
                "OmniWMAutomation",
                "OmniWMIPC",
                "OmniWMAudioTap",
                "OmniWMCatalog",
                "OmniWMLayerCorners",
                "OmniWMLauncherSPI",
                "OmniWMWiFiSPI",
                "OmniWMMaterialColor",
                "OmniWMMetadata",
                "OmniWMScriptHost",
                "OmniWMShellCore",
                .product(name: "TOML", package: "swift-toml")
            ],
            path: "Sources/OmniWM",
            exclude: [
                "ScriptARCWorkload.swift", "ScriptARCWorkerLifetime.swift", "ScriptARCFocusWorkload.swift",
                "ScriptARCTopologyWorkload.swift", "ScriptARCWindowEvents.swift", "ScriptARCTimerWorkload.swift",
                "ScriptARCWindowTransactions.swift", "ScriptARCEventOwnership.swift", "ScriptARCSnapshotWorkload.swift",
                "ScriptARCWorkspaceKeys.swift", "ScriptARCDwindleWorkload.swift", "ScriptARCGatherWorkload.swift",
                "ScriptARCNamedModeWorkload.swift", "ScriptARCStoreWorkload.swift", "ScriptARCMarkWorkload.swift",
                "ScriptARCDetailsPlatform.swift", "ScriptARCWorkspaceActionWorkload.swift",
                "ScriptARCWorkspaceScrollWorkload.swift", "ScriptARCOrdinaryNiriReconcile.swift",
                "ScriptARCRuleApplyWorkload.swift", "ScriptARCShellControlWorkload.swift",
                "ScriptARCLayoutChangedWorkload.swift", "ScriptARCHeldKeyWorkload.swift",
                "ScriptARCOneShotModeWorkload.swift", "ScriptARCWidgetFlexWorkload.swift",
                "ScriptARCAppEvents.swift", "ScriptARCWindowGeometry.swift", "ScriptARCShortcutYield.swift",
                "ScriptARCCalibration.swift", "ScriptARCLaunchCapture.swift", "ScriptARCBatchWorkload.swift",
                "ScriptARCPlacementAdmission.swift", "ScriptARCGesturePreviews.swift", "ScriptARCProviderApproval.swift"
            ],
            resources: [
                .process("Resources"),
                .copy("ShellDefault"),
                .copy("ShellApps")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
                .interoperabilityMode(.C),
                .unsafeFlags([
                    "-Xfrontend", "-disable-round-trip-debug-types"
                ])
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("QuartzCore"),
                .linkedLibrary("z"),
                .linkedLibrary("c++")
            ]
        )
    ],
    cxxLanguageStandard: .cxx17
)
