// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Carbon.HIToolbox
import Foundation

/// The rules behind the Vim-like keyboard and the Spotify advertisement muter.
///
/// Neither feature can be exercised from a test: one posts keystrokes to
/// whatever application is frontmost, the other writes a player's volume. The
/// table, the conflict rules, the remap arithmetic and the fade arithmetic are
/// where the defects live, so that is what is tested here.
enum VimKeyboardFeatureTests {
    static func run(_ suite: TestSuite) {
        testTable(suite)
        testConflicts(suite)
        testStorage(suite)
        testRemap(suite)
        testAdMuter(suite)
    }

    // MARK: - The table

    private static func testTable(_ suite: TestSuite) {
        let bindings = VimKeyboardSupport.bindings
        suite.expect(bindings.count == 47, "the table is the original's actions, less its two screenshot chords")
        suite.expect(Set(bindings.map(\.action)).count == bindings.count,
                     "no action appears twice in the table")
        suite.expect(Set(bindings.map(\.defaultShortcut)).count == bindings.count,
                     "no two actions ship with the same combination")
        suite.expect(Set(VimKeyboardAction.allCases.map(\.rawValue)).count
                        == VimKeyboardAction.allCases.count,
                     "action ids are unique, they are the storage keys")
        suite.expect(bindings.allSatisfy { $0.defaultShortcut.modifiers.hasPrimaryModifier },
                     "every shipped combination carries a modifier")
        suite.expect(bindings.allSatisfy { $0.defaultShortcut != VimKeyboardSupport.remapClearShortcut },
                     "the escape hatch is not also an action")
        suite.expect(VimKeyboardSupport.macroStepDelay == 0.06,
                     "a macro step is 0.06 seconds, as in the original")

        // A section the page draws has to have rows. `VimKeyboardCategory` names
        // the sections and the page iterates all of them, so a case with no
        // binding is a heading with nothing under it: the user reads a section
        // that does nothing and calls it broken. The line motion section lost
        // its rows this way once.
        suite.expect(VimKeyboardCategory.allCases.allSatisfy { category in
                        bindings.contains { $0.category == category } },
                     "every section of the page has rows under it")
        suite.expect(Set([VimKeyboardAction.lineStart, .lineEnd, .selectLineStart, .selectLineEnd]
                        .map(\.category)) == [.lineMotion],
                     "the row-end motions and their selections sit in the line motion section")

        suite.expect(VimKeyboardSupport.describe(
                        .stroke(VimKeyStroke([.option], Int64(kVK_LeftArrow), "←"))) == "⌥←",
                     "a row is labelled with the keycap it emits")

        // The keystroke an action posts is the whole feature. A row that emits
        // the arrow in the wrong direction is a movement key that lies.
        func strokes(_ action: VimKeyboardAction) -> VimKeyStroke? {
            guard case .stroke(let stroke)? = VimKeyboardSupport.binding(for: action)?.output else { return nil }
            return stroke
        }
        func emittedKeyCodes(_ binding: VimKeyboardBinding) -> [Int64] {
            switch binding.output {
            case .stroke(let stroke): return [stroke.keyCode]
            case .strokes(let strokes), .macro(let strokes): return strokes.map(\.keyCode)
            case .character: return []
            }
        }
        suite.expect(strokes(.moveUp)?.keyCode == Int64(kVK_UpArrow), "the up action posts Up")
        suite.expect(strokes(.moveDown)?.keyCode == Int64(kVK_DownArrow), "the down action posts Down")
        suite.expect(strokes(.wordLeft)?.modifiers == [.option], "word left is Option plus Left")
        suite.expect(strokes(.deleteWordRight)?.keyCode == Int64(kVK_ForwardDelete),
                     "delete word right is a forward delete")
        suite.expect(strokes(.deleteToLineStart)?.modifiers == [.command],
                     "delete to line start is Command plus Delete")
        suite.expect(strokes(.lineEnd)?.keyCode == Int64(kVK_ANSI_E), "line end is Control E")
        suite.expect(strokes(.selectWordRight)?.modifiers == [.option, .shift],
                     "select word right adds Shift to the motion")

        // The system rows post a keystroke the frontmost application answers. A
        // row that emits the redo chord while it is read as undo is a row the
        // user calls dead: in a document with nothing to redo, the redo chord
        // does nothing at all. The original's two screenshot chords posted
        // macOS's own screenshot keys and are gone; this app has a Screenshot
        // feature of its own, with its own rows.
        suite.expect(strokes(.undo)?.modifiers == [.command]
                        && strokes(.undo)?.keyCode == Int64(kVK_ANSI_Z),
                     "undo posts Command Z, the undo every document answers")
        suite.expect(strokes(.toggleComment)?.modifiers == [.command]
                        && strokes(.toggleComment)?.keyCode == Int64(kVK_ANSI_Slash),
                     "toggle comment posts Command slash, the chord the editors answer")
        suite.expect(bindings.allSatisfy { !emittedKeyCodes($0).contains(Int64(kVK_ANSI_4)) },
                     "no row posts the system screenshot key")
        suite.expect(bindings.allSatisfy { VimKeyboardAction(rawValue: $0.action.rawValue) != nil },
                     "every row names an action the table can act on")

        // A character row types text, so the glyph is the whole row: a shifted
        // pair that emits the plain glyph writes the wrong character into the
        // user's document. These six are the original's number-row and slash
        // bindings, Control 9, Control 0 and Control Slash with their Shift pairs.
        func typed(_ action: VimKeyboardAction) -> String? {
            guard case .character(let text)? = VimKeyboardSupport.binding(for: action)?.output else { return nil }
            return text
        }
        func chord(_ keyCode: Int, _ modifiers: GlobalShortcutModifiers) -> GlobalShortcut {
            GlobalShortcut(keyCode: Int64(keyCode), modifiers: modifiers)
        }
        suite.expect(typed(.openBracket) == "[" && typed(.openBrace) == "{"
                        && typed(.closeBracket) == "]" && typed(.closeBrace) == "}"
                        && typed(.backslash) == "\\" && typed(.pipe) == "|",
                     "the six character rows type the six characters they are named for")
        suite.expect(VimKeyboardSupport.binding(for: .openBracket)?.defaultShortcut == chord(kVK_ANSI_9, [.control])
                        && VimKeyboardSupport.binding(for: .openBrace)?.defaultShortcut
                            == chord(kVK_ANSI_9, [.control, .shift])
                        && VimKeyboardSupport.binding(for: .closeBracket)?.defaultShortcut
                            == chord(kVK_ANSI_0, [.control])
                        && VimKeyboardSupport.binding(for: .closeBrace)?.defaultShortcut
                            == chord(kVK_ANSI_0, [.control, .shift])
                        && VimKeyboardSupport.binding(for: .backslash)?.defaultShortcut
                            == chord(kVK_ANSI_Slash, [.control])
                        && VimKeyboardSupport.binding(for: .pipe)?.defaultShortcut
                            == chord(kVK_ANSI_Slash, [.control, .shift]),
                     "the six character rows ship on the keys the original bound them on")
        suite.expect(Set([VimKeyboardAction.openBracket, .openBrace, .closeBracket,
                          .closeBrace, .backslash, .pipe]
                        .map { VimKeyboardSupport.binding(for: $0)?.category }) == [.characters],
                     "the six character rows are filed under the characters section")

        // A macro is a sequence, and the sequence is the feature: select all,
        // select all, extend, delete. One step missing deletes the selection
        // of an application that had nothing selected.
        guard case .macro(let macro)? = VimKeyboardSupport.binding(for: .deleteAll)?.output else {
            suite.expect(false, "the delete all action is a macro")
            return
        }
        suite.expect(macro.count == 4, "delete all is the original's four steps")
    }

