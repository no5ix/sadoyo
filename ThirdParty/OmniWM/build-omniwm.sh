#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Vorssaint
#
# Builds the vendored OmniWM window manager (github.com/OmniNull/OmniWM,
# GPL-2.0-only, see NOTICE) as static modules for the Sadoyo app, in the
# same style as the VV/OpenClip/TailRemote vendor builds in build.sh.
# Produces in $OMNIWM_OUT:
#   lib*.a + *.swiftmodule   the OmniWM engine modules (arm64, macOS 26)
#   libOmniWMNowPlaying.dylib the media Now-Playing helper (staged to Frameworks)
#   OmniWMResources.bundle   upstream's SwiftPM resources, staged to Resources
#
# Upstream builds the app with SwiftPM; Sadoyo's build pipeline is direct
# swiftc/clang invocations, so this script mirrors upstream's Package.swift
# target flags target by target. GhosttyKit is a no-op stub (see
# GhosttyKit/ghostty_stubs.c): the Ghostty provider reports unavailable.

set -euo pipefail
cd "$(dirname "$0")"

OUT="${OMNIWM_OUT:-../../build/omniwm}"
SDK="${SDK:?build.sh must export SDK}"
OPT="${OMNIWM_OPT:--O}"
TARGET="${OMNIWM_TARGET:-arm64-apple-macosx26.0}"
NPROC="$(sysctl -n hw.logicalcpu)"

# Same SDK-compatibility rule as build.sh: Swift can read the pinned SDK 26
# module interfaces when told the compiler version that produced them.
SDK_COMPAT_FLAGS=()
if [[ "$SDK" == "/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk" ]]; then
    SDK_COMPAT_FLAGS=(-Xfrontend -interface-compiler-version -Xfrontend 6.3.2)
fi
# SwiftUI's @Entry (and friends) are external macros; load the plugin in
# process, the way build.sh loads FoundationModelsMacros for OpenClip.
PLUGIN_DIR="$(xcrun --sdk macosx --show-sdk-platform-path)/Developer/usr/lib/swift/host/plugins"
for plugin in libSwiftUIMacros.dylib libObservationMacros.dylib libSwiftMacros.dylib; do
    if [[ -f "$PLUGIN_DIR/$plugin" ]]; then
        SDK_COMPAT_FLAGS+=(-load-plugin-library "$PLUGIN_DIR/$plugin")
    fi
done

mkdir -p "$OUT" "$OUT/cobj" "$OUT/swiftmodules" "$OUT/module-cache"
OBJ="$OUT/cobj"
SM="$OUT/swiftmodules"

CC_FLAGS=(-target "$TARGET" -isysroot "$SDK" -O2 -fPIC)
CXX_FLAGS=("${CC_FLAGS[@]}" -std=c++17)

# ---------------------------------------------------------------------------
# C / ObjC / C++ targets → one static archive + a Clang module map per module.
# ---------------------------------------------------------------------------
write_module_map() {
    local module="$1" kind="$2" map_header="$3"
    mkdir -p "$OUT/modules/$module"
    local map="$OUT/modules/$module/module.modulemap"
    rm -f "$map"
    print -r -- "module $module {" >> "$map"
    print -r -- "    $kind \"$map_header\"" >> "$map"
    print -r -- "    export *" >> "$map"
    print -r -- "}" >> "$map"
}

