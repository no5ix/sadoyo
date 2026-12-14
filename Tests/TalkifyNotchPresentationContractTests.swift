// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import Foundation

/// NotchService's Talkify presentation API, run against a window double.
///
/// `Tests/generate_sources.py` compiles the production functions verbatim into
/// `Service` below: `acquireTalkifyPresentation`, `updateTalkifyPresentation`,
/// `updateTalkifyAudioLevel`, `whenTalkifyPresentationSettled`,
/// `beginTalkifyDeparture`, `finishTalkifyDeparture`, `retireTalkifyPresentation`,
/// `releaseTalkifyPresentation`, `finishTalkifyRelocationRevealIfNeeded`, and the
/// surface's `isTalkifyDeparting`, `talkifySurfaceIsUp`, `usesGlassSurface`.
///
/// The host double answers as `NotchWindowHost` does: a presentation request
/// reports the content transition it asked for, an animated change of size
/// starts the island's shape spring, and `whenSettled` runs its actions when
/// that spring finishes at `settle()`. The contract's `surfaceSize` follows the
/// production rule for the dictation surface - a departing HUD closes with the
/// resting strip - and reads the production `isTalkifyDeparting` to do it.
///
/// Nothing here animates: what is under test is which request the island is
/// asked for, and when the dictation's own work is allowed to run.
enum TalkifyNotchPresentationContract {
    /// The dictation HUD as the island sees it: an identity and a phase.
    enum TalkifyHUDPhase: Equatable {
        case listening, latched, transcribing, finalizing, shaping, message, transcriptReady
    }
    struct TalkifyHUDSnapshot: Equatable {
        var sessionID: UUID
        var phase: TalkifyHUDPhase = .listening
    }
    final class TalkifyHUDLiveState {
        var audioLevel = 0.0
    }
    struct NotchQuickAccessConfiguration {}

    /// The screens the island can stand on, and the one under the pointer.
    final class NSScreen {
        let notchDisplayID: CGDirectDisplayID
        init(_ id: CGDirectDisplayID) { notchDisplayID = id }
        static var screens: [NSScreen] = []
        static var withMouse: NSScreen?
    }

    /// The window's side of the presentation: the shape animation and its
    /// completion, as `NotchWindowHost` reports them.
    final class Host {
        var departsContent = false
        var isAnimatingShape = false
        var transitions: [NotchContentTransition] = []
        var sizes: [CGSize] = []
        var glass: [Bool] = []
        var presentedSize = CGSize(width: 210, height: 32)
        private var settledActions: [() -> Void] = []

        func present(size: CGSize, geometry: NotchGeometry, animated: Bool,
                     transitionContent: NotchContentTransition, quickAccess: NotchQuickAccessConfiguration?,
                     revealFromHidden: Bool, usesGlass: Bool, steady: Bool, forceReveal: Bool = false) {
            transitions.append(transitionContent)
            sizes.append(size)
            glass.append(usesGlass)
            departsContent = transitionContent == .depart
            let changesFrame = size != presentedSize
            presentedSize = size
            // The island's shape spring: an animated request that changes the
            // frame runs it, and it ends at `settle()`.
            if animated, changesFrame { isAnimatingShape = true }
        }

        func whenSettled(_ action: @escaping () -> Void) {
            settledActions.append(action)
            if !isAnimatingShape { runSettledActions() }
        }

        /// The shape animation reached its end, as `settle()` reports it.
        func settle() {
            isAnimatingShape = false
            runSettledActions()
        }

        private func runSettledActions() {
            let actions = settledActions
            settledActions.removeAll()
            actions.forEach { $0() }
        }
    }

