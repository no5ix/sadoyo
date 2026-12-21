#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Vorssaint
"""Minimal msgfmt shim (po -> mo) for the ghostty-rootshell build sandbox.

Usage: msgfmt -o <output|-> input.po

Produces a GNU .mo catalog: magic 0x950412de, N strings, two offset tables
of (length, offset) pairs relative to each table's start. Used by
Tools/build-rootshell-kit.sh when the host has no gettext: Zig's build
graph shells out to msgfmt for the app bundle's localization, a step that
is not part of the vendored slice this script produces.
"""
import ast
import struct
import sys


def unquote(text):
    value = ast.literal_eval(text.strip())
    if isinstance(value, bytes):
        return value.decode("utf-8")
    return value


def parse_po(path):
    messages = {}
    msgid = None
    msgstr = None
    mode = None

    def flush():
        nonlocal msgid, msgstr
        if msgid is not None and msgstr is not None:
            messages[msgid] = msgstr
        msgid = None
        msgstr = None

    with open(path, "rb") as handle:
        for raw in handle.read().decode("utf-8", "replace").splitlines():
            line = raw.strip()
            if line.startswith("msgid ") and not line.startswith("msgid["):
                flush()
                mode = "id"
                msgid = unquote(line[6:])
            elif line.startswith("msgstr["):
                # Plural forms are not used by ghostty's catalogs; keep the
                # first form so the entry is not dropped.
                flush()
                mode = "str"
                msgstr = ""
                mode = None
                msgstr = ""
                # consume continuation lines into msgstr below
                mode = "str"
            elif line.startswith("msgstr "):
                mode = "str"
                msgstr = unquote(line[7:])
            elif line.startswith('"'):
                if mode == "id" and msgid is not None:
                    msgid += unquote(line)
                elif mode == "str" and msgstr is not None:
                    msgstr += unquote(line)
            # comments, blanks, msgctxt, fuzzy: ignored
    flush()
    return messages


def generate(messages):
    keys = sorted(messages.keys())
    ids = b""
    strs = b""
    ids_entries = []
    strs_entries = []
    for key in keys:
        encoded = key.encode("utf-8")
        ids_entries.append((len(encoded), len(ids)))
        ids += encoded + b"\0"
    for key in keys:
        encoded = messages[key].encode("utf-8")
        strs_entries.append((len(encoded), len(strs)))
        strs += encoded + b"\0"
    count = len(keys)
    ids_base = 28 + 16 * count
    strs_base = ids_base + sum(len(k.encode("utf-8")) + 1 for k in keys)
    ids_table = b"".join(
        struct.pack("<II", length, ids_base + offset) for length, offset in ids_entries
    )
    strs_table = b"".join(
        struct.pack("<II", length, strs_base + offset) for length, offset in strs_entries
    )
    header = struct.pack(
        "<IiiIIII",
        0x950412DE,
        0,
        count,
        28,                      # offsets table for originals
        28 + len(ids_table),     # offsets table for translations
        0,
        28 + len(ids_table) + len(strs_table),
    )
    return header + ids_table + strs_table + ids + strs


def main():
    args = sys.argv[1:]
    output = None
    inputs = []
    index = 0
    while index < len(args):
        arg = args[index]
        if arg == "-o":
            index += 1
            output = args[index]
        elif arg.startswith("-"):
            pass
        else:
            inputs.append(arg)
        index += 1
    if not inputs:
        raise SystemExit("msgfmt: no input")
    data = generate(parse_po(inputs[-1]))
    if output in (None, "-"):
        sys.stdout.buffer.write(data)
    else:
        with open(output, "wb") as handle:
            handle.write(data)


if __name__ == "__main__":
    main()