module_flags() {
    local module out_abs
    case "$OUT" in
        /*) out_abs="$OUT" ;;
        *) out_abs="$PWD/$OUT" ;;
    esac
    for module in "$@"; do
        print -r -- -Xcc "-fmodule-map-file=$out_abs/modules/$module/module.modulemap"
    done
}

echo "▸ OmniWM: compiling C targets…"

# GhosttyKit embedder API stub.
xcrun clang "${CC_FLAGS[@]}" -I GhosttyKit/include -c GhosttyKit/ghostty_stubs.c -o "$OBJ/ghostty_stubs.o"
xcrun libtool -static -o "$OUT/libGhosttyKit.a" "$OBJ/ghostty_stubs.o"
write_module_map GhosttyKit umbrella "$PWD/GhosttyKit/include"

# Small ObjC/C SPI targets.
for target in OmniWMLayerCorners OmniWMLauncherSPI OmniWMWiFiSPI; do
    objs=()
    for src in Sources/$target/*.m Sources/$target/*.c(N); do
        obj="$OBJ/${target}_$(basename "${src%.*}").o"
        xcrun clang "${CC_FLAGS[@]}" -fobjc-arc -I "Sources/$target/include" -c "$src" -o "$obj"
        objs+=("$obj")
    done
    xcrun libtool -static -o "$OUT/lib$target.a" "${objs[@]}"
    write_module_map "$target" umbrella "$PWD/Sources/$target/include"
done

# AudioTap: C + ObjC.
objs=()
for src in Sources/OmniWMAudioTap/*.c Sources/OmniWMAudioTap/*.m; do
    obj="$OBJ/OmniWMAudioTap_$(basename "${src%.*}").o"
    xcrun clang "${CC_FLAGS[@]}" -fobjc-arc -I Sources/OmniWMAudioTap/include -c "$src" -o "$obj"
    objs+=("$obj")
done
xcrun libtool -static -o "$OUT/libOmniWMAudioTap.a" "${objs[@]}"
write_module_map OmniWMAudioTap umbrella "$PWD/Sources/OmniWMAudioTap/include"

# MaterialColor (C++17, C ABI).
objs=()
for src in Sources/OmniWMMaterialColor/OmniWMMaterialColor.cpp Sources/OmniWMMaterialColor/cpp/**/*.cc Sources/OmniWMMaterialColor/cpp/**/*.cpp(N); do
    obj="$OBJ/MaterialColor_$(basename "${src%.*}").o"
    xcrun clang++ "${CXX_FLAGS[@]}" -I Sources/OmniWMMaterialColor -I Sources/OmniWMMaterialColor/include -c "$src" -o "$obj"
    objs+=("$obj")
done
xcrun libtool -static -o "$OUT/libOmniWMMaterialColor.a" "${objs[@]}"
write_module_map OmniWMMaterialColor header "$PWD/Sources/OmniWMMaterialColor/include/OmniWMMaterialColor.h"

# Luau VM (C++17, hidden from Swift behind OmniWMScriptHost's C ABI).
LUAU_INCLUDES=(
    -I Sources/OmniWMLuau/include
    -I Sources/OmniWMLuau/Common/include
    -I Sources/OmniWMLuau/Ast/include
    -I Sources/OmniWMLuau/Bytecode/include
    -I Sources/OmniWMLuau/Compiler/include
    -I Sources/OmniWMLuau/VM/include
    -I Sources/OmniWMLuau/VM/src
)
objs=()
for src in Sources/OmniWMLuau/**/*.cpp; do
    [[ "$src" == "Sources/OmniWMLuau/Bytecode/src/BytecodeGraph.cpp" ]] && continue
    obj="$OBJ/Luau_$(basename "${src%.*}").o"
    xcrun clang++ "${CXX_FLAGS[@]}" "${LUAU_INCLUDES[@]}" -c "$src" -o "$obj"
    objs+=("$obj")
done
xcrun libtool -static -o "$OUT/libOmniWMLuau.a" "${objs[@]}"
write_module_map OmniWMLuau umbrella "$PWD/Sources/OmniWMLuau/include"

# ScriptHost (C++ Luau host, C ABI).
objs=()
for src in Sources/OmniWMScriptHost/*.cpp; do
    obj="$OBJ/ScriptHost_$(basename "${src%.*}").o"
    xcrun clang++ "${CXX_FLAGS[@]}" -I Sources/OmniWMScriptHost -I Sources/OmniWMScriptHost/include \
        "${LUAU_INCLUDES[@]}" -c "$src" -o "$obj"
    objs+=("$obj")
done
xcrun libtool -static -o "$OUT/libOmniWMScriptHost.a" "${objs[@]}"
write_module_map OmniWMScriptHost header "$PWD/Sources/OmniWMScriptHost/include/OmniWMScriptHost.h"

# swift-toml's C++ core (C++ ABI, imported by the TOML Swift module).
xcrun clang++ "${CXX_FLAGS[@]}" -I Vendor/swift-toml/Sources/CTomlPlusPlus \
    -c Vendor/swift-toml/Sources/CTomlPlusPlus/ctoml.cpp -o "$OBJ/ctoml.o"
xcrun libtool -static -o "$OUT/libCTomlPlusPlus.a" "$OBJ/ctoml.o"
write_module_map CTomlPlusPlus header "$PWD/Vendor/swift-toml/Sources/CTomlPlusPlus/include/ctoml.h"

# ---------------------------------------------------------------------------
# Swift targets → static archives + swiftmodules.
# ---------------------------------------------------------------------------
swift_common=(
    "$OPT" -target "$TARGET" -sdk "$SDK" "${SDK_COMPAT_FLAGS[@]}"
    -module-cache-path "$OUT/module-cache"
    -I "$SM" -L "$OUT"
)
# OmniWM's modules share `package` visibility: they compile under one
# package name, like upstream's SwiftPM package does.
OMNIWM_PACKAGE_FLAGS=(-package-name "sadoyo-omniwm")

build_swift_module() {
    local module="$1" lang="$2" interop="$3"
    shift 3
    echo "  ▸ OmniWM: Swift module $module"
    local flags=("${swift_common[@]}" "${OMNIWM_PACKAGE_FLAGS[@]}" -swift-version "$lang" -module-name "$module")
    if [[ "$interop" != off ]]; then
        flags+=("-cxx-interoperability-mode=$interop")
    fi
    swiftc "${flags[@]}" "$@" \
        -emit-module -emit-module-path "$SM/$module.swiftmodule" \
        -emit-library -static -o "$OUT/lib$module.a"
}

echo "▸ OmniWM: compiling Swift modules…"
build_swift_module TOML 5 default -I Vendor/swift-toml/Sources/TOML Vendor/swift-toml/Sources/TOML/*.swift $(module_flags CTomlPlusPlus)
build_swift_module OmniWMAutomation 6 off Sources/OmniWMAutomation/*.swift
build_swift_module OmniWMIPC 6 off Sources/OmniWMIPC/*.swift
build_swift_module OmniWMShellCore 6 off Sources/OmniWMShellCore/*.swift
build_swift_module OmniWMCatalog 6 off Sources/OmniWMCatalog/*.swift
build_swift_module OmniWMMetadata 6 off Sources/OmniWMMetadata/*.swift $(module_flags OmniWMScriptHost)

# The engine module: mirrors upstream's exclude list (ScriptARC audit files),
# C interoperability, and the batch-mode treatment Sadoyo gives the app.
OMNIWM_EXCLUDE=(
    ScriptARCWorkload.swift ScriptARCWorkerLifetime.swift ScriptARCFocusWorkload.swift
    ScriptARCTopologyWorkload.swift ScriptARCWindowEvents.swift ScriptARCTimerWorkload.swift
    ScriptARCWindowTransactions.swift ScriptARCEventOwnership.swift ScriptARCSnapshotWorkload.swift
    ScriptARCWorkspaceKeys.swift ScriptARCDwindleWorkload.swift ScriptARCGatherWorkload.swift
    ScriptARCNamedModeWorkload.swift ScriptARCStoreWorkload.swift ScriptARCMarkWorkload.swift
    ScriptARCDetailsPlatform.swift ScriptARCWorkspaceActionWorkload.swift
    ScriptARCWorkspaceScrollWorkload.swift ScriptARCOrdinaryNiriReconcile.swift
    ScriptARCRuleApplyWorkload.swift ScriptARCShellControlWorkload.swift
    ScriptARCLayoutChangedWorkload.swift ScriptARCHeldKeyWorkload.swift
    ScriptARCOneShotModeWorkload.swift ScriptARCWidgetFlexWorkload.swift
    ScriptARCAppEvents.swift ScriptARCWindowGeometry.swift ScriptARCShortcutYield.swift
    ScriptARCCalibration.swift ScriptARCLaunchCapture.swift ScriptARCBatchWorkload.swift
    ScriptARCPlacementAdmission.swift ScriptARCGesturePreviews.swift ScriptARCProviderApproval.swift
)
is_excluded() {
    local base="$1" name
    for name in "${OMNIWM_EXCLUDE[@]}"; do
        [[ "$base" == "$name" ]] && return 0
    done
    return 1
}
OMNIWM_SWIFT=()
for src in Sources/OmniWM/**/*.swift; do
    is_excluded "$(basename "$src")" && continue
    OMNIWM_SWIFT+=("$src")
done
echo "  ▸ OmniWM: Swift module OmniWM (${#OMNIWM_SWIFT[@]} files)"
# Per-source object files, the way build.sh drives the app compile: batch mode
# plus a plain temp object dir loses objects before libtool archives them.
OMNIWM_OBJDIR="$OUT/swiftobj"
mkdir -p "$OMNIWM_OBJDIR"
OMNIWM_OFM="$OMNIWM_OBJDIR/output-file-map.json"
print -r -- '{' > "$OMNIWM_OFM"
print -r -- '  "": {' >> "$OMNIWM_OFM"
print -r -- "    \"swift-dependencies\": \"$OMNIWM_OBJDIR/master.swiftdeps\"" >> "$OMNIWM_OFM"
print -r -- '  }' >> "$OMNIWM_OFM"
for src in "${OMNIWM_SWIFT[@]}"; do
    artifact="${src//\//__}"
    artifact="${artifact%.swift}"
    print -r -- ',' >> "$OMNIWM_OFM"
    print -r -- "  \"$src\": {" >> "$OMNIWM_OFM"
    print -r -- "    \"object\": \"$OMNIWM_OBJDIR/$artifact.o\"," >> "$OMNIWM_OFM"
    print -r -- "    \"swift-dependencies\": \"$OMNIWM_OBJDIR/$artifact.swiftdeps\"" >> "$OMNIWM_OFM"
    print -r -- '  }' >> "$OMNIWM_OFM"
done
print -r -- '}' >> "$OMNIWM_OFM"
swiftc "${swift_common[@]}" "${OMNIWM_PACKAGE_FLAGS[@]}" -swift-version 6 -module-name OmniWM \
    -cxx-interoperability-mode=default \
    -enable-batch-mode -j "$NPROC" -incremental -output-file-map "$OMNIWM_OFM" \
    $(module_flags GhosttyKit OmniWMLayerCorners OmniWMAudioTap OmniWMLauncherSPI OmniWMWiFiSPI OmniWMMaterialColor OmniWMScriptHost CTomlPlusPlus) \
    -Xfrontend -disable-round-trip-debug-types \
    "${OMNIWM_SWIFT[@]}" \
    -emit-module -emit-module-path "$SM/OmniWM.swiftmodule" \
    -emit-library -static -o "$OUT/libOmniWM.a"

# ---------------------------------------------------------------------------
# Runtime helpers: the Now Playing dylib and the resource bundle.
# ---------------------------------------------------------------------------
echo "▸ OmniWM: linking OmniWMNowPlaying dylib…"
xcrun clang "${CC_FLAGS[@]}" -fobjc-arc -dynamiclib \
    -I Sources/OmniWMNowPlaying/include \
    -framework Foundation -framework AppKit -framework IOKit -framework CoreMedia \
    Sources/OmniWMNowPlaying/OmniWMNowPlaying.m \
    -o "$OUT/libOmniWMNowPlaying.dylib"

echo "▸ OmniWM: staging OmniWMResources.bundle…"
RES="$OUT/OmniWMResources.bundle/Contents/Resources"
rm -rf "$OUT/OmniWMResources.bundle"
mkdir -p "$RES"
rm -f "$OUT/OmniWMResources.bundle/Contents/Info.plist"
print -r -- '<?xml version="1.0" encoding="UTF-8"?>' > "$OUT/OmniWMResources.bundle/Contents/Info.plist"
print -r -- '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' >> "$OUT/OmniWMResources.bundle/Contents/Info.plist"
print -r -- '<plist version="1.0">' >> "$OUT/OmniWMResources.bundle/Contents/Info.plist"
print -r -- '<dict>' >> "$OUT/OmniWMResources.bundle/Contents/Info.plist"
print -r -- '    <key>CFBundleIdentifier</key>' >> "$OUT/OmniWMResources.bundle/Contents/Info.plist"
print -r -- '    <string>com.sadoyo.omniwm.resources</string>' >> "$OUT/OmniWMResources.bundle/Contents/Info.plist"
print -r -- '    <key>CFBundleName</key>' >> "$OUT/OmniWMResources.bundle/Contents/Info.plist"
print -r -- '    <string>OmniWMResources</string>' >> "$OUT/OmniWMResources.bundle/Contents/Info.plist"
print -r -- '    <key>CFBundlePackageType</key>' >> "$OUT/OmniWMResources.bundle/Contents/Info.plist"
print -r -- '    <string>BNDL</string>' >> "$OUT/OmniWMResources.bundle/Contents/Info.plist"
print -r -- '</dict>' >> "$OUT/OmniWMResources.bundle/Contents/Info.plist"
print -r -- '</plist>' >> "$OUT/OmniWMResources.bundle/Contents/Info.plist"
cp -R Sources/OmniWM/Resources/* "$RES/"
cp -R Sources/OmniWM/ShellDefault "$RES/ShellDefault"
cp -R Sources/OmniWM/ShellApps "$RES/ShellApps"

echo "✓ OmniWM modules ready in $OUT"