    class State: ObservableObject {
        let objectWillChange = ObservableObjectPublisher()
        var windowHost: Host?
        var displayID: CGDirectDisplayID?
        var geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1440, height: 900),
                                     safeAreaTop: 32, cameraWidth: 210)
        /// The surface a dictation HUD asks for, in this contract's measure.
        var talkifySurfaceSize = CGSize(width: 620, height: 132)

        var expanded = false
        var peeking = false
        var dragPlaceholder = false
        var noticeExpanded = false
        var notice: Bool?
        var showingCommandBar = false
        var captureControls: Bool?
        var captureControlsCollapsed = false

        var talkifyPresentation: TalkifyHUDSnapshot?
        var talkifyPresentationSessionID: UUID?
        var talkifyDisplayOverride: CGDirectDisplayID?
        var talkifyRevealAfterRelocationSessionID: UUID?
        var talkifyLifecycle = TalkifyPresentationLifecycle()
        var talkifyDepartingSessionID: UUID?
        var talkifyExpansionActions: [UUID: () -> Void] = [:]
        let talkifyLiveState = TalkifyHUDLiveState()

        /// Overridden by the production 'usesGlassSurface' in Service: the
        /// island's own rule, not a re-reading of it, is what the checks see.
        var usesGlassSurface: Bool { expanded || peeking || talkifyPresentation != nil }

        var refreshRequests: [(animated: Bool, transitionContent: NotchContentTransition)] = []
        var relocations: [CGDirectDisplayID] = []
        var screenUpdates = 0

        /// The island's surface, following the production rule for the
        /// dictation presentation: the HUD's own size while it is up, and the
        /// resting strip while the island closes with it mounted.
        var surfaceSize: CGSize {
            if talkifyRevealAfterRelocationSessionID != nil {
                return geometry.restingSize(showsContent: true)
            }
            if let talkifyPresentation {
                if talkifyDepartingSessionID == talkifyPresentation.sessionID {
                    return geometry.restingSize(showsContent: true)
                }
                return talkifySurfaceSize
            }
            return geometry.restingSize(showsContent: true)
        }

        func refreshPresentation(animated: Bool = true, transitionContent: NotchContentTransition = .none,
                                 forceReveal: Bool = false) {
            refreshRequests.append((animated: animated, transitionContent: transitionContent))
            windowHost?.present(size: surfaceSize, geometry: geometry, animated: animated,
                                transitionContent: transitionContent, quickAccess: nil,
                                revealFromHidden: false, usesGlass: usesGlassSurface, steady: false,
                                forceReveal: forceReveal)
        }

        func mutatePresentation(transitionContent: NotchContentTransition = .none, _ change: () -> Void) {
            change()
            refreshPresentation(transitionContent: transitionContent)
        }

        func move(to screen: NSScreen) {
            relocations.append(screen.notchDisplayID)
            displayID = screen.notchDisplayID
        }

        func updateScreen() { screenUpdates += 1 }
    }
}

/// Dictation opens, closes, and is cancelled on the island's own animation
/// boundaries: the reveal a hover asks for, its completion, the collapse with
/// the HUD mounted, and the HUD's removal at that spring's settle.
enum TalkifyNotchPresentationTests {
    static func run(_ suite: TestSuite) {
        opensWithTheIslandsOwnReveal(suite)
        dictationStartsAtTheSettledReveal(suite)
        stopDuringTheOpeningStartsNoDictation(suite)
        hudStaysMountedThroughTheCollapse(suite)
        newSessionSupersedesAPendingCleanup(suite)
        updatesLeaveADepartingHudAlone(suite)
        relocationDefersTheRevealAndKeepsTheCompletion(suite)
        teardownNeedsNoAnimation(suite)
    }

    private static func makeService() -> TalkifyNotchPresentationContract.Service {
        let service = TalkifyNotchPresentationContract.Service()
        let host = TalkifyNotchPresentationContract.Host()
        service.windowHost = host
        service.displayID = 1
        TalkifyNotchPresentationContract.NSScreen.screens = [
            TalkifyNotchPresentationContract.NSScreen(1),
            TalkifyNotchPresentationContract.NSScreen(2),
        ]
        TalkifyNotchPresentationContract.NSScreen.withMouse = TalkifyNotchPresentationContract.NSScreen(1)
        return service
    }

    /// 1. Talkify asks for the island's native expansion, the reveal a hover
    /// asks for, and asks for it once.
    private static func opensWithTheIslandsOwnReveal(_ suite: TestSuite) {
        suite.run("talkify opens with the island's own reveal") {
            let service = makeService()
            let host = service.windowHost!
            let session = UUID()

            suite.expect(service.acquireTalkifyPresentation(sessionID: session),
                         "the island lends its surface to one dictation session")
            suite.expect(host.transitions == [.reveal],
                         "the opening is the island's standard reveal, not a private animation")
            suite.expect(host.isAnimatingShape, "the island's spring runs with the shape")
            suite.expect(service.talkifyPresentation?.sessionID == session,
                         "the HUD is the island's content while the spring runs")

            let repeated = UUID()
            suite.expect(!service.acquireTalkifyPresentation(sessionID: repeated),
                         "a second session cannot take a surface that is spoken for")
            suite.expect(host.transitions == [.reveal],
                         "a refused lease asks the island for no animation")
        }
    }

