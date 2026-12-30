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
/// `whenTalkifyPresentationClosed`, `beginTalkifyDeparture`, `finishTalkifyDeparture`,
/// `retireTalkifyPresentation`,
/// `releaseTalkifyPresentation`, `finishTalkifyRelocationRevealIfNeeded`, and the
/// surface's `isTalkifyDeparting`, `talkifySurfaceIsUp`, `talkifyHUDLayoutWidth`,
/// `usesGlassSurface`. Dictation's post-close services enter through
/// `whenTalkifyPresentationClosed`.
///
/// The host double answers as `NotchWindowHost` does: a presentation request
/// reports the content transition it asked for, an animated change of size
/// starts the island's shape spring, and `whenSettled` runs its actions when
/// that spring finishes at `settle()`. The contract's `surfaceSize` follows the
/// production rule for the dictation surface - a departing HUD closes with the
/// resting strip - and reads the production `isTalkifyDeparting` to do it, and
/// scales with the snapshot's HUD scale and live translation row the way the
/// production rule measures them. The `TalkifySettings` double supplies the
/// appearance the production acquisition captures into the first snapshot.
///
/// Nothing here animates: what is under test is which request the island is
/// asked for, and when the dictation's own work is allowed to run.
enum TalkifyNotchPresentationContract {
    /// The dictation HUD as the island sees it: an identity and a phase.
    enum TalkifyHUDPhase: Equatable {
        case listening, latched, transcribing, finalizing, shaping, message, transcriptReady
    }
    // The appearance styles the production acquisition reads from settings.
    enum TalkifyVoiceVisualStyle: Equatable { case waveform, edgeGlow, edgeGlowDraft, compact, flyingGhost }
    enum TalkifyWaveformStyle: Equatable { case chartLine }
    enum TalkifyLongDraftStyle: Equatable { case growDown }
    enum TalkifyHUDPalette: Equatable { case intelligence }
    enum TalkifyRevealStyle: Equatable { case slide }

    struct TalkifyHUDSnapshot: Equatable {
        /// Mirrors the production snapshot's live-draft stage model: the
        /// two-row translation stage ends in a bottom inset equal to the
        /// draft's side inset.
        static let draftSideInset: CGFloat = 24
        static func translatedRowHeight(scale: CGFloat) -> CGFloat {
            let font = NSFont.systemFont(ofSize: 24 * scale, weight: .medium)
            return ceil(font.ascender - font.descender + font.leading)
        }
        static func draftStageHeight(scale: CGFloat, showsTranslation: Bool) -> CGFloat {
            guard showsTranslation else { return 40 * scale }
            return 40 * scale + 2 + translatedRowHeight(scale: scale) + draftSideInset * scale
        }
        var sessionID: UUID
        var phase: TalkifyHUDPhase = .listening
        var voiceVisual: TalkifyVoiceVisualStyle?
        var waveformStyle: TalkifyWaveformStyle?
        var longDraftStyle: TalkifyLongDraftStyle?
        var hudPalette: TalkifyHUDPalette?
        var hudShowsTranscript: Bool?
        var hudScale: Double?
        var flyingGhostShowsDraft: Bool?
        var liveTranslationEnabled = false
        var hudClearsMenuBar: Bool?
        var revealStyle: TalkifyRevealStyle?
    }
    /// The preferences the island reads when it lends its surface: the
    /// production acquisition captures this appearance into the first snapshot.
    final class TalkifySettings {
        static let shared = TalkifySettings()
        var voiceVisual: TalkifyVoiceVisualStyle = .edgeGlowDraft
        var waveformStyle: TalkifyWaveformStyle = .chartLine
        var longDraftStyle: TalkifyLongDraftStyle = .growDown
        var hudPalette: TalkifyHUDPalette = .intelligence
        var hudShowsTranscript = true
        var hudScale = 1.0
        var flyingGhostShowsDraft = true
        var liveTranscriptTranslationTargetLanguageIdentifier: String?
        var hudClearsMenuBar = false
        var revealStyle: TalkifyRevealStyle = .slide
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
            // The canvas keeps its departure blackout across every later
            // transition - the dismiss that brings the resting strip's content,
            // the spring's own frames - and only a finished departure lifts it.
            // Mirrors NotchWindowHost: a departure, once begun, is a fact of the
            // present until finishDeparture closes it; a later transition never
            // clears the flag on its own.
            if transitionContent == .depart { departsContent = true }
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

        /// The departure's blackout lifted, as `NotchWindowHost.finishDeparture`
        /// lifts it once the closing spring has settled.
        var departuresFinished = 0
        func finishDeparture() {
            departuresFinished += 1
            departsContent = false
        }
    }

