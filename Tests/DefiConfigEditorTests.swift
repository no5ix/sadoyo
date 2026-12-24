// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

enum DefiConfigEditorTests {
    static func run(_ suite: TestSuite) {
        replacesExistingKey(suite)
        insertsIntoExistingSection(suite)
        createsMissingSection(suite)
        editsTopLevelMod(suite)
        ignoresArrayTables(suite)
        readsValues(suite)
    }

    private static func replacesExistingKey(_ suite: TestSuite) {
        let input = "# comment\n[layout]\ngaps = 4\ndefault_column_width = 0.5\n"
        let out = DefiConfigEditor.setValue(in: input, section: "layout", key: "gaps", value: "8")
        suite.expect(out.contains("gaps = 8"), "existing gaps assignment is replaced")
        suite.expect(out.contains("default_column_width = 0.5"), "sibling key is preserved")
        suite.expect(out.hasPrefix("# comment"), "leading comment is preserved")
    }

    private static func insertsIntoExistingSection(_ suite: TestSuite) {
        let input = "[input]\nfocus_follows_mouse = true\n\n[layout]\ngaps = 4\n"
        let out = DefiConfigEditor.setValue(in: input, section: "input", key: "scroll_gestures", value: "false")
        suite.expect(out.contains("scroll_gestures = false"), "new key is inserted")
        let gestureIndex = out.range(of: "scroll_gestures")!.lowerBound
        let layoutIndex = out.range(of: "[layout]")!.lowerBound
        suite.expect(gestureIndex < layoutIndex, "new key lands before the next section")
    }

    private static func createsMissingSection(_ suite: TestSuite) {
        let out = DefiConfigEditor.setValue(in: "mod = \"ctrl+alt\"\n", section: "animation", key: "enabled", value: "false")
        suite.expect(out.contains("[animation]"), "missing section is created")
        suite.expect(out.contains("enabled = false"), "key is written into the new section")
    }

    private static func editsTopLevelMod(_ suite: TestSuite) {
        let input = "mod = \"ctrl+alt\"\n\n[input]\nfocus_follows_mouse = true\n"
        let out = DefiConfigEditor.setValue(in: input, section: nil, key: "mod", value: "\"ctrl+alt+cmd\"")
        suite.expect(out.contains("mod = \"ctrl+alt+cmd\""), "top-level mod is replaced")
        suite.expect(out.contains("focus_follows_mouse = true"), "section content is untouched")
    }

    private static func ignoresArrayTables(_ suite: TestSuite) {
        let input = "[[rules]]\napp_id = \"com.example.app\"\nworkspace = \"dev\"\n"
        let out = DefiConfigEditor.setValue(in: input, section: "layout", key: "gaps", value: "6")
        suite.expect(out.contains("[[rules]]"), "array table survives")
        suite.expect(out.contains("[layout]\ngaps = 6"), "plain section is created instead of editing the array table")
    }

    private static func readsValues(_ suite: TestSuite) {
        let input = "[layout]\ngaps = 12\n\n[animation]\nenabled = true\n"
        suite.expect(DefiConfigEditor.value(in: input, section: "layout", key: "gaps") == "12", "reads gaps")
        suite.expect(DefiConfigEditor.value(in: input, section: "layout", key: "enabled") == nil, "does not leak keys across sections")
        suite.expect(DefiConfigEditor.tomlNumber(4) == "4" && DefiConfigEditor.tomlNumber(0.5) == "0.5", "number formatting")
        suite.expect(DefiConfigEditor.tomlString("ctrl+alt") == "\"ctrl+alt\"", "string quoting")
    }
}