    /// 2. The microphone and SpeechAnalyzer start on the island's own
    /// completion, never on a guess at the animation's length.
    private static func dictationStartsAtTheSettledReveal(_ suite: TestSuite) {
        suite.run("dictation starts at the settled reveal") {
            let service = makeService()
            let host = service.windowHost!
            let session = UUID()
            var started = false

            _ = service.acquireTalkifyPresentation(sessionID: session)
            service.whenTalkifyPresentationSettled(sessionID: session) { started = true }
            suite.expect(!started, "dictation does not start mid-spring")
            suite.expect(host.isAnimatingShape, "the island's shape animation is running")

            host.settle()
            suite.expect(started, "the island's completion starts dictation")
            suite.expect(service.talkifyPresentation?.sessionID == session,
                         "the HUD stands while dictation begins")

            var late = false
            service.whenTalkifyPresentationSettled(sessionID: session) { late = true }
            suite.expect(late, "a session whose island is already open starts at once")
        }
    }

    /// 3. A session stopped during the opening asks the island to close, and
    /// its pending completion starts nothing.
    private static func stopDuringTheOpeningStartsNoDictation(_ suite: TestSuite) {
        suite.run("stop during the opening starts no dictation") {
            let service = makeService()
            let host = service.windowHost!
            let session = UUID()
            var started = false

            _ = service.acquireTalkifyPresentation(sessionID: session)
            service.whenTalkifyPresentationSettled(sessionID: session) { started = true }
            service.retireTalkifyPresentation(sessionID: session)
            suite.expect(host.transitions == [.reveal, .depart],
                         "the stop asks for the island's own collapse")
            host.settle()
            suite.expect(!started, "the completion of a stopped session starts no dictation")
            suite.expect(service.talkifyPresentation == nil,
                         "the HUD left when the closing spring settled")
            suite.expect(host.transitions == [.reveal, .depart, .dismiss],
                         "the strip's content arrived when the collapse settled")

            service.retireTalkifyPresentation(sessionID: session)
            suite.expect(host.transitions == [.reveal, .depart, .dismiss],
                         "a repeated stop asks the island for no second collapse")
        }
    }

    /// 4 and 5 and 6. Dictation stops before the collapse (the caller stops
    /// its services, then asks), the HUD stays mounted throughout the
    /// collapse, the island's glass closes with the strip, and the HUD is
    /// removed only when the collapse settles.
    private static func hudStaysMountedThroughTheCollapse(_ suite: TestSuite) {
        suite.run("the HUD stays mounted through the collapse") {
            let service = makeService()
            let host = service.windowHost!
            let session = UUID()
            let resting = service.geometry.restingSize(showsContent: true)

            _ = service.acquireTalkifyPresentation(sessionID: session)
            host.settle()
            let openSize = host.sizes.last ?? .zero
            suite.expect(openSize == service.talkifySurfaceSize,
                         "the island opened to the dictation surface")

            suite.expect(service.retireTalkifyPresentation(sessionID: session),
                         "the stop asks the island to close")
            suite.expect(host.transitions.last == .depart,
                         "the content leaves with the shape, as a hover's close does")
            suite.expect(service.talkifyPresentation?.sessionID == session,
                         "the HUD is still mounted as the collapse begins")
            suite.expect(service.isTalkifyDeparting, "the island knows it is closing with the HUD")
            suite.expect(host.sizes.last == resting,
                         "the shape closes to the resting strip's size")
            suite.expect(host.glass.last == false,
                         "the glass closes with the strip, as every other presentation's does")

            host.settle()
            suite.expect(service.talkifyPresentation == nil,
                         "the HUD leaves only when the collapse has settled")
            suite.expect(service.talkifyLiveState.audioLevel == 0,
                         "the levels rest with the HUD")
            suite.expect(host.transitions.last == .dismiss,
                         "the strip's own content arrives the way a hover's close brings it")
        }
    }