    class State: ObservableObject {
        let objectWillChange = ObservableObjectPublisher()
        var windowHost: Host?
        /// A page departure in flight; Talkify's own departure never arms
        /// one, so its finish always answers for itself.
        var departureRevealHost: Host?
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
        var talkifyDepartureActions: [UUID: () -> Void] = [:]
        var talkifyDepartureSurfaceWidth: CGFloat?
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
                // The production surface follows the HUD's measured size: the
                // width scales with the HUD scale, and the live translation
                // row doubles the width while the height grows by the draft
                // stage: the transcript row, the translated row, their
                // spacing, and a bottom inset equal to the draft's side inset.
                let scale = talkifyPresentation.hudScale ?? 1
                let translation: CGFloat = talkifyPresentation.liveTranslationEnabled ? 2 : 1
                let housing = talkifySurfaceSize.height - 40
                return CGSize(width: talkifySurfaceSize.width * scale * translation,
                              height: housing + TalkifyHUDSnapshot.draftStageHeight(
                                  scale: scale,
                                  showsTranslation: talkifyPresentation.liveTranslationEnabled
                              ))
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
        deferredServicesRideTheSettledCollapse(suite)
        servicesWithNoSpringRunAtOnce(suite)
        takeoverPaysTheDepartingSession(suite)
        departingHudKeepsItsMeasuredWidth(suite)
        relocationDefersTheRevealAndKeepsTheCompletion(suite)
        openingRunsToTheMeasuredHudSize(suite)
        translationDoublesTheOpeningTarget(suite)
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
            suite.expect(host.departuresFinished == 1 && !host.departsContent,
                         "the settled collapse finishes its departure, so the resting activity fades in instead of a bare black pill")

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
            suite.expect(host.departuresFinished == 1 && !host.departsContent,
                         "the settled collapse finishes its departure, so the resting activity fades in instead of a bare black pill")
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

    /// 10. The opening spring runs to the HUD's measured size. The first
    /// content update the controller publishes lands with no size change, so a
    /// dictation opened at 80% never spends the reveal at the full width and
    /// jump to 80% when the spring settles.
    private static func openingRunsToTheMeasuredHudSize(_ suite: TestSuite) {
        suite.run("the opening runs to the measured 80% HUD size") {
            let settings = TalkifyNotchPresentationContract.TalkifySettings.shared
            settings.hudScale = 0.8
            settings.liveTranscriptTranslationTargetLanguageIdentifier = nil
            let service = makeService()
            let host = service.windowHost!
            let session = UUID()

            _ = service.acquireTalkifyPresentation(sessionID: session)
            suite.expect(service.talkifyPresentation?.hudScale == 0.8,
                         "the first snapshot carries the HUD's scale")

            // The controller's first full snapshot, as `showListening` publishes it.
            var full = service.talkifyPresentation!
            full.hudScale = settings.hudScale
            service.updateTalkifyPresentation(sessionID: session, snapshot: full)

            let measured = CGSize(width: 620 * 0.8, height: 100 - 8 + 40 * 0.8)
            suite.expect(host.sizes.first == measured,
                         "the reveal is asked for the scaled HUD, not the full one")
            suite.expect(host.sizes.first == host.sizes.last,
                         "the content update lands with no size change: no mid-spring jump")

            settings.hudScale = 1.0
        }
    }

