#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Vorssaint
#
# Regenerates the vendored GhosttyKit native-macOS slice used by the
# Rootshell terminal feature.
#
# The engine rootshell ships is kitknox's Ghostty fork
# (https://github.com/kitknox/ghostty-rootshell). rootshell's own app links
# prebuilt Mac Catalyst slices from
# https://github.com/kitknox/ghosttykit-rootshell (pinned 0.2.41, built from
# ghostty-rootshell commit 04103942818e7a5f8decc3bc7d8993d2c89bda26). Those
# slices are ios-macabi only and cannot link into a native macOS binary, so
# this script builds the SAME source revision with the upstream Zig
# xcframework step for the native macOS target.
#
# Output: ThirdParty/Rootshell/GhosttyKit/GhosttyKit.xcframework
#         (macos-arm64 slice: libghostty.a + Headers/ghostty.h + module.modulemap)
#
# Requirements: network access, ~2 GB free, Apple clang. Zig 0.17.x is
# downloaded (SHA-256 verified) into the work directory if not passed with
# --zig. The build is retried on failure: Zig 0.17.1's dependency fetch
# occasionally crashes on new macOS releases and its cache resumes the work.
#
# The script applies three confined-runner patches to the downloaded fork
# tree before building (idempotent; harmless on normal hosts):
#   - src/build/MetallibStep.zig: metal clang-module-cache + TMPDIR override
#   - src/build/LibtoolStep.zig:  libtool via xcrun + TMPDIR override
#   - src/build/libsystem_override.sh: TMPDIR override, mktemp replacement

set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"

GHOSTTY_REPO="https://github.com/kitknox/ghostty-rootshell"
GHOSTTY_COMMIT="04103942818e7a5f8decc3bc7d8993d2c89bda26"
ZIG_VERSION="0.17.1"
ZIG_SHA256="75f1bc7a1e9852f17ec9a0c1895f767c4ec56d46bc8a834920eece1d0359dd8d"
ZIG_BIN=""
WORK_DIR=".scratch/rootshell-kit"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --zig) ZIG_BIN="$2"; shift 2 ;;
        --work-dir) WORK_DIR="$2"; shift 2 ;;
        *) echo "usage: $0 [--zig <path>] [--work-dir <path>]" >&2; exit 1 ;;
    esac
done

mkdir -p "$WORK_DIR"

if [[ -z "$ZIG_BIN" ]]; then
    ZIG_DIR="$WORK_DIR/zig-aarch64-macos-$ZIG_VERSION"
    if [[ ! -x "$ZIG_DIR/zig" ]]; then
        echo "▸ Downloading Zig $ZIG_VERSION…"
        curl -sL -o "$WORK_DIR/zig.tar.xz" \
            "https://ziglang.org/download/$ZIG_VERSION/zig-aarch64-macos-$ZIG_VERSION.tar.xz"
        echo "$ZIG_SHA256  $WORK_DIR/zig.tar.xz" | shasum -a 256 -c -
        tar xJf "$WORK_DIR/zig.tar.xz" -C "$WORK_DIR"
    fi
    ZIG_BIN="$PWD/$ZIG_DIR/zig"
fi

SRC="$WORK_DIR/ghostty-rootshell-$GHOSTTY_COMMIT"
if [[ ! -f "$SRC/build.zig" ]]; then
    echo "▸ Downloading ghostty-rootshell $GHOSTTY_COMMIT…"
    curl -sL -o "$WORK_DIR/ghostty.tar.gz" \
        "$GHOSTTY_REPO/archive/$GHOSTTY_COMMIT.tar.gz"
    tar xzf "$WORK_DIR/ghostty.tar.gz" -C "$WORK_DIR"
fi

echo "▸ Applying confined-runner patches to the fork tree…"
python3 - "$SRC" <<'PATCHER'
import sys

src = sys.argv[1]

