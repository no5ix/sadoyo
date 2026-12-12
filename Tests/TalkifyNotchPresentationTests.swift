// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import SwiftUI

/// The lease a Talkify session holds on Sadoyo's island, and the keyboard
/// hand-off a running session performs on Sadoyo's global shortcuts.
///
/// Sadoyo owns one island window, and a session is drawn inside it. The lease
/// is therefore identified, not positioned: `NotchService` answers
/// `updateTalkifyHeight(id:)`, `isTalkifyVisible(id:)` and `removeTalkify(id:)`
/// only to the session whose id it holds, so a callback from a session that has
/// already lost the island — the late one a cancelled dictation run, the one
/// that arrives after a newer session took the page — cannot move the island,
/// replace a newer session's page, or close it. The pure half of that rule is
/// the carrier's identity, and it is checked by construction: a presentation's
/// id and kind are fixed when it is made, are unique per session, and stay
/// attached to it when a list of presentations is reordered.
///
/// The other half, and the clipboard hand-off, live in `@MainActor` singletons
/// that register hot keys, take window focus and drive the island: the test
/// image cannot start them, so they are asserted as source, the way the app
/// identity contract asserts the ones that cannot run in a test binary. The
/// runtime round-trip — present, visible, resize, release, gone — is the app's
/// own self-test (`Support/SelfTest.swift`), and it is asserted to exist.
enum TalkifyNotchPresentationTests {
    private static func source(_ path: String) -> String {
        (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
    }

    /// The body of one method of a source file, from its signature to the line
    /// that closes it.
    private static func body(_ source: String, signature: String) -> String {
        source.components(separatedBy: signature).dropFirst().first?
            .components(separatedBy: "\n    }").first ?? ""
    }

    static func run(_ suite: TestSuite) {
        MainActor.assumeIsolated {
            identityIsTheLease(suite)
            islandAnswersOnlyItsOwnSession(suite)
            stageTakesAndGivesTheLeaseByID(suite)
            clipboardHandoffIsTheSessions(suite)
            shadersAreABundleFact(suite)
        }
    }

    // MARK: - The carrier's identity

    @MainActor private static func identityIsTheLease(_ suite: TestSuite) {
        let dictation = TalkifyPresentation(kind: .dictation, page: AnyView(Text("listening")))
        let drop = TalkifyPresentation(kind: .drop, page: AnyView(Text("drop target")))
        let explicit = UUID()
        let named = TalkifyPresentation(id: explicit, kind: .dictation, page: AnyView(EmptyView()))

        suite.expect(dictation.kind == .dictation && drop.kind == .drop,
                     "a presentation carries the surface it draws, and the two surfaces are distinct")
        suite.expect(TalkifyPresentation.Kind.dictation != TalkifyPresentation.Kind.drop,
                     "the island's two pages are two kinds")
        suite.expect(dictation.id == dictation.id && drop.id == drop.id,
                     "a session's id is stable, so the lease can be answered later")
        suite.expect(dictation.id != drop.id, "two live sessions never share one lease")
        suite.expect(named.id == explicit, "a caller may name a lease, and the id is kept exactly")

        // Identity is not position: the island keeps one presentation, and the
        // stage hands it a new one per session. Reordering a list of
        // presentations must not move an id to another session — that is what
        // makes a late `removeTalkify(id:)` harmless.
        let third = TalkifyPresentation(kind: .dictation, page: AnyView(Text("finalizing")))
        let thirdID = third.id
        var ordered = [dictation, drop, third]
        suite.expect(Set(ordered.map(\.id)).count == 3, "three sessions hold three distinct leases")
        suite.expect(ordered.map(\.kind) == [.dictation, .drop, .dictation],
                     "each lease keeps its own kind in a list of them")
        ordered.removeAll { $0.id == thirdID }
        suite.expect(ordered.count == 2 && ordered.first?.id == dictation.id
                         && ordered.first?.kind == .dictation,
                     "a lease keeps its own id and kind when the sessions around it are removed")
        let rotated = [drop, dictation]
        suite.expect(rotated.map(\.id) == [drop.id, dictation.id] && rotated.last?.kind == .dictation,
                     "position in a list never decides which session a lease belongs to")

        // The page travels with the lease: the island draws the page the session
        // was built with, and the carrier is deliberately not macOS-26-only, so
        // the island keeps one on any system.
        suite.expect(!String(reflecting: dictation.page).isEmpty,
                     "a presentation carries the page the island draws")
    }

    // MARK: - The island answers by id

    @MainActor private static func islandAnswersOnlyItsOwnSession(_ suite: TestSuite) {
        let notch = source("Sources/Vorssaint/Services/Notch/NotchService.swift")
        suite.expect(!notch.isEmpty, "the island's source reads for the lease contract")

        let update = body(notch, signature: "func updateTalkifyHeight(id: UUID, height: CGFloat)")
        suite.expect(update.contains("guard talkify?.id == id"),
                     "the island accepts a height only from the session it is showing, got \(quoted(update))")
        suite.expect(update.contains("height.isFinite") && update.contains("height > 0"),
                     "a page's height must be a usable number before it resizes the island")

        let remove = body(notch, signature: "func removeTalkify(id: UUID)")
        suite.expect(remove.contains("guard talkify?.id == id"),
                     "the island gives itself back only to the session that holds it, got \(quoted(remove))")

        let visible = body(notch, signature: "func isTalkifyVisible(id: UUID) -> Bool")
        suite.expect(visible.contains("talkify?.id == id"),
                     "a session is only visible when its own page is the one drawn")

        let present = body(notch, signature: "func presentTalkify(_ presentation: TalkifyPresentation, takeFocus: Bool,")
        suite.expect(present.contains("talkify = presentation"),
                     "presenting takes the lease, so the id the session was built with is the id the island answers")
        suite.expect(present.contains("guard acceptsSystemFeedback, NotchSupport.isEnabled()")
                         && present.contains("return false"),
                     "an island that will not take presentations says so, and the session carries on without a page")

        // The page reports the height of the session it belongs to: a view that
        // reported a bare height would let a page that is no longer on screen
        // resize the island.
        let view = source("Sources/Vorssaint/UI/Notch/NotchView.swift")
        suite.expect(view.contains("service.updateTalkifyHeight(id: session.id, height: $0)"),
                     "the island's page reports its height under its own session id")
    }

    private static func quoted(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - The stage takes and gives the lease by id

    @MainActor private static func stageTakesAndGivesTheLeaseByID(_ suite: TestSuite) {
        let stage = source("Sources/Vorssaint/Services/Talkify/TalkifyNotchStage.swift")
        suite.expect(!stage.isEmpty, "the stage's source reads for the lease contract")

        let mount = body(stage, signature: "override func mount(on screen: TalkifyHUDScreenSnapshot, rendering settings: TalkifyDictationSessionSettings)")
        let earlyReturn = mount.range(of: "return")?.lowerBound
        let presented = mount.range(of: "presentTalkify(")?.lowerBound
        suite.expect(mount.contains("leaseKind == kind") && earlyReturn != nil && presented != nil
                         && earlyReturn! < presented!,
                     "a claim by the surface already on screen returns before presenting, so the island's open does not restart")
        suite.expect(mount.contains("NotchService.shared.removeTalkify(id: lease.id)")
                         && mount.contains("TalkifyPresentation(kind: kind, page:"),
                     "a change of surface releases the old lease by its own id and takes a new one, never mutating the old page into the new shape")
        suite.expect(mount.contains("leaseKind = kind") && mount.contains("lease = presentation"),
                     "the stage records the lease it holds, and which surface it draws")

        let out = body(stage, signature: "override func orderWindowOut()")
        suite.expect(out.contains("guard let lease else { return }")
                         && out.contains("NotchService.shared.removeTalkify(id: lease.id)")
                         && out.contains("self.lease = nil"),
                     "giving the shape up releases the lease the stage holds, by id, and clears it")

        // The page is chosen by the lease's kind, so a drop card is never drawn
        // with a dictation session's page under it.
        suite.expect(stage.contains("case .dictation:") && stage.contains("TalkifyDictationIslandView")
                         && stage.contains("case .drop:") && stage.contains("TalkifyDropIslandView"),
                     "each kind draws its own page")

        // The runtime round-trip the lease rules exist for: present, visible,
        // resize, release, gone. It needs the built app's island, so the
        // self-test is the harness that runs it.
        let selfTest = source("Sources/Vorssaint/Support/SelfTest.swift")
        suite.expect(selfTest.contains("presentTalkify(lease") && selfTest.contains("isTalkifyVisible(id: lease.id)")
                         && selfTest.contains("updateTalkifyHeight(id: lease.id, height:")
                         && selfTest.contains("removeTalkify(id: lease.id)"),
                     "the app's self-test drives a lease through present, visible, resize and release")
    }

    // MARK: - The keyboard hand-off

    /// A dictation session holds the keys it watches in a session event tap.
    /// Sadoyo's global shortcuts are registered in the system's hot-key manager,
    /// outside that tap, so a session must let go of the clipboard history's
    /// shortcut for exactly its own length and take it back afterwards — the
    /// same hand-off the shortcut recorder performs, and the same
    /// `syncWithPreferences` that takes the key back. The paste a session
    /// performs is declared to the clipboard history before it happens, so the
    /// words the user dictated do not arrive as a copy they never made.
    @MainActor private static func clipboardHandoffIsTheSessions(_ suite: TestSuite) {
        let availability = source("Sources/Vorssaint/Services/Talkify/TalkifyGlobalAvailability.swift")
        suite.expect(!availability.isEmpty, "the availability adapter reads for the shortcut hand-off")
        suite.expect(availability.contains("@MainActor")
                         && availability.contains("enum TalkifyGlobalAvailability"),
                     "the hand-off runs on the main actor, as the hot-key manager does")
        suite.expect(availability.contains("private(set) static var isSessionActive"),
                     "only this type moves the session-active state")

        let setActive = body(availability, signature: "static func setSessionActive(_ active: Bool)")
        suite.expect(setActive.contains("guard active != isSessionActive else { return }"),
                     "one hand-off per change: a session's state moving twice takes the key back once")
        let activeBranch = setActive.components(separatedBy: "if active {").dropFirst().first?
            .components(separatedBy: "} else {").first ?? ""
        let inactiveBranch = setActive.components(separatedBy: "} else {").dropFirst().first?
            .components(separatedBy: "\n    }").first ?? ""
        suite.expect(activeBranch.contains("ClipboardHistoryService.shared.suspendShortcut()"),
                     "a running session lets go of the clipboard history's global shortcut, got \(quoted(activeBranch))")
        suite.expect(inactiveBranch.contains("ClipboardHistoryService.shared.syncWithPreferences()"),
                     "the shortcut is taken back through the preference sync that registers it, got \(quoted(inactiveBranch))")
        suite.expect(!activeBranch.contains("syncWithPreferences") && !inactiveBranch.contains("suspendShortcut"),
                     "the two directions are not swapped: a session starting never registers a key, and one ending never unregisters it")

        let history = source("Sources/Vorssaint/Services/Clipboard/ClipboardHistoryService.swift")
        suite.expect(history.contains("func suspendShortcut()") && history.contains("func syncWithPreferences()"),
                     "the clipboard history offers the hand-off the session uses")

        let runtime = source("Sources/Vorssaint/Services/Talkify/TalkifyRuntime.swift")
        suite.expect(!runtime.isEmpty, "the runtime reads for the clipboard boundary")
        let insertion = body(runtime, signature: "private static func makeTextInsertionService()")
        suite.expect(insertion.contains("let paste = dependencies.postPasteShortcut")
                         && insertion.contains("dependencies.postPasteShortcut = {"),
                     "the paste is captured, then wrapped, so the live implementation is the one that runs")
        let wrapper = insertion.components(separatedBy: "dependencies.postPasteShortcut = {").dropFirst().first?
            .components(separatedBy: "}").first ?? ""
        suite.expect(wrapper.contains("SuxClipboardHistoryService.shared.suppressSyntheticCapture(")
                         && wrapper.contains("return paste()"),
                     "the suppression window is taken before the paste, and the paste itself still happens: \(quoted(wrapper))")
        let suppressAt = wrapper.range(of: "suppressSyntheticCapture")?.lowerBound
        let pasteAt = wrapper.range(of: "return paste()")?.lowerBound
        suite.expect(suppressAt != nil && pasteAt != nil && suppressAt! < pasteAt!,
                     "the paste is declared synthetic before it is performed, not after")

        let setSession = body(runtime, signature: "private func setSessionActive(_ active: Bool)")
        suite.expect(setSession.contains("guard active != sessionActive else { return }")
                         && setSession.contains("TalkifyGlobalAvailability.setSessionActive(active)"),
                     "the runtime routes its session state through the one adapter that owns the hand-off")
        suite.expect(runtime.contains("self?.setSessionActive(isRecording)")
                         || runtime.contains("setSessionActive(isRecording)"),
                     "the session's own recording state is what moves the shortcut, not a separate flag")

        let stop = body(runtime, signature: "func stop()")
        suite.expect(stop.contains("setSessionActive(false)"),
                     "giving the feature up releases the shortcut: no key is left unregistered by a stopped session")

        let sux = source("Sources/Vorssaint/Services/Clipboard/SuxClipboardHistoryService.swift")
        suite.expect(sux.contains("func suppressSyntheticCapture("),
                     "the clipboard history offers the suppression window the paste declares itself to")
    }

    // MARK: - A bundle fact the visuals read

    @MainActor private static func shadersAreABundleFact(_ suite: TestSuite) {
        // The shader-backed visuals read `ShaderLibrary.default`, which SwiftUI
        // fills from a `default.metallib` in the bundle. build.sh compiles one
        // only where the Metal toolchain exists, and the test binary carries
        // none: so this is also the record that the waveform's shader path is
        // not exercised by this image — the quiet level meter it falls back to
        // needs no shader, and only the built app can show either.
        let carried = Bundle.main.url(forResource: "default", withExtension: "metallib") != nil
        suite.expect(TalkifyShaders.areAvailable == carried,
                     "the shader availability is the bundle's own answer, not a constant")
        suite.expect(!TalkifyShaders.areAvailable,
                     "this test image carries no metallib, so the shader visuals are not exercised here")
    }
}