    /// 11. With live transcript translation on, the opening measures the
    /// two-row surface from the first frame - housing, both rows, and the
    /// bottom inset - so the translation row never retargets a spring that is
    /// already running, and the surface is not doubled by a dead housing band.
    private static func translationDoublesTheOpeningTarget(_ suite: TestSuite) {
        suite.run("live translation measures the two-row surface from the first frame") {
            let settings = TalkifyNotchPresentationContract.TalkifySettings.shared
            settings.hudScale = 0.8
            settings.liveTranscriptTranslationTargetLanguageIdentifier = "fr_FR"
            let service = makeService()
            let host = service.windowHost!
            let session = UUID()

            _ = service.acquireTalkifyPresentation(sessionID: session)
            suite.expect(service.talkifyPresentation?.liveTranslationEnabled == true,
                         "the first snapshot knows the live translation is on")

            var full = service.talkifyPresentation!
            full.liveTranslationEnabled = true
            service.updateTalkifyPresentation(sessionID: session, snapshot: full)

            // One housing band, the transcript row, the translated row at its
            // natural height, their spacing, and a bottom inset equal to the
            // draft's side inset: the translated text sits off the bottom edge
            // exactly as far as it sits off the island's sides.
            let housing: CGFloat = 132 - 40 // the fixture's housing band at full scale
            let measured = CGSize(width: 620 * 0.8 * 2,
                                  height: housing + TalkifyNotchPresentationContract.TalkifyHUDSnapshot
                                    .draftStageHeight(scale: 0.8, showsTranslation: true))
            suite.expect(host.sizes.first == measured,
                         "the reveal is asked for the two-row translation surface")
            suite.expect(host.sizes.first == host.sizes.last,
                         "the translation row lands with no size change")

            settings.hudScale = 1.0
            settings.liveTranscriptTranslationTargetLanguageIdentifier = nil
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

    /// 12. The session's post-close services - the ducker's restoration and
    /// its end sound - run on the closing spring's completion, not in the
    /// turn that asks for the collapse: the closing spring's frames belong
    /// to the island, as the opening's belong to it before dictation starts.
    private static func deferredServicesRideTheSettledCollapse(_ suite: TestSuite) {
        suite.run("post-close services ride the settled collapse") {
            let service = makeService()
            let host = service.windowHost!
            let session = UUID()
            var restored = false

            _ = service.acquireTalkifyPresentation(sessionID: session)
            host.settle()
            _ = service.retireTalkifyPresentation(sessionID: session)
            service.whenTalkifyPresentationClosed(sessionID: session) { restored = true }
            suite.expect(!restored, "the closing spring's frames are the island's own")
            suite.expect(service.talkifyPresentation?.sessionID == session,
                         "the HUD is mounted while the collapse runs")

            host.settle()
            suite.expect(restored, "the collapse's completion pays the session")
            suite.expect(service.talkifyPresentation == nil,
                         "the HUD left when the spring settled")
        }
    }

    /// 13. A session released with no spring to wait for is paid at once:
    /// no settle will come for it, and none is waited for.
    private static func servicesWithNoSpringRunAtOnce(_ suite: TestSuite) {
        suite.run("a release with no spring pays the session at once") {
            let service = makeService()
            let session = UUID()
            var restored = false

            _ = service.acquireTalkifyPresentation(sessionID: session)
            service.releaseTalkifyPresentation(sessionID: session)
            service.whenTalkifyPresentationClosed(sessionID: session) { restored = true }
            suite.expect(restored, "with no collapse to settle, the work is owed in this turn")
        }
    }

    /// 14. A new session taking the surface from a departing one runs the
    /// departing session's owed services at the takeover: the ducked volume
    /// is restored before the new session can duck the output again.
    private static func takeoverPaysTheDepartingSession(_ suite: TestSuite) {
        suite.run("a takeover pays the departing session") {
            let service = makeService()
            let host = service.windowHost!
            let old = UUID()
            let fresh = UUID()
            var restored = false

            _ = service.acquireTalkifyPresentation(sessionID: old)
            host.settle()
            _ = service.retireTalkifyPresentation(sessionID: old)
            service.whenTalkifyPresentationClosed(sessionID: old) { restored = true }
            suite.expect(!restored, "the departing session waits for its spring")
            suite.expect(service.acquireTalkifyPresentation(sessionID: fresh),
                         "a new session takes the surface from the departing one")
            suite.expect(restored, "the takeover pays the departing session's restoration")
            host.settle()
            suite.expect(service.talkifyPresentation?.sessionID == fresh,
                         "the new session's opening stands")
        }
    }

    /// 15. The departing HUD keeps the width it was measured at: the shape
    /// closes to the strip while the surface lays out at the size it opened
    /// with, so the closing spring runs no transcript re-fit and no glow
    /// re-layout at the strip's narrow width.
    private static func departingHudKeepsItsMeasuredWidth(_ suite: TestSuite) {
        suite.run("the departing HUD keeps its measured width") {
            let service = makeService()
            let host = service.windowHost!
            let session = UUID()
            let resting = service.geometry.restingSize(showsContent: true)

            _ = service.acquireTalkifyPresentation(sessionID: session)
            host.settle()
            let measured = service.talkifyHUDLayoutWidth
            suite.expect(measured == service.talkifySurfaceSize.width,
                         "the open HUD lays out at the surface's width")

            _ = service.retireTalkifyPresentation(sessionID: session)
            suite.expect(host.sizes.last == resting,
                         "the shape closes to the resting strip's size")
            suite.expect(service.talkifyHUDLayoutWidth == measured,
                         "the mounted content keeps the width it opened with")

            host.settle()
            suite.expect(service.talkifyHUDLayoutWidth == service.surfaceSize.width,
                         "at the settle the island is the strip's size again")
        }
    }
}