def patch(path, replacements):
    full = f"{src}/{path}"
    with open(full) as handle:
        text = handle.read()
    applied = 0
    for marker, old, new in replacements:
        if marker in text:
            continue
        assert old in text, f"{path}: anchor not found:\n{old[:120]}"
        text = text.replace(old, new)
        applied += 1
    if applied:
        with open(full, "w") as handle:
            handle.write(text)
    print(f"  {path}: {applied} patch(es)")

# 1. MetallibStep.zig: metal clang-module-cache override + TMPDIR env for
#    the metal/metallib run steps.
patch("src/build/MetallibStep.zig", [
    (
        "SADOYO_CLANG_MODULE_CACHE",
        """    if (platform_version_arg) |arg| {
        run_ir.addArgs(&.{b.fmt(
            "{s}={s}",
            .{ arg, min_version },
        )});
    }
""",
        """    if (platform_version_arg) |arg| {
        run_ir.addArgs(&.{b.fmt(
            "{s}={s}",
            .{ arg, min_version },
        )});
    }

    // SADOYO PATCH: sandboxed environments cannot write the default clang
    // module cache, which makes the metal compiler fail. Allow overriding it.
    if (run_ir.getEnvMap().get("SADOYO_CLANG_MODULE_CACHE")) |cache| {
        run_ir.addArg(b.fmt("-fmodules-cache-path={s}", .{cache}));
    }
""",
    ),
    (
        'run_lib.setEnvironmentVariable("TMPDIR", tmp)',
        """    run_lib.addFileArg(output_ir);
    run_lib.step.dependOn(&run_ir.step);
""",
        """    run_lib.addFileArg(output_ir);
    run_lib.step.dependOn(&run_ir.step);

    // SADOYO PATCH: SADOYO_TMPDIR redirects TMPDIR for the metal/metallib
    // tools, whose tool caches live in the per-user temp dir.
    if (run_ir.getEnvMap().get("SADOYO_TMPDIR")) |tmp| {
        run_ir.setEnvironmentVariable("TMPDIR", tmp);
        run_lib.setEnvironmentVariable("TMPDIR", tmp);
    }
""",
    ),
])

# 2. LibtoolStep.zig: run libtool through xcrun with a TMPDIR override.
patch("src/build/LibtoolStep.zig", [
    (
        'run_step.addArgs(&.{ "/usr/bin/xcrun", "libtool", "-static", "-o" });',
        """    const run_step = RunStep.create(b, b.fmt("libtool {s}", .{opts.name}));
    run_step.addArgs(&.{ "libtool", "-static", "-o" });""",
        """    const run_step = RunStep.create(b, b.fmt("libtool {s}", .{opts.name}));
    run_step.addArgs(&.{ "/usr/bin/xcrun", "libtool", "-static", "-o" });
    // SADOYO PATCH: confined runners cannot write xcrun's per-user tool cache.
    if (run_step.getEnvMap().get("SADOYO_TMPDIR")) |tmp| {
        run_step.setEnvironmentVariable("TMPDIR", tmp);
    }""",
    ),
    (
        # ranlib sub-step: marker is the inserted SADOYO comment.
        "// SADOYO PATCH: see the libtool step above.",
        """    const run_step = RunStep.create(
        b,
        b.fmt("ranlib {s} #{d}", .{ step_name, index }),
    );
    run_step.addArgs(&.{""",
        """    const run_step = RunStep.create(
        b,
        b.fmt("ranlib {s} #{d}", .{ step_name, index }),
    );
    // SADOYO PATCH: see the libtool step above.
    if (run_step.getEnvMap().get("SADOYO_TMPDIR")) |tmp| {
        run_step.setEnvironmentVariable("TMPDIR", tmp);
    }
    run_step.addArgs(&.{""",
    ),
])