    // MARK: - Conflicts

    private static func testConflicts(_ suite: TestSuite) {
        // The shipped table is usable as it stands: a table that reported its
        // own rows as broken would put a page full of warnings in front of a
        // user who changed nothing.
        suite.expect(VimKeyboardSupport.assignments(VimKeyboardSupport.bindings
                        .reduce(into: [VimKeyboardAction: GlobalShortcut]()) {
                            $0[$1.action] = $1.defaultShortcut
                        }).allSatisfy(\.isUsable),
                     "the shipped table registers completely")

        var duplicated = VimKeyboardSupport.shortcuts()
        let first = VimKeyboardSupport.bindings[0].action
        let second = VimKeyboardSupport.bindings[1].action
        duplicated[second] = duplicated[first]!
        let assignments = VimKeyboardSupport.assignments(duplicated)
        suite.expect(assignments.first { $0.action == first }?.isUsable == true,
                     "the first row keeps a combination two rows ask for")
        suite.expect(assignments.first { $0.action == second }?.reason == .action(first),
                     "the second row says who owns the combination")

        var bare = VimKeyboardSupport.shortcuts()
        bare[second] = GlobalShortcut(keyCode: Int64(kVK_ANSI_K), modifiers: [])
        suite.expect(VimKeyboardSupport.assignments(bare).first { $0.action == second }?.reason == .needsModifier,
                     "a combination without a modifier is refused")

        var reserved = VimKeyboardSupport.shortcuts()
        reserved[second] = VimKeyboardSupport.remapClearShortcut
        suite.expect(VimKeyboardSupport.assignments(reserved).first { $0.action == second }?.reason == .reserved,
                     "the escape hatch cannot be taken by an action")
        suite.expect(!VimKeyboardSupport.activeShortcuts(reserved).contains { $0.0 == second },
                     "a refused row is not registered")
    }