    /// 7. A new session taking the surface during a departure survives the
    /// departing session's cleanup, and its own opening runs.
    private static func newSessionSupersedesAPendingCleanup(_ suite: TestSuite) {
        suite.run("a new session supersedes a pending cleanup") {
            let service = makeService()
            let host = service.windowHost!
            let old = UUID()
            let fresh = UUID()

            _ = service.acquireTalkifyPresentation(sessionID: old)
            host.settle()
            _ = service.retireTalkifyPresentation(sessionID: old)
            suite.expect(service.talkifyPresentation?.sessionID == old,
                         "the departing HUD is mounted while the island closes")

            suite.expect(service.acquireTalkifyPresentation(sessionID: fresh),
                         "a new session takes the surface from the departing one")
            suite.expect(host.transitions.last == .reveal,
                         "the island opens for the new session")
            suite.expect(!service.isTalkifyDeparting, "the new session is not departing")

            host.settle()
            suite.expect(service.talkifyPresentation?.sessionID == fresh,
                         "the departing session's cleanup destroys no newer session")
            suite.expect(host.transitions.filter { $0 == .dismiss }.isEmpty,
                         "the old cleanup puts no strip content over the new HUD")
        }
    }

    /// A departing HUD is left exactly as it stood: no late transcript words,
    /// no audio level, no second content pass mid-collapse.
    private static func updatesLeaveADepartingHudAlone(_ suite: TestSuite) {
        suite.run("updates leave a departing HUD alone") {
            let service = makeService()
            let host = service.windowHost!
            let session = UUID()

            _ = service.acquireTalkifyPresentation(sessionID: session)
            host.settle()
            _ = service.retireTalkifyPresentation(sessionID: session)
            let mounted = service.talkifyPresentation

            var late = TalkifyNotchPresentationContract.TalkifyHUDSnapshot(sessionID: session, phase: .transcribing)
            service.updateTalkifyPresentation(sessionID: session, snapshot: late)
            suite.expect(service.talkifyPresentation == mounted,
                         "a late transcript update does not reconstruct a departing HUD")

            service.updateTalkifyAudioLevel(sessionID: session, level: 0.8)
            suite.expect(service.talkifyLiveState.audioLevel == 0,
                         "a late audio level does not move the collapsing glow")

            late.phase = .listening
            service.updateTalkifyPresentation(sessionID: session, snapshot: late)
            suite.expect(service.talkifyPresentation == mounted,
                         "no update of that session reaches the surface mid-collapse")
            host.settle()
        }
    }

    /// 9. A display move: the reveal waits for the relocated frame, and the
    /// dictation completion is armed by that reveal, not by a timer.
    private static func relocationDefersTheRevealAndKeepsTheCompletion(_ suite: TestSuite) {
        suite.run("a relocated island opens and then starts dictation") {
            let service = makeService()
            let host = service.windowHost!
            let session = UUID()
            var started = false
            TalkifyNotchPresentationContract.NSScreen.withMouse = TalkifyNotchPresentationContract.NSScreen(2)

            suite.expect(service.acquireTalkifyPresentation(sessionID: session, on: 2),
                         "dictation belongs to the display of the focused target")
            suite.expect(service.relocations == [2], "the island moved to that display")
            suite.expect(host.transitions == [.none],
                         "the moved window settles collapsed before any reveal")
            suite.expect(service.surfaceSize == service.geometry.restingSize(showsContent: true),
                         "the destination window keeps the resting strip until it is back on screen")

            service.whenTalkifyPresentationSettled(sessionID: session) { started = true }
            suite.expect(!started, "the completion waits with the deferred reveal")

            service.finishTalkifyRelocationRevealIfNeeded()
            suite.expect(host.transitions == [.none, .reveal],
                         "the reveal is the island's standard opening on the destination display")
            suite.expect(!started, "dictation waits for the reveal's own settle")

            host.settle()
            suite.expect(started, "the reveal's completion starts dictation on the new display")
        }
    }

    /// The teardown paths (feature disabled, application terminating) leave
    /// the surface at once, with no completion owed and none pending.
    private static func teardownNeedsNoAnimation(_ suite: TestSuite) {
        suite.run("a teardown leaves the surface at once") {
            let service = makeService()
            let host = service.windowHost!
            let session = UUID()
            var started = false

            _ = service.acquireTalkifyPresentation(sessionID: session)
            service.whenTalkifyPresentationSettled(sessionID: session) { started = true }
            service.releaseTalkifyPresentation(sessionID: session)
            suite.expect(host.transitions == [.reveal, .dismiss],
                         "the teardown closes the surface with the island's standard dismiss")
            suite.expect(service.talkifyPresentation == nil, "the surface is gone at once")
            host.settle()
            suite.expect(!started, "a torn-down session starts no dictation")
        }
    }
}
