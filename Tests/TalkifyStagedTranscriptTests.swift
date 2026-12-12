// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Where a finished Drop Transcription is written, and the folder it is staged
/// in while the card offers it.
///
/// A finished transcript is not written where it will live the moment it is
/// produced: it is staged first, under the name it will keep, and what the user
/// does next decides where it lands. So the rules that a regression breaks are
/// the ones that protect the words and the person's choices:
///
/// * the staged file is readable only by its owner (Talkify is unsandboxed, and
///   a transcript is the user's speech in cleartext), and it carries the name it
///   will keep, so a drag out of the card is a real file;
/// * staging never follows a symlinked root, which would put the transcript
///   wherever a stranger pointed it;
/// * committing honours the Save-to pick with its documented fallback chain, and
///   never overwrites an earlier transcript — the second run of a file is the
///   one the user is comparing against the first;
/// * the staged file is gone once it has landed, and giving it up is safe to do
///   twice, because a drag and a timeout can both report back.
///
/// The card's own countdown, the pointer reaching it, and a receiver copying a
/// drag are `@MainActor` behaviour with a live HUD and a real receiver, so they
/// are not exercised here: that needs the built app.
enum TalkifyStagedTranscriptTests {
    private static let fm = FileManager.default

    static func run(_ suite: TestSuite) {
        destinationRules(suite)
        if #available(macOS 26.0, *) {
            stagingRules(suite)
            commitRules(suite)
        } else {
            suite.expect(true,
                         "staging is macOS 26 only: this machine is older, so its rules were not exercised")
        }
    }

    // MARK: - Where a transcript goes

    /// A URL's path, compared the way the app compares it: a directory URL
    /// carries a trailing slash, so an identity test that compared raw strings
    /// would miss every directory it was handed.
    private static func path(_ url: URL) -> String { url.standardizedFileURL.path }

    private static func probe(writable: [String], existing: [String] = []) -> TalkifyTranscriptDestination.Probe {
        let writableSet = Set(writable)
        let existingSet = Set(existing)
        return TalkifyTranscriptDestination.Probe(
            isDirectoryWritable: { writableSet.contains(path($0)) },
            fileExists: { existingSet.contains(path($0)) }
        )
    }

    private static func destinationRules(_ suite: TestSuite) {
        typealias Destination = TalkifyTranscriptDestination
        let source = URL(fileURLWithPath: "/media/clip/memo.mp4")
        let beside = "/media/clip"
        let chosen = "/media/chosen"
        let desktop = "/user/Desktop"
        let desktopURL = URL(fileURLWithPath: desktop)
        let chosenURL = URL(fileURLWithPath: chosen)
        let allWritable = probe(writable: [beside, chosen, desktop])

        suite.expect(Destination.Preference.allCases == [.besideSource, .chosenFolder],
                     "the Save-to pick has its two documented cases")
        suite.expect(Destination.Preference.besideSource.rawValue == "Beside the file"
                         && Destination.Preference.chosenFolder.rawValue == "Chosen folder",
                     "the stored pick keeps its stored strings, so an existing preference is not reset")

        // Beside the file is the default because that is the folder the user was
        // already looking at; the chosen folder is its first fallback, and the
        // Desktop the last resort every Mac has.
        let besideSource = Destination.directory(for: source, preference: .besideSource,
                                                 chosenFolder: chosenURL, desktop: desktopURL, probe: allWritable)
        suite.expect(path(besideSource) == beside,
                     "a writable source folder keeps the transcript beside its source")
        let sourceLocked = Destination.directory(for: source, preference: .besideSource,
                                                 chosenFolder: chosenURL, desktop: desktopURL,
                                                 probe: probe(writable: [chosen, desktop]))
        suite.expect(path(sourceLocked) == chosen,
                     "a read-only source volume falls to the chosen folder")
        let bothLocked = Destination.directory(for: source, preference: .besideSource,
                                               chosenFolder: chosenURL, desktop: desktopURL,
                                               probe: probe(writable: [desktop]))
        suite.expect(path(bothLocked) == desktop,
                     "a read-only source and an unwritable chosen folder fall to the Desktop")
        let noChosen = Destination.directory(for: source, preference: .besideSource, chosenFolder: nil,
                                             desktop: desktopURL, probe: probe(writable: [chosen, desktop]))
        suite.expect(path(noChosen) == desktop,
                     "no chosen folder to fall back to, and a read-only source: the Desktop")
        let noChosenLocked = Destination.directory(for: source, preference: .besideSource, chosenFolder: nil,
                                                   desktop: desktopURL, probe: probe(writable: [desktop]))
        suite.expect(path(noChosenLocked) == desktop,
                     "no chosen folder and a read-only source still reach the Desktop")

        // The chosen folder pick puts its own choice first, and keeps the source
        // folder as its fallback: a folder picked once, then deleted, must not
        // strand the words.
        let pickChosen = Destination.directory(for: source, preference: .chosenFolder,
                                               chosenFolder: chosenURL, desktop: desktopURL, probe: allWritable)
        suite.expect(path(pickChosen) == chosen, "the chosen folder pick writes where it was told")
        let chosenGone = Destination.directory(for: source, preference: .chosenFolder,
                                               chosenFolder: chosenURL, desktop: desktopURL,
                                               probe: probe(writable: [beside, desktop]))
        suite.expect(path(chosenGone) == beside,
                     "a chosen folder that cannot be written falls back to the source folder")
        let pickNone = Destination.directory(for: source, preference: .chosenFolder, chosenFolder: nil,
                                             desktop: desktopURL, probe: probe(writable: [beside, desktop]))
        suite.expect(path(pickNone) == beside,
                     "a chosen-folder pick with no folder chosen writes beside the source")
        let nothingWritable = Destination.directory(for: source, preference: .chosenFolder,
                                                    chosenFolder: chosenURL, desktop: desktopURL,
                                                    probe: probe(writable: []))
        suite.expect(path(nothingWritable) == desktop,
                     "nothing writable at all still answers the Desktop, the last resort")

        // Never overwrite an earlier transcript.
        let dir = URL(fileURLWithPath: "/media/clip")
        suite.expect(path(Destination.uniqueURL(in: dir, basename: "memo", probe: allWritable)) == "/media/clip/memo.txt",
                     "a free name is taken as it is")
        suite.expect(path(Destination.uniqueURL(in: dir, basename: "memo",
                                                probe: probe(writable: [beside], existing: ["/media/clip/memo.txt"]))) == "/media/clip/memo-2.txt",
                     "a taken name goes to -2, not over the first transcript")
        suite.expect(path(Destination.uniqueURL(in: dir, basename: "memo", probe: probe(writable: [beside],
                                                existing: ["/media/clip/memo.txt", "/media/clip/memo-2.txt"]))) == "/media/clip/memo-3.txt",
                     "two taken names go to -3, in order")
        suite.expect(path(Destination.uniqueURL(in: dir, basename: "memo", extension: "md",
                                                probe: probe(writable: [beside], existing: ["/media/clip/memo.md"]))) == "/media/clip/memo-2.md",
                     "the suffix follows the extension being written")
        suite.expect(path(Destination.uniqueURL(in: dir, basename: "a b c", probe: allWritable)) == "/media/clip/a b c.txt",
                     "a name with spaces is written whole, not escaped")

        // The whole resolution: the pick's directory and the unique name, from
        // the source's own name.
        suite.expect(path(Destination.resolve(for: source, preference: .besideSource, chosenFolder: nil,
                                              desktop: desktopURL, probe: allWritable)) == "/media/clip/memo.txt",
                     "the resolved transcript is named for its media file")
        suite.expect(path(Destination.resolve(for: URL(fileURLWithPath: "/media/clip/my meeting.mp4"),
                                              preference: .besideSource, chosenFolder: nil, desktop: desktopURL,
                                              probe: allWritable)) == "/media/clip/my meeting.txt",
                     "a media name with spaces keeps its spaces")
        suite.expect(path(Destination.resolve(for: URL(fileURLWithPath: "/media/clip/notes"), preference: .besideSource,
                                              chosenFolder: nil, desktop: desktopURL, probe: allWritable)) == "/media/clip/notes.txt",
                     "a media file with no extension gains .txt")
        suite.expect(path(Destination.resolve(for: source, preference: .besideSource, chosenFolder: nil,
                                              desktop: desktopURL,
                                              probe: probe(writable: [beside], existing: ["/media/clip/memo.txt"]))) == "/media/clip/memo-2.txt",
                     "the second run of the same file lands beside the first")
        suite.expect(path(Destination.resolve(for: source, preference: .chosenFolder, chosenFolder: chosenURL,
                                              desktop: desktopURL, probe: allWritable)) == "/media/chosen/memo.txt",
                     "the Save-to pick reaches the resolved path, not just the directory")
        suite.expect(path(Destination.resolve(for: source, preference: .chosenFolder, chosenFolder: chosenURL,
                                              desktop: desktopURL,
                                              probe: probe(writable: [beside], existing: ["/media/chosen/memo.txt"]))) == "/media/clip/memo.txt",
                     "an unwritable chosen folder falls back beside the source, named uniquely there")
    }

    // MARK: - Staging

    private static func temporary(_ label: String) -> URL {
        let url = fm.temporaryDirectory.appending(path: "com.vorssaint.tests.talkify-\(label)-\(UUID().uuidString)")
        try? fm.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func permissions(_ url: URL) -> Int {
        (try? fm.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int) ?? -1
    }

    private static func exists(_ url: URL) -> Bool {
        fm.fileExists(atPath: url.path)
    }

    @available(macOS 26.0, *)
    private static func stagingRules(_ suite: TestSuite) {
        typealias Staged = TalkifyStagedTranscript
        let root = temporary("staging")
        let source = URL(fileURLWithPath: "/media/clip/memo.mp4")
        defer { try? fm.removeItem(at: root) }

        let staged = try? Staged.stage(text: "the words the user spoke", source: source, root: root)
        suite.expect(staged != nil, "a transcript stages without throwing")
        guard let staged else { return }

        suite.expect(staged.url.lastPathComponent == "memo.txt",
                     "the staged file already carries the name it will keep, got \(staged.url.lastPathComponent)")
        suite.expect(staged.source == source, "the staged transcript keeps its media file for the Save-to pick")
        suite.expect(exists(staged.url), "the staged transcript is a real file, so a drag has something to carry")
        suite.expect((try? String(contentsOf: staged.url, encoding: .utf8)) == "the words the user spoke",
                     "the staged file holds the transcript itself")
        suite.expect(path(staged.url.deletingLastPathComponent().deletingLastPathComponent()) == path(root),
                     "the transcript is staged in a folder of its own under the root")
        suite.expect(staged.url.deletingLastPathComponent().lastPathComponent.count >= 8,
                     "that folder is named for the job, so two jobs never share one")

        // Owner-only, both folder and file: the app is unsandboxed, and a
        // transcript is the user's speech in cleartext.
        suite.expect(permissions(staged.url) == 0o600,
                     "the staged transcript is 0600, got \(octal(permissions(staged.url)))")
        suite.expect(permissions(staged.url.deletingLastPathComponent()) == 0o700,
                     "its staging folder is 0700, got \(octal(permissions(staged.url.deletingLastPathComponent())))")

        // A second job gets its own folder: the same media file staged twice
        // never overwrites the first, and the first stays readable while the
        // second card is on screen.
        let again = try? Staged.stage(text: "the second run", source: source, root: root)
        suite.expect(again != nil && again!.url != staged.url,
                     "staging the same file again makes its own folder")
        suite.expect((try? String(contentsOf: staged.url, encoding: .utf8)) == "the words the user spoke",
                     "the first transcript survives the second job")
        if let again {
            suite.expect((try? String(contentsOf: again.url, encoding: .utf8)) == "the second run",
                         "the second transcript is its own words")
        } else {
            suite.expect(false, "staging the same media file a second time stages at all")
        }

        // Text that a naive write would mangle.
        let awkward = try? Staged.stage(text: "héllo 👋 \"quoted\" dash\nline", source: source, root: root)
        if let awkward {
            suite.expect((try? String(contentsOf: awkward.url, encoding: .utf8)) == "héllo 👋 \"quoted\" dash\nline",
                         "a transcript round-trips in UTF-8, accents, emoji and newlines included")
            // Giving it up is safe twice, and removes the whole folder.
            awkward.discard()
            suite.expect(!exists(awkward.url) && !exists(awkward.url.deletingLastPathComponent()),
                         "discarding removes the transcript and its folder")
            awkward.discard()
            suite.expect(!exists(awkward.url.deletingLastPathComponent()),
                         "discarding twice is safe, as a drag and a timeout can both report back")
        } else {
            suite.expect(false, "awkward transcript text stages at all")
        }

        // A root replaced by a symlink is refused, not followed: the transcript
        // must not land wherever that link points.
        let decoy = temporary("decoy")
        let linkRoot = temporary("symlink-root")
        try? fm.removeItem(at: linkRoot)
        try? fm.createSymbolicLink(at: linkRoot, withDestinationURL: decoy)
        let viaLink = try? Staged.stage(text: "not for the decoy", source: source, root: linkRoot)
        suite.expect(viaLink != nil, "staging into a symlinked root still stages")
        suite.expect((try? fm.contentsOfDirectory(atPath: decoy.path))?.isEmpty == true,
                     "nothing is written through a symlinked root")
        suite.expect(viaLink.map { $0.url.path.hasPrefix(linkRoot.path) } == true,
                     "the transcript lands under the root the caller named")
        let rootType = (try? fm.attributesOfItem(atPath: linkRoot.path)[.type] as? FileAttributeType) ?? nil
        suite.expect(rootType == .typeDirectory,
                     "a symlinked root is replaced by a real folder, not followed: got \(rootType?.rawValue ?? "nil")")
        try? fm.removeItem(at: decoy)

        // The sweep a launch performs: everything left from a run that ended
        // while a card was on screen is cleared.
        Staged.sweep(root: root)
        suite.expect(!exists(root), "sweeping the root clears every transcript a previous run left behind")
        Staged.sweep(root: root)
        suite.expect(!exists(root), "sweeping an empty root is safe")

        // The app's own root is the feature's folder under the system's
        // temporary directory: named for the feature, and never the user's
        // documents. (Asserted on the path only: the running app's own staging
        // area is not this suite's to clear.)
        let defaultRoot = Staged.defaultRoot
        suite.expect(defaultRoot.lastPathComponent == "Dictation"
                         && defaultRoot.deletingLastPathComponent().lastPathComponent == "Sadoyo",
                     "the staging root is named for this app and the feature, got \(path(defaultRoot))")
        suite.expect(path(defaultRoot).hasPrefix(path(fm.temporaryDirectory)),
                     "the staging root sits under the system temporary directory, got \(path(defaultRoot))")
        suite.expect(!path(defaultRoot).contains("Talkify") && !path(defaultRoot).contains("Vorssaint"),
                     "the staging root carries no foreign folder name, got \(path(defaultRoot))")
    }

    private static func octal(_ value: Int) -> String {
        String(value, radix: 8)
    }

    // MARK: - Committing

    @available(macOS 26.0, *)
    private static func commitRules(_ suite: TestSuite) {
        typealias Staged = TalkifyStagedTranscript
        let root = temporary("commit")
        let folder = temporary("folder")
        defer { try? fm.removeItem(at: root); try? fm.removeItem(at: folder) }

        // The source in a real, writable folder, so "beside the file" is a fact
        // about the disk and not about a probe.
        let source = folder.appending(path: "memo.mp4")
        try? "media".write(to: source, atomically: true, encoding: .utf8)
        let staged = try? Staged.stage(text: "commit me", source: source, root: root)
        suite.expect(staged != nil, "a commit fixture stages")
        guard let staged else { return }
        let stagingFolder = staged.url.deletingLastPathComponent()

        let landed = try? staged.commit(preference: .besideSource, chosenFolder: nil)
        suite.expect(landed?.path == folder.appending(path: "memo.txt").path,
                     "committing beside the source lands next to the media file, got \(landed?.path ?? "nil")")
        suite.expect(landed.map { (try? String(contentsOf: $0, encoding: .utf8)) == "commit me" } == true,
                     "the committed file holds the transcript")
        suite.expect(!exists(staged.url) && !exists(stagingFolder),
                     "committing gives up the staging folder: nothing is left under $TMPDIR")

        // A second commit of the same transcript has nothing left to move, and
        // says so: it must not write an empty file or invent a destination.
        do {
            let again = try staged.commit(preference: .besideSource, chosenFolder: nil)
            suite.expect(false, "committing a transcript that already landed is refused, got \(again.path)")
        } catch {
            suite.expect(true, "committing a transcript that already landed throws")
        }
        suite.expect((try? fm.contentsOfDirectory(atPath: folder.path))?.filter {
            $0.hasPrefix("memo") }.sorted() == ["memo.mp4", "memo.txt"],
                     "the refused commit wrote nothing new beside the source")

        // The Save-to pick, honoured and unique: an existing transcript of the
        // same name is never overwritten.
        let second = try? Staged.stage(text: "second run", source: source, root: root)
        let secondLanded = try? second?.commit(preference: .besideSource, chosenFolder: nil)
        suite.expect(secondLanded?.path == folder.appending(path: "memo-2.txt").path,
                     "the second run of the same media file gets its own name, got \(secondLanded?.path ?? "nil")")
        suite.expect((try? String(contentsOf: folder.appending(path: "memo.txt"), encoding: .utf8)) == "commit me",
                     "the first transcript survives the second run")

        // A chosen folder is where the words go, and the chain falls back to the
        // source folder when no folder was chosen.
        let third = try? Staged.stage(text: "to the chosen folder", source: source, root: root)
        let chosen = temporary("chosen")
        defer { try? fm.removeItem(at: chosen) }
        let chosenLanded = try? third?.commit(preference: .chosenFolder, chosenFolder: chosen)
        suite.expect(chosenLanded?.path == chosen.appending(path: "memo.txt").path,
                     "the chosen-folder pick writes into the chosen folder, got \(chosenLanded?.path ?? "nil")")
        suite.expect((try? fm.contentsOfDirectory(atPath: chosen.path))?.sorted() == ["memo.txt"],
                     "the chosen folder holds exactly the transcript")

        let fourth = try? Staged.stage(text: "no folder chosen", source: source, root: root)
        let fellBack = try? fourth?.commit(preference: .chosenFolder, chosenFolder: nil)
        suite.expect(fellBack?.path == folder.appending(path: "memo-3.txt").path,
                     "a chosen-folder pick with no folder falls back beside the source, got \(fellBack?.path ?? "nil")")

        // Giving up a staged transcript that a drag has already taken is safe,
        // and a commit after it is refused: the card's rules call both.
        let fifth = try? Staged.stage(text: "dragged away", source: source, root: root)
        guard let fifth else {
            suite.expect(false, "a transcript stages for the drag-and-commit rules")
            return
        }
        let fifthFolder = fifth.url.deletingLastPathComponent()
        fifth.discard()
        suite.expect(!exists(fifthFolder), "a drag's discard removes the staging folder")
        do {
            let late = try fifth.commit(preference: .besideSource, chosenFolder: nil)
            suite.expect(false, "a commit after the file was taken is refused, got \(late.path)")
        } catch {
            suite.expect(true, "a commit after the file was taken throws")
        }
        suite.expect((try? fm.contentsOfDirectory(atPath: folder.path))?.filter { $0.hasPrefix("memo") }.sorted()
                         == ["memo-2.txt", "memo-3.txt", "memo.mp4", "memo.txt"],
                     "the refused late commit wrote nothing beside the source")

        // A Save-to folder the user picked, then deleted: the documented
        // fallback chain takes the transcript beside its source, and the
        // missing folder is never created by the write.
        let sixth = try? Staged.stage(text: "no such folder", source: source, root: root)
        guard let sixth else {
            suite.expect(false, "a transcript stages for the missing-folder rule")
            return
        }
        let missing = chosen.appending(path: "gone")
        let landedAnyway = try? sixth.commit(preference: .chosenFolder, chosenFolder: missing)
        suite.expect(landedAnyway?.path == folder.appending(path: "memo-4.txt").path,
                     "a Save-to folder that is gone falls back beside the source, got \(landedAnyway?.path ?? "nil")")
        suite.expect(!exists(missing), "a missing Save-to folder is never created by a commit")
        suite.expect(!exists(sixth.url.deletingLastPathComponent()),
                     "the staging folder is given up after the fallback write")
    }
}