    // MARK: - Storage

    private static func testStorage(_ suite: TestSuite) {
        let defaults = UserDefaults(suiteName: "com.vorssaint.tests.vim-keyboard")!
        defaults.removePersistentDomain(forName: "com.vorssaint.tests.vim-keyboard")
        let action = VimKeyboardAction.moveLeft
        let shipped = VimKeyboardSupport.binding(for: action)!.defaultShortcut
        suite.expect(VimKeyboardSupport.shortcut(for: action, defaults: defaults) == shipped,
                     "an unset row reads as the combination it ships with")

        let moved = GlobalShortcut(keyCode: Int64(kVK_ANSI_J), modifiers: [.control, .option])
        defaults.set(moved.storageValue, forKey: VimKeyboardSupport.storageKey(action))
        suite.expect(VimKeyboardSupport.shortcut(for: action, defaults: defaults) == moved,
                     "a stored combination wins")

        defaults.set("not a shortcut", forKey: VimKeyboardSupport.storageKey(action))
        suite.expect(VimKeyboardSupport.shortcut(for: action, defaults: defaults) == shipped,
                     "a stored value that is not a combination reads as the default")

        // A combination with no modifier is not storable as a shortcut: the
        // reader requires one, so the row reads as what it ships with, and the
        // conflict rule is what refuses a bare combination proposed for a row.
        defaults.set(GlobalShortcut(keyCode: Int64(kVK_ANSI_B), modifiers: []).storageValue,
                     forKey: VimKeyboardSupport.storageKey(action))
        suite.expect(VimKeyboardSupport.shortcut(for: action, defaults: defaults) == shipped,
                     "a stored value with no modifier reads as the default, not as a plain key")
        var bare = VimKeyboardSupport.shortcuts(defaults: defaults)
        bare[action] = GlobalShortcut(keyCode: Int64(kVK_ANSI_B), modifiers: [])
        suite.expect(VimKeyboardSupport.assignments(bare).first { $0.action == action }?.reason == .needsModifier,
                     "a bare combination is refused, so it never takes a plain key")
        defaults.removePersistentDomain(forName: "com.vorssaint.tests.vim-keyboard")
    }

    // MARK: - The modifier remap

    private static func testRemap(_ suite: TestSuite) {
        let remap = VimKeyboardSupport.modifierRemap
        suite.expect(remap.count == 4, "the remap moves four keys, as configured")
        suite.expect(remap.contains(SuperKeyMapping(source: 0xFF, destination: 0xE0)),
                     "Caps Lock becomes Left Control")
        suite.expect(remap.contains(SuperKeyMapping(source: 0xE3, destination: 0xE1))
                        && remap.contains(SuperKeyMapping(source: 0xE1, destination: 0xE2))
                        && remap.contains(SuperKeyMapping(source: 0xE2, destination: 0xE3)),
                     "the three left-hand modifiers rotate, in the original's direction")
        suite.expect(VimKeyboardSupport.owns(remap), "the feature recognizes its own table")
        suite.expect(!VimKeyboardSupport.owns([SuperKeyMapping(source: 0xE0, destination: 0xFF)]),
                     "a swap this feature does not write is not reported as ours")

        let foreign = [SuperKeyMapping(source: 0x00, destination: 0xE0)]
        suite.expect(VimKeyboardSupport.mappingsAfterRemovingOurs(foreign + remap) == foreign,
                     "clearing removes this feature's rows and leaves another tool's alone")
        suite.expect(VimKeyboardSupport.mappingsWithOurs(foreign) == foreign + remap,
                     "applying adds this feature's rows to a foreign table")
        suite.expect(VimKeyboardSupport.mappingsWithOurs(remap + foreign).filter {
            VimKeyboardSupport.modifierRemap.contains($0)
        }.count == remap.count, "applying twice does not stack the same key twice")
    }

    // MARK: - The advertisement muter