# 3. libsystem_override.sh: TMPDIR override + mktemp replacement.
patch("src/build/libsystem_override.sh", [
    (
        "SADOYO_PATCH_TMPDIR",
        """LC_ALL=C
export LC_ALL""",
        """LC_ALL=C
export LC_ALL

# SADOYO_PATCH_TMPDIR: confined runners cannot write the per-user
# /var/folders temp dir that an unset TMPDIR falls back to. When
# SADOYO_TMPDIR is set, point TMPDIR (and therefore xcrun's tool cache)
# at it.
if [ -n "${SADOYO_TMPDIR:-}" ]; then
  TMPDIR="$SADOYO_TMPDIR"
  export TMPDIR
fi""",
    ),
    (
        "SADOYO_PATCH_MKTEMP",
        'tmp="$(/usr/bin/mktemp -d)"',
        """# SADOYO_PATCH_MKTEMP: mktemp's -d form resolves through
# confstr(_CS_DARWIN_USER_TEMP_DIR) when TMPDIR is absent, which confined
# runners cannot write. Make a directory under the exported TMPDIR instead.
sadoyo_dir="${TMPDIR%/}"
[ -n "$sadoyo_dir" ] || sadoyo_dir=/tmp
tmp="$sadoyo_dir/libsystem_override.$$"
/bin/mkdir -m 700 -p "$tmp\"""",
    ),
])
PATCHER

echo "▸ Building native macOS GhosttyKit (this takes a while; retries resume)…"
cd "$SRC"
export ZIG_GLOBAL_CACHE_DIR="$ROOT/$WORK_DIR/zig-global-cache"
export ZIG_LOCAL_CACHE_DIR="$SRC/.zig-cache"
# The build graph shells out to gettext's msgfmt for the app bundle's
# localization, a step that is not part of the vendored slice. Hosts without
# gettext get the repository's po->mo shim.
if ! command -v msgfmt >/dev/null 2>&1; then
    mkdir -p "$WORK_DIR/bin"
    cp "$ROOT/Tools/support/msgfmt-shim.py" "$WORK_DIR/bin/msgfmt"
    chmod +x "$WORK_DIR/bin/msgfmt"
    export PATH="$ROOT/$WORK_DIR/bin:$PATH"
fi
# See the patcher above: the fork's build steps read these two variables.
METAL_CACHE="$ROOT/$WORK_DIR/clang-module-cache"
SANDBOX_TMP="$ROOT/$WORK_DIR/tmp"
mkdir -p "$METAL_CACHE" "$SANDBOX_TMP"
export SADOYO_CLANG_MODULE_CACHE="$METAL_CACHE"
export SADOYO_TMPDIR="$SANDBOX_TMP"
ok=0
for attempt in 1 2 3 4 5 6 7 8; do
    echo "  attempt $attempt…"
    if "$ZIG_BIN" build \
        -Dxcframework-target=native \
        -Demit-xcframework=true \
        -Doptimize=ReleaseFast \
        -Dappstore=false \
        -Dsentry=false \
        -Dversion-string=0.2.41 \
        -Dlib-version-string=0.2.41; then
        ok=1
        break
    fi
done
# The Zig graph also builds the upstream .app bundle (via xcodebuild) for
# its own install step. That target is irrelevant here, and confined
# runners cannot run xcodebuild; the artifact we need is the xcframework.
if [[ "$ok" != 1 && -d macos/GhosttyKit.xcframework ]]; then
    ok=1
fi
if [[ "$ok" != 1 ]]; then
    echo "✗ Zig build failed after retries" >&2
    exit 1
fi

DEST_DIR="$ROOT/ThirdParty/Rootshell/GhosttyKit"
DEST="$DEST_DIR/GhosttyKit.xcframework"
rm -rf "$DEST"
mkdir -p "$(dirname "$DEST")"
ditto macos/GhosttyKit.xcframework "$DEST"
# Keep only the native macOS slice: the app links arm64 macOS only.
rm -rf "$DEST"/*simulator* 2>/dev/null || true
for slice in "$DEST"/*; do
    [[ -d "$slice" ]] || continue
    case "$(basename "$slice")" in
        macos-arm64*) ;;
        *) rm -rf "$slice" ;;
    esac
done
# Strip is cosmetic and some confined runners cannot write the tool's
# temporary files; a failed strip must not break regeneration.
xcrun strip -S "$DEST"/macos-arm64/libghostty.a 2>/dev/null || \
    echo "  (strip skipped; archive kept unstripped)"
echo "▸ Installed $DEST"
du -sh "$DEST"