    private static func testAdMuter(_ suite: TestSuite) {
        func track(_ name: String, _ artist: String = "", _ album: String = "")
            -> SpotifyAdRecord.Playing {
            SpotifyAdRecord.Playing(name: name, artist: artist, album: album)
        }

        suite.expect(SpotifyAdMuterSupport.pollInterval == 0.8, "the player is asked every 0.8 seconds")
        // A read whose budget is tighter than the poll answers "no player" on
        // every tick of a slow player, and a muter that never sees a track
        // mutes nothing: the page reads as watching, and the learn key's button
        // stays grey while Spotify plays.
        suite.expect(SpotifyAdMuterSupport.readBudget > SpotifyAdMuterSupport.pollInterval,
                     "a slow answer outlives the tick that asked for it")
        suite.expect(SpotifyAdMuterSupport.fadeOutDuration == 0.6
                        && SpotifyAdMuterSupport.fadeInDuration == 0.8,
                     "the fades are the original's: quick out, gentler in")

        // A rule that fires on empty metadata silences a player that never had
        // an advertisement: the metadata arrives after the stream starts.
        suite.expect(!SpotifyAdMuterSupport.isAdvertisement(track: track("", "", ""),
                                                            knownAds: [],
                                                            thaiRuleEnabled: true),
                     "empty metadata is not an advertisement")
        suite.expect(!SpotifyAdMuterSupport.isAdvertisement(track: track("Song", "Artist"),
                                                            knownAds: [],
                                                            thaiRuleEnabled: true),
                     "an ordinary track with no rule is not muted")
        suite.expect(SpotifyAdMuterSupport.isAdvertisement(track: track("เพลง", "Artist"),
                                                           knownAds: [],
                                                           thaiRuleEnabled: true),
                     "the language rule reads the track name")
        suite.expect(SpotifyAdMuterSupport.isAdvertisement(track: track("Song", "เพลง", ""),
                                                           knownAds: [],
                                                           thaiRuleEnabled: true),
                     "the language rule reads the artist")
        suite.expect(SpotifyAdMuterSupport.isAdvertisement(track: track("Song", "Artist", "เพลง"),
                                                           knownAds: [],
                                                           thaiRuleEnabled: true),
                     "the language rule reads the album")
        suite.expect(!SpotifyAdMuterSupport.isAdvertisement(track: track("เพลง", "Artist"),
                                                            knownAds: [],
                                                            thaiRuleEnabled: false),
                     "the language rule is a switch, not a certainty")

        let ad = SpotifyAdMuterSupport.record(for: track("Ad", "Brand", ""))
        suite.expect(SpotifyAdMuterSupport.isAdvertisement(track: track("Ad", "Brand", "Any"),
                                                           knownAds: [ad],
                                                           thaiRuleEnabled: false),
                     "an empty stored field is a wildcard")
        suite.expect(!SpotifyAdMuterSupport.isAdvertisement(track: track("Other", "Brand"),
                                                            knownAds: [ad],
                                                            thaiRuleEnabled: false),
                     "a stored record does not mute the whole catalogue")
        suite.expect(!SpotifyAdMuterSupport.record(for: track("", "", "")).matches(track("Any", "Thing", "Album")),
                     "an empty record matches nothing, so it cannot mute Spotify forever")

        // The volume defects of the original: a reading taken while the player
        // was already silent used to become the volume restored for the rest of
        // the session.
        suite.expect(SpotifyAdMuterSupport.restorableVolume(observed: 0, lastAudible: 0.42) == 0.42,
                     "a zero reading keeps the last audible volume")
        suite.expect(SpotifyAdMuterSupport.restorableVolume(observed: 0, lastAudible: nil) == 0.5,
                     "with nothing audible ever, the player is left at half")

        // The volume is Spotify's own `sound volume`: an integer 0...100. 37.9
        // written as 38 leaves the listener one percent louder than the volume
        // the feature promised to hand back, and an answer that is not a percent
        // is a script that answered something else, not a volume to act on.
        suite.expect(SpotifyAdMuterSupport.playerVolume(fromPercent: 37.9) == 0.37
                        && SpotifyAdMuterSupport.playerPercent(for: 0.379) == 37,
                     "the player's volume is a whole percent, floored in both directions")
        suite.expect(SpotifyAdMuterSupport.playerVolume(fromPercent: 141) == nil
                        && SpotifyAdMuterSupport.playerPercent(for: .nan) == nil,
                     "an answer that is not a percent is no answer, and nothing is written")

        // The original asked the player whether it was playing before it looked
        // at the metadata. A paused track silenced is a silent player with
        // nothing playing and no advertisement to end, so the episode is over.
        suite.expect(SpotifyAdMuterSupport.isAdvertisement(isPlaying: true, track: track("เพลง", "Artist"),
                                                           knownAds: [],
                                                           thaiRuleEnabled: true),
                     "a playing Thai track is treated as an advertisement")
        suite.expect(!SpotifyAdMuterSupport.isAdvertisement(isPlaying: false, track: track("เพลง", "Artist"),
                                                            knownAds: [],
                                                            thaiRuleEnabled: true),
                     "a paused track is not an advertisement in progress")
        suite.expect(SpotifyAdMuterSupport.restorableVolume(observed: 0.8, lastAudible: 0.1) == 0.8,
                     "a real reading wins")
        suite.expect(SpotifyAdMuterSupport.quantizedVolume(0.1234) == 0.12,
                     "a write is a whole percent, rounded down")
        suite.expect(SpotifyAdMuterSupport.quantizedVolume(.nan) == 0
                        && SpotifyAdMuterSupport.quantizedVolume(3) == 1,
                     "a reading that is not a number cannot set the volume")

        let plan = SpotifyAdMuterSupport.fadePlan(duration: SpotifyAdMuterSupport.fadeInDuration)
        suite.expect(plan.steps == 16, "a fade takes as many steps as fit the budget")
        suite.expect(abs(plan.interval * Double(plan.steps)
                           - SpotifyAdMuterSupport.fadeInDuration) < 0.0001,
                     "the last step lands on the end of the fade, not one short")
        let steps = SpotifyAdMuterSupport.fadeSteps(from: 0.5, to: 0,
                                                   duration: SpotifyAdMuterSupport.fadeOutDuration)
        suite.expect(steps.last == 0, "a fade to silence ends at silence")
        suite.expect(steps == steps.sorted(by: >), "a fade out goes down, in order")

        // The episode. A mute is an episode, not a state the feature lives in:
        // every poll after the mute reads the zero the mute wrote, so a machine
        // that only ever looks for the next advertisement leaves Spotify silent
        // for the rest of the session, which is the same class of defect as a
        // mute that never starts.
        suite.expect(SpotifyAdMuterSupport.pollAction(muted: false, isAudible: true,
                                                      isAdvertisement: true) == .mute,
                     "an audible player playing an advertisement is faded to silence")
        suite.expect(SpotifyAdMuterSupport.pollAction(muted: false, isAudible: true,
                                                      isAdvertisement: false) == .idle,
                     "an ordinary track is written to never at all")
        suite.expect(SpotifyAdMuterSupport.pollAction(muted: true, isAudible: false,
                                                      isAdvertisement: true) == .stayMuted,
                     "an advertisement that is already silent is not faded twice")
        suite.expect(SpotifyAdMuterSupport.pollAction(muted: true, isAudible: false,
                                                      isAdvertisement: false) == .adEnded,
                     "the advertisement ending hands the volume back")
        suite.expect(SpotifyAdMuterSupport.pollAction(muted: true, isAudible: true,
                                                      isAdvertisement: true) == .listenerTookControl,
                     "the listener raising the volume during an ad wins")
        suite.expect(SpotifyAdMuterSupport.pollAction(muted: true, isAudible: true,
                                                      isAdvertisement: false) == .listenerTookControl,
                     "a volume the listener moved is honoured even as the ad ends")
        suite.expect(SpotifyAdMuterSupport.pollAction(muted: false, isAudible: false,
                                                      isAdvertisement: true) == .mute,
                     "a player the listener left at zero is still muted on an ad")
        // The store: the learn key adds, a limit bounds it, and a removal
        // removes one record and not its neighbours.
        let store = SpotifyAdMuterSupport.adding(ad, to: [])
        suite.expect(store == [ad], "the learn key stores what is playing")
        suite.expect(SpotifyAdMuterSupport.adding(ad, to: store) == store,
                     "learning the same advertisement twice stores it once")
        suite.expect(SpotifyAdMuterSupport.removing(ad, from: store).isEmpty,
                     "removing an advertisement removes it")
        let encoded = SpotifyAdMuterSupport.encodedKnownAds(store)
        suite.expect(SpotifyAdMuterSupport.decodedKnownAds(encoded) == store,
                     "the store round trips")
        suite.expect(SpotifyAdMuterSupport.decodedKnownAds(Data("{".utf8)).isEmpty,
                     "a damaged store reads as no records, not as a crash")
        suite.expect(SpotifyAdMuterSupport.decodedKnownAds(
                        SpotifyAdMuterSupport.encodedKnownAds([SpotifyAdRecord()])).isEmpty,
                     "an empty record is dropped on the way in")
    }
}
