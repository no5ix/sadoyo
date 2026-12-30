// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Exercises the production hover handler with a controlled clock and pointer.
/// No input is posted and the user's preferences are never read or changed.
enum NotchHoverTests {
    typealias DispatchQueue = NotchScreenRefreshContract.DispatchQueue
    final class NSEvent {
        typealias EventTypeMask = AppKit.NSEvent.EventTypeMask
        static var mouseLocation = CGPoint.zero
        static var global: [Int: (NSEvent) -> Void] = [:]
        static var local: [Int: (NSEvent) -> NSEvent?] = [:]
        static var nextID = 0
        static func addGlobalMonitorForEvents(matching: EventTypeMask, handler: @escaping (NSEvent) -> Void) -> Any? {
            nextID += 1; global[nextID] = handler; return nextID
        }
        static func addLocalMonitorForEvents(matching: EventTypeMask, handler: @escaping (NSEvent) -> NSEvent?) -> Any? {
            nextID += 1; local[nextID] = handler; return nextID
        }
        static func removeMonitor(_ token: Any) { global[token as! Int] = nil; local[token as! Int] = nil }
    }
    enum UserDefaults {
        static var standard = Preferences()
        struct Preferences {
            var enabled = true, expands = true, hides = false, fullscreenHover = false
            var delay = NotchSupport.defaultHoverDelay
            var closeDelay = NotchSupport.defaultCloseDelay
            func bool(forKey key: String) -> Bool {
                switch key {
                case DefaultsKey.notchHideUntilHover: return hides
                case DefaultsKey.notchOpenOnHover: return enabled
                case DefaultsKey.notchHoverInFullscreen: return fullscreenHover
                default: return expands
                }
            }
            func double(forKey key: String) -> Double { delay }
        }
    }
    enum AssistiveKeyboard {
        static var active = false
        static func ownsCocoaPoint(_ point: CGPoint) -> Bool { active }
    }
    final class NSWorkspace {
        static let shared = NSWorkspace()
        var accessibilityDisplayShouldReduceMotion = false
    }
    struct ChildWindowStub { var isVisible = true; var frame = CGRect.zero }
    struct PanelStub { var childWindows: [ChildWindowStub]? }
    final class Host {
        var childWindows: [Child]?
        var childWindowFrames: [CGRect] {
            get { childWindows?.map(\.frame) ?? [] }
            set {
                childWindows = newValue.map { frame in
                    let child = Child()
                    child.frame = frame
                    return child
                }
            }
        }
        var panel: PanelStub {
            PanelStub(childWindows: childWindows?.map { ChildWindowStub(isVisible: $0.isVisible, frame: $0.frame) })
        }
        var visible = true
        var rect = CGRect.zero
        /// The door's own answers: the press, and the click, wired by the test to
        /// the production answers a copy's window is given in `syncMirrors`.
        var activationRect = CGRect.zero
        var willPress: (() -> Void)?
        var activate: (() -> Void)?
        func setActivationArea(_ rect: CGRect, title: String, willPress: @escaping () -> Void,
                               activate: @escaping () -> Void) {
            activationRect = rect
            self.willPress = willPress
            self.activate = activate
        }
        /// The closed island's place inside a banner that grew over it, as the
        /// production host keeps it for hover.
        var hoverArea: CGRect?
        func setHoverArea(_ area: CGRect?) { hoverArea = area }
        /// The window's own report of the pointer entering and leaving: production
        /// wires a copy's island answer to this, for that copy's display alone.
        var hoverHandler: ((Bool) -> Void)?
        func setHoverHandler(_ handler: @escaping (Bool) -> Void) { hoverHandler = handler }
        /// The floating controls' hover rects on screen, margin included.
        var controls: [CGRect] = []
        var departsContent = true
        func finishDeparture() { departsContent = false }
        var isConcealedForMissionControl = false
        /// The island's open menu/popover, hosted by AppKit in a child window of
        /// the panel; the panel stub mirrors those children for production's checks.
        final class Child {
            var isVisible = true
            var frame = CGRect.zero
        }
        var revealChecks = 0
        func blocksHoverReveal() -> Bool {
            revealChecks += 1
            return isConcealedForMissionControl
        }
        func containsHover(_ point: CGPoint) -> Bool {
            guard visible, !isConcealedForMissionControl else { return false }
            let surface = CGRect(origin: .zero, size: rect.size)
            let local = CGPoint(x: point.x - rect.minX, y: rect.maxY - point.y)
            if surface.contains(local) { return true }
            if let area = hoverArea, area.contains(local) { return true }
            return controls.contains { $0.contains(point) }
        }
    }
    /// A display's own island, as the service keeps its copies: the window built
    /// for that display, the pointer's place on that display, the opening its
    /// pointer asked for, and whether this window draws the island's page. The
    /// test says where the pointer is and runs the deadline for itself.
    final class Mirror {
        let id: CGDirectDisplayID
        let host = Host()
        let model: NotchMirrorModel
        var inside = false
        var hover = NotchHoverState()
        var hoverWork: DispatchWorkItem?
        var lastSize: CGSize?
        init(id: CGDirectDisplayID, geometry: NotchGeometry) {
            self.id = id
            model = NotchMirrorModel(displayID: id, geometry: geometry, size: CGSize(width: 180, height: 32))
        }
        func cancelHoverWork() { hoverWork?.cancel(); hoverWork = nil }
        /// The pointer's deadline for this display, run when the test says it is up.
        func runHoverWork() { hoverWork?.perform(); hoverWork = nil }
    }
    enum NotchContentTransition { case none, reveal, dismiss, depart, replace }
    enum NotchMusicService {
        static let shared = Reader()
        final class Reader {
            enum Command { case toggle }
            var playback: NotchPlayback?
            /// Whether the player takes a command now, and whether one is still on its way.
            var performs = true, commandPending = false, accepts = true
            var sent: [NotchPlaybackContext?] = []
            func canPerform(_ command: Command) -> Bool { performs && playback?.commandContext != nil }
            func send(_ command: Command, context: NotchPlaybackContext?) -> Bool { sent.append(context); return accepts }
            func reset() { performs = true; commandPending = false; accepts = true; sent = [] }
        }
    }
    /// The strip's track by title; the real snapshot also holds its cover and geometry.
    struct NotchCompactMusicSnapshot: Equatable {
        let title: String
        var playback: NotchPlayback {
            NotchPlayback(track: RadialNowPlayingSnapshot(title: title, artist: "Artist", album: nil, artworkData: nil,
                                                          appBundleIdentifier: "org.example.player", appPID: 42),
                          isPlaying: false, elapsed: 0, duration: 200, rate: 0, sampledAt: Date(), canSeek: false)
        }
    }
    class State {
        var noticeFitsInPlace = false
        /// The capsule measures a countdown's mark by the widest form the rule
        /// writes, and the form depends on the countdown's mode. This fixture has
        /// no timer service, so its answer is a standing one: a countdown.
        var timerCountsUp = false
        func schedulePointerFollow() {}
        var hiddenInFullscreen = false
        var fullscreenCompact: Bool { hiddenInFullscreen && !expanded && !peeking }
        var showsSystemFeedback = true, routesNotices = true
        /// Hidden until hover and set to show activity, as Settings has it.
        var hiddenShowsActivity = false
        var running = true, suspended = false, inside = false, hoverEmphasized = false
        var pinned = false, heldDrag = false, keepsWorkingSurface = false
        var expanded = false, peeking = false, dragPlaceholder = false, openedByHover = false
        var captureControls: Bool?, notice: NotchNotice?
        var noticeExpanded = false
        var noticeWork: DispatchWorkItem?
        var departingNotice: NotchNotice?
        var departureWork: DispatchWorkItem?
        var trackWork: DispatchWorkItem?
        var awaitsTrackNotice = false
        var presentedMusic: NotchCompactMusicSnapshot?
        var heldMusic: NotchCompactMusicSnapshot?
        var musicStripPointer: NotchMusicStripPart?
        var musicStripNamed = false
        var musicStripRequest: Bool?
        var musicStripHeldSong: NotchPlaybackContext?
        var musicStripHeldMusic: NotchCompactMusicSnapshot?
        var musicTitleWork: DispatchWorkItem?
        var capsuleMusicTitleShown = false
        static let musicTitleDuration: TimeInterval = 4
        var musicNamingWork: DispatchWorkItem?
        var musicRequestWork: DispatchWorkItem?
        var musicStripFitsInPlace = false
        var openedActivities: [NotchModule] = []
        func openActivity(_ module: NotchModule, on display: CGDirectDisplayID? = nil) {
            openedActivities.append(module)
        }
        var compactMusicIsVisible: Bool {
            !fullscreenCompact && !expanded && !peeking && !dragPlaceholder && notice == nil && captureControls == nil
                && compactActivity == .music
        }
        var capsuleMusicRefreshes = 0
        func refreshCapsuleMusic() { capsuleMusicRefreshes += 1 }
        var compactActivity: NotchCompactActivity?
        var compactActivities: [NotchCompactActivity] = []
        var activityPickerMenuOpen = false
        var hoverState = NotchHoverState()
        var hiddenHoverMonitors: [Any] = []
        var hoverExitMonitors: [Any] = []
        /// The moves followed for every copy's island at once, as production arms
        /// one pair of monitors for all of them.
        var pointerWatchMonitors: [Any] = []
        var hoverWork: DispatchWorkItem?
        var shelfDragExitWork: DispatchWorkItem?
        var captureHover: ((Bool) -> Void)?
        /// A capture preview drawn by a copy's window hears that copy's pointer and
        /// not the island's own, and a page whose window has gone hands its preview
        /// to the preview's own fallback. The fixture answers which window draws the
        /// preview, and counts the hand-off, because no window is laid out here.
        var capturePreviewOnCopy = false
        var showsCapturePreview = false
        var captureFallback: (() -> Void)?
        var captureFallbacks = 0
        func clearCapture() { captureFallback = nil; captureClose = nil }
        var captureClose: (() -> Void)?
        func updateCaptureControlsHover(wasInside: Bool) {}
        /// A copy's peek is drawn by its own window, whose size the test does not
        /// lay out: the fixture only counts that the copy was asked to redraw.
        var mirrorSyncs = 0
        func syncMirrors() { mirrorSyncs += 1 }
        func updateCaptureControlsClickThrough() {}
        /// Popover/menu windows AppKit hosts in child windows of the panel. The
        /// frames flow into the host window's stub, which is what production's
        /// hover and shelf-drag checks read.
        var childWindowFrames: [CGRect] {
            get { windowHost?.childWindowFrames ?? [] }
            set { windowHost?.childWindowFrames = newValue }
        }
        var windowHost: Host? = Host()
        /// A page departure in flight; nil whenever no collapse is masking
        /// the content, as in every hover scenario here.
        var departureRevealHost: Host?
        var geometry = NotchGeometry(screen: CGRect(x: -1920, y: 900, width: 1920, height: 1080),
                                     safeAreaTop: 0, cameraWidth: 0, menuBarHeight: 22, compactSideRoom: 64)
        var compactActivityGeometry: NotchGeometry { geometry.compactMusicGeometry }
        var surfaceSize: CGSize {
            if fullscreenCompact { return geometry.restingSize(showsContent: false) }
            if let notice {
                guard noticeExpanded else { return geometry.noticeSize(wingWidth: notice.preferredWingWidth) }
                return geometry.notificationPreviewSize(
                    contentHeight: notice.previewContentHeight(width: geometry.notificationPreviewContentWidth))
            }
            if expanded { return geometry.expanded }
            if peeking { return geometry.peek }
            let resting = compactActivity == nil ? geometry.collapsed : compactActivityGeometry.compactActivitySize
            return hoverEmphasized ? NotchHoverEmphasis.size(from: resting, geometry: geometry) : resting
        }
        /// The island's own news over the closed island, read as production reads it.
        var noticeCoversIsland: Bool {
            NotchSupport.answersPointerUnderNotice(hasNotice: notice != nil,
                                                   mirrored: notice?.notificationID != nil,
                                                   expanded: expanded, peeking: peeking)
        }
        /// The closed island's own place under a banner of the island's own:
        /// the whole surface the banner draws, as production reads it.
        var islandAreaUnderNotice: CGRect? {
            guard noticeCoversIsland else { return nil }
            let area = CGRect(origin: .zero, size: surfaceSize)
            guard area.width > 0, area.height > 0 else { return nil }
            return area
        }
        /// Out of sight at rest, as production reads it: the island has no window
        /// for the pointer to enter, so hover follows the pointer over its place.
        private var restsOutOfSight: Bool {
            UserDefaults.standard.bool(forKey: DefaultsKey.notchHideUntilHover)
                || (fullscreenCompact && !geometry.isNotched && !dragPlaceholder && captureControls == nil
                    && (hiddenInFullscreen
                        ? UserDefaults.standard.bool(forKey: DefaultsKey.notchHoverInFullscreen)
                        : UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover)))
        }
        /// Where the island answers: the surface it is drawing - its place at rest
        /// while it is out of sight - and the closed island's own place under a
        /// banner of the island's own.
        func pointerOverIsland(_ point: CGPoint) -> Bool {
            let size = restsOutOfSight ? geometry.collapsed : surfaceSize
            if geometry.contains(point, in: size) { return true }
            guard let area = islandAreaUnderNotice else { return false }
            return geometry.contains(point, in: size, area: area)
        }
        var openings = 0, closures = 0, feedbacks = 0
        var requestedModule: NotchModule?
        /// Whether an opening asked for the whole dashboard over the strip the
        /// pointer rests on, as the production open's `wholeDashboard` says.
        var askedWholeDashboard = false
        func open(_ module: NotchModule? = nil, takeFocus: Bool, wholeDashboard: Bool = false,
                  on display: CGDirectDisplayID? = nil) {
            requestedModule = module
            askedWholeDashboard = wholeDashboard
            askedDisplay = display
            openings += 1
            // The production rule: the act that opened the island answers why it
            // is open, and a page reached from inside an island the pointer
            // opened is still the pointer's page. `takeFocus` is the keyboard's
            // answer, which a card, a tile, the gallery, the panel and the pad
            // each ask for; it answers the opening, never the navigation.
            openedByHover = NotchSupport.openedByHover(opening: !expanded,
                                                       wasOpenedByHover: openedByHover,
                                                       takeFocus: takeFocus)
            expanded = true
            _ = expansion.asking(toOpen: display ?? (displayID ?? 0))
            mirrors[display ?? 0]?.hover.open()
            if display == nil || display == displayID { hoverState.open() }
            hoverWork?.cancel(); hoverWork = nil
            syncExpansion()
            updateBounds()
        }
        func collapse() {
            // The production collapse refuses while a drag holds the island.
            guard !heldDrag else { return }
            closures += 1; expanded = false; peeking = false; openedByHover = false
            expansion.closed()
            hoverState.close(pointerInside: windowHost?.containsHover(NSEvent.mouseLocation) == true)
            hoverWork?.cancel(); hoverWork = nil
            // Production's collapse asks for the pointer's moves no more: the page
            // is closed everywhere, so no copy has a hover left to keep it.
            pointerWatchMonitors.forEach(NSEvent.removeMonitor)
            pointerWatchMonitors.removeAll()
            syncExpansion()
            updateBounds()
        }
        func mutatePresentation(transitionContent: NotchContentTransition, _ change: () -> Void) { change(); updateBounds() }
        var refreshes = 0, menuSpaceSyncs = 0
        func refreshPresentation() { refreshes += 1; updateBounds() }
        func mascotNoticeBridgeStart(for incoming: NotchNotice) -> CGFloat? { nil }
        func bridgeMascotIntoNotice(_ shown: NotchNotice, from: CGFloat) {}
        func mascotNoticeBridgeBackStart(from ending: NotchNotice?) -> CGFloat? { nil }
        func bridgeMascotHome(from: CGFloat) {}
        func syncMenuSpaceMonitoring() { menuSpaceSyncs += 1 }
        func provideHapticFeedback() { feedbacks += 1 }
        /// Each other display's island, and the one display that draws the page.
        var displayID: CGDirectDisplayID? = 1
        var mirrors: [CGDirectDisplayID: Mirror] = [:]
        var showsOnAllDisplays = true
        var expansion = NotchDisplayExpansion()
        var pageIsOnIslandDisplay: Bool { expansion.owner != nil && expansion.owner == displayID }
        var askedDisplay: CGDirectDisplayID?
        var countdownOpenings = 0
        /// A copy of a countdown's strip is a door to its event, opened on the
        /// display whose island was asked.
        func openCountdownEvent(on display: CGDirectDisplayID? = nil) {
            countdownOpenings += 1
            open(nil, takeFocus: true, on: display)
        }
        /// A copy's window, built for its own display, and the pointer's place there.
        func addMirror(_ id: CGDirectDisplayID, screen: CGRect = CGRect(x: 0, y: 0, width: 1920, height: 1080)) -> Mirror {
            let geometry = NotchGeometry(screen: screen, safeAreaTop: 0, cameraWidth: 0, menuBarHeight: 22,
                                         compactSideRoom: 64)
            let mirror = Mirror(id: id, geometry: geometry)
            // The copy's window is built for its own display, and its whole
            // bounds answer the pointer there.
            mirror.host.rect = geometry.frame(for: mirror.model.size)
            mirrors[id] = mirror
            return mirror
        }
        /// A copy's pointer's place, read from that copy's own window, whose frame
        /// is its display's - so a pointer on one display is never inside another
        /// display's island.
        func pointerOverMirror(_ mirror: Mirror) -> Bool { mirror.host.containsHover(NSEvent.mouseLocation) }
        /// The page is one surface on one display's window. Production's
        /// `syncMirrors` answers which window draws it; the fixture answers with
        /// the same rule and the same model, so a test can count open pages.
        func syncExpansion() {
            for (id, mirror) in mirrors {
                let geometry = mirror.model.geometry
                _ = mirror.model.update(geometry: geometry, strip: geometry, size: mirror.model.size,
                                        activity: mirror.model.activity, expanded: expansion.presents(on: id))
            }
        }
        func updateBounds() {
            windowHost?.rect = geometry.frame(for: surfaceSize)
            // Production hands the closed island's place to the host whenever it
            // lays the surface out; the banner covering the strip is what makes
            // it a place the island answers.
            windowHost?.setHoverArea(islandAreaUnderNotice)
        }
    }

    static func displayExpansionChecks(_ suite: TestSuite) {
        func away() { NSEvent.mouseLocation = CGPoint(x: -12_000, y: -12_000) }
        func over(_ mirror: Mirror) { NSEvent.mouseLocation = CGPoint(x: mirror.host.rect.midX, y: mirror.host.rect.midY) }
        func overIsland(_ service: Service) {
            NSEvent.mouseLocation = CGPoint(x: service.geometry.screen.midX,
                                            y: service.geometry.screen.maxY - service.geometry.collapsed.height / 2)
        }
        func fresh() -> Service {
            DispatchQueue.main = NotchScreenRefreshContract.Scheduler()
            UserDefaults.standard = UserDefaults.Preferences()
            UserDefaults.standard.delay = 0.5
            NSEvent.global = [:]
            NSEvent.local = [:]
            AssistiveKeyboard.active = false
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion = false
            away()
            let service = Service()
            service.displayID = 1
            service.updateBounds()
            return service
        }
        func pages(_ service: Service) -> Int {
            (service.pageIsOnIslandDisplay ? 1 : 0) + service.mirrors.values.filter { $0.model.expanded }.count
        }
        /// A copy's door, wired to the production answers the way `syncMirrors`
        /// wires them in the app: the press, and the click.
        func door(_ service: Service, _ mirror: Mirror) {
            mirror.host.willPress = { [weak service, weak mirror] in mirror.map { service?.mirrorWillPress($0) } }
            mirror.host.activate = { [weak service, weak mirror] in mirror.map { service?.mirrorWasClicked($0) } }
        }

        // One island per display, one page, and the display whose pointer asked
        // for it draws it. Windows are never moved, and the pointer of one
        // display is never taken for the pointer of another.
        let service = fresh()
        let second = service.addMirror(2, screen: CGRect(x: 0, y: 0, width: 1920, height: 1080))
        let third = service.addMirror(3, screen: CGRect(x: 1920, y: 0, width: 1920, height: 1080))
        door(service, second)
        door(service, third)
        service.syncExpansion()
        suite.expect(service.expansion.owner == nil && !service.expanded && pages(service) == 0,
                     "no display draws a page at rest")

        // A menu/popover opened from the island lives in a child window: the
        // pointer over it is the pointer over the island, hidden or not.
        let withChild = fresh()
        let child = Host.Child()
        child.frame = CGRect(x: -12_000, y: -12_000, width: 1, height: 1)
        withChild.windowHost?.childWindows = [child]
        away()
        withChild.hover(true)
        suite.expect(withChild.inside,
                     "a pointer over the island's child window keeps the pointer on the island")
        child.isVisible = false
        away()
        withChild.hover(true)
        suite.expect(!withChild.inside,
                     "a pointer at a hidden child window's frame is not over the island")

        overIsland(service)
        service.hover(true)
        suite.expect(service.hoverWork != nil && !service.expanded, "the island's display waits out its own delay")
        service.hoverWork?.perform()
        suite.expect(service.expanded && service.expansion.owner == 1 && service.pageIsOnIslandDisplay
                     && pages(service) == 1,
                     "the island's own display draws the page opened on it")

        service.collapse()
        service.syncExpansion()
        over(second)
        service.mirrorHover(2, entered: true)
        suite.expect(second.hoverWork != nil && !service.expanded && service.expansion.owner == nil,
                     "a hover on a copy that has not outlasted the delay opens nothing")
        second.runHoverWork()
        suite.expect(service.expanded && service.expansion.owner == 2 && second.model.expanded
                     && !service.pageIsOnIslandDisplay && pages(service) == 1,
                     "the copy draws the page its own display's pointer opened")

        over(third)
        service.mirrorHover(3, entered: true)
        third.runHoverWork()
        service.syncExpansion()
        suite.expect(service.expansion.owner == 3 && third.model.expanded && !second.model.expanded
                     && !service.pageIsOnIslandDisplay && pages(service) == 1,
                     "a second display's hover closes the page where it was open, and only one page is open")

        // Each display answers its own pointer, on its own deadline.
        service.collapse()
        service.syncExpansion()
        over(second)
        service.mirrorHover(2, entered: true)
        over(third)
        service.mirrorHover(3, entered: true)
        second.runHoverWork()
        suite.expect(service.expansion.owner == nil && !service.expanded,
                     "a copy's opening whose pointer has gone to another display opens nothing")
        third.runHoverWork()
        suite.expect(service.expansion.owner == 3, "the display the pointer rests on is the one opened")

        service.collapse()
        over(third)
        service.mirrorHover(3, entered: true)
        away()
        service.mirrorHover(3, entered: false)
        suite.expect(third.hoverWork == nil && service.expansion.owner == nil,
                     "a hover shorter than the delay, ended by leaving the display, opens nothing")

        // The deadline, run by the clock the person chose.
        let timed = fresh()
        let copy = timed.addMirror(2)
        over(copy)
        timed.mirrorHover(2, entered: true)
        DispatchQueue.main.advance(0.1)
        suite.expect(timed.expansion.owner == nil && !timed.expanded, "the chosen delay is kept on a copy")
        DispatchQueue.main.advance(0.5)
        suite.expect(timed.expansion.owner == 2 && timed.expanded, "a hover past the chosen delay opens that display")

        // Clicks, on the copy and on the page's own display.
        service.collapse()
        service.syncExpansion()
        over(second)
        second.host.willPress?()
        suite.expect(second.hover.suppressed && second.hoverWork == nil,
                     "a press on a copy ends its opening and keeps the next approach")
        second.host.activate?()
        suite.expect(service.expanded && service.expansion.owner == 2 && service.askedDisplay == 2
                     && service.displayID == 1 && second.id == 2,
                     "a click on a copy opens the page there, and no island changes its display")
        second.host.activate?()
        suite.expect(!service.expanded && service.expansion.owner == nil && pages(service) == 0,
                     "a click on the display that carries the page closes it")

        // The island's own news is no door kept shut for a deliberate act, and a
        // mirrored notification is the person's own message, kept for its card.
        let timer = NotchNotice(event: .timer, title: "Time is up", detail: "Timer", symbol: "timer")
        let message = NotchNotice(event: .systemNotification, title: "Alex", detail: "Hello", symbol: "bell.fill",
                                  notification: NotchNotificationContent(app: "Chat", title: "Alex", subtitle: "",
                                                                         body: "Hello"),
                                  notificationID: UUID())
        service.notice = timer
        over(second)
        second.host.activate?()
        suite.expect(service.expanded && service.expansion.owner == 2,
                     "a click opens the page on a copy over a countdown's notice")
        service.collapse()
        service.mirrorHover(2, entered: true)
        second.runHoverWork()
        suite.expect(service.expansion.owner == 2, "a deliberate hover goes past a countdown's notice")
        service.collapse()
        service.notice = message
        over(third)
        service.mirrorHover(3, entered: true)
        suite.expect(third.hoverWork == nil && service.expansion.owner == nil,
                     "a mirrored notification keeps its own expansion under a copy's pointer")
        service.notice = nil

        // A display with no copy of its own answers nothing, and a page whose
        // window is gone is gone with it.
        service.collapse()
        service.syncExpansion()
        service.showsOnAllDisplays = false
        over(second)
        service.mirrorHover(2, entered: true)
        second.host.activate?()
        suite.expect(second.hoverWork == nil && !service.expanded && service.expansion.owner == nil,
                     "with the island on one display, a copy answers no pointer and opens no page")
        service.showsOnAllDisplays = true
        over(second)
        second.host.activate?()
        suite.expect(service.expansion.owner == 2, "a copy put back opens for its display's click")
        service.showsOnAllDisplays = false
        service.retireExpansion()
        service.syncExpansion()
        suite.expect(service.expansion.owner == nil && !service.expanded && pages(service) == 0,
                     "a page whose display has no window is closed, and not handed to another")
        service.showsOnAllDisplays = true

        // The island's own pointer opens the page on its own display, as the
        // pointer on a copy opened the page there.
        service.collapse()
        service.syncExpansion()
        over(third)
        service.mirrorHover(3, entered: true)
        third.runHoverWork()
        service.syncExpansion()
        suite.expect(service.expansion.owner == 3 && third.model.expanded, "precondition: the page is on a copy")
        overIsland(service)
        service.hover(true)
        service.hoverWork?.perform()
        suite.expect(service.expansion.owner == 1 && service.pageIsOnIslandDisplay && !third.model.expanded
                     && pages(service) == 1,
                     "the island's own pointer opens the page on the island's own display")
        away()
        hoverParityChecks(suite)
        pageLifecycleChecks(suite)
    }

    /// The lifecycle of a page the pointer opened, through the pages it opens.
    ///
    /// The hover opened the island, and a step inside the open page - a reading's
    /// card, a gallery tile, the panel, the pad, the whole dashboard - is a step
    /// inside the page the pointer asked for. It is not a second opening and it is
    /// not the pin, so it keeps the pointer's claim on the page while taking the
    /// keyboard for itself, and the leaving of the whole surface the island answers
    /// closes it at the pause the person chose. The pin is the Keep Open the person
    /// chose, and it is the only thing that outlasts that leaving; an island opened
    /// by a click keeps its own answer through the same steps.
    static func pageLifecycleChecks(_ suite: TestSuite) {
        func away() { NSEvent.mouseLocation = CGPoint(x: -12_000, y: -12_000) }
        func fresh() -> Service {
            DispatchQueue.main = NotchScreenRefreshContract.Scheduler()
            UserDefaults.standard = UserDefaults.Preferences()
            UserDefaults.standard.delay = 0.2
            UserDefaults.standard.closeDelay = 0.3
            NSEvent.global = [:]
            NSEvent.local = [:]
            AssistiveKeyboard.active = false
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion = true
            away()
            let service = Service()
            service.displayID = 1
            service.updateBounds()
            return service
        }
        func overIsland(_ service: Service) {
            NSEvent.mouseLocation = CGPoint(x: service.geometry.screen.midX,
                                            y: service.geometry.screen.maxY - service.geometry.collapsed.height / 2)
        }
        /// The pointer resting in the open page: the surface the island's window
        /// grew to, which is the region its leaving has to cross.
        func overPage(_ service: Service) {
            guard let host = service.windowHost else { return }
            NSEvent.mouseLocation = CGPoint(x: host.rect.midX, y: host.rect.midY)
        }
        func over(_ mirror: Mirror) {
            NSEvent.mouseLocation = CGPoint(x: mirror.host.rect.midX, y: mirror.host.rect.midY)
        }
        func pages(_ service: Service) -> Int {
            (service.pageIsOnIslandDisplay ? 1 : 0) + service.mirrors.values.filter { $0.model.expanded }.count
        }

        // The rule, stated once, for every way into a page: the opening answers
        // why the island is open, and a step inside the open page keeps that
        // answer however much of the keyboard it takes.
        suite.expect(NotchSupport.openedByHover(opening: true, wasOpenedByHover: false, takeFocus: false)
                     && !NotchSupport.openedByHover(opening: true, wasOpenedByHover: false, takeFocus: true)
                     && NotchSupport.openedByHover(opening: false, wasOpenedByHover: true, takeFocus: true)
                     && NotchSupport.openedByHover(opening: false, wasOpenedByHover: true, takeFocus: false)
                     && !NotchSupport.openedByHover(opening: false, wasOpenedByHover: false, takeFocus: false)
                     && !NotchSupport.openedByHover(opening: false, wasOpenedByHover: false, takeFocus: true),
                     "the opening answers why the island is open, and a step inside the open page keeps that answer whatever keyboard it takes")
        suite.expect(NotchSupport.closesOnPointerExit(expanded: true, peeking: false, openedByHover: true)
                     && NotchSupport.closesOnPointerExit(expanded: true, peeking: false, openedByHover: false)
                     && NotchSupport.closesOnPointerExit(expanded: false, peeking: true, openedByHover: false)
                     && !NotchSupport.closesOnPointerExit(expanded: false, peeking: false, openedByHover: false),
                     "every expanded page collapses on pointer exit regardless of opening method or page content")

        // A hover, a card's click, and the pointer's leaving: one page, one close.
        let service = fresh()
        overIsland(service)
        service.hover(true)
        DispatchQueue.main.advance(0.26)
        suite.expect(service.expanded && service.openedByHover && service.expansion.owner == 1,
                     "the hover opens the island's page on its own display")
        overPage(service)
        service.hover(true)
        suite.expect(service.hoverWork == nil && service.expanded && service.closures == 0,
                     "the pointer resting inside the open page asks for no close")
        service.open(nil, takeFocus: true, on: nil)
        suite.expect(service.openedByHover && service.expanded,
                     "a card's click inside the pointer's page does not turn it into a click's page")
        away()
        service.hover(false)
        suite.expect(service.hoverWork != nil, "leaving the page a card opened asks for the close")
        DispatchQueue.main.advance(0.1)
        suite.expect(service.expanded && service.closures == 0, "the pause the person chose is kept")
        DispatchQueue.main.advance(0.25)
        suite.expect(service.closures == 1 && !service.expanded && service.expansion.owner == nil,
                     "the page a card opened closes with the island at the chosen pause")

        // Coming back over the pause takes the close back, whatever page is open.
        let returning = fresh()
        overIsland(returning)
        returning.hover(true)
        DispatchQueue.main.advance(0.26)
        returning.open(nil, takeFocus: true, on: nil)
        away()
        returning.hover(false)
        suite.expect(returning.hoverWork != nil, "leaving the page asks for the close")
        overPage(returning)
        returning.hover(true)
        suite.expect(returning.hoverWork == nil, "the pointer coming back over the pause takes the close back")
        DispatchQueue.main.advance(1)
        suite.expect(returning.closures == 0 && returning.expanded, "and the page the pointer returned to stays open")

        // The pin outlasts the leaving, and taking it back returns the page to it.
        let pinned = fresh()
        overIsland(pinned)
        pinned.hover(true)
        DispatchQueue.main.advance(0.26)
        pinned.open(nil, takeFocus: true, on: nil)
        pinned.pinned = true
        away()
        pinned.hover(false)
        suite.expect(pinned.hoverWork == nil && pinned.expanded, "a pinned page is open over the pointer's leaving")
        DispatchQueue.main.advance(1)
        suite.expect(pinned.closures == 0 && pinned.expanded, "the pause closes nothing while the pin holds")
        pinned.pinned = false
        overIsland(pinned)
        pinned.hover(true)
        away()
        pinned.hover(false)
        suite.expect(pinned.hoverWork != nil, "unpinning gives the pointer's leaving its close back")
        DispatchQueue.main.advance(0.36)
        suite.expect(pinned.closures == 1, "and the page goes at the chosen pause")

        // A page opened by a click follows the same pointer-exit rule as a
        // page opened by hover. Opening is not Keep Open.
        let clicked = fresh()
        clicked.open(nil, takeFocus: true, on: nil)
        clicked.open(nil, takeFocus: true, on: nil)
        suite.expect(!clicked.openedByHover && clicked.expanded, "a click's opening retains its provenance")
        away()
        clicked.hover(false)
        suite.expect(clicked.hoverWork != nil, "leaving a click-opened page schedules the same automatic close")
        DispatchQueue.main.advance(0.36)
        suite.expect(clicked.closures == 1 && !clicked.expanded && clicked.expansion.owner == nil,
                     "a click-opened page collapses after the configured pointer-exit delay")

        // The same lifecycle on a copy: the page stays on the display whose island
        // was used, is the only page, and closes at that display's own leaving.
        let island = fresh()
        let copy = island.addMirror(2, screen: CGRect(x: 0, y: 0, width: 1920, height: 1080))
        over(copy)
        island.mirrorHover(2, entered: true)
        copy.runHoverWork()
        island.syncExpansion()
        suite.expect(island.expansion.owner == 2 && copy.model.expanded && island.openedByHover,
                     "a copy's hover opens its own page and records the pointer's claim")
        island.open(nil, takeFocus: true, on: 2)
        suite.expect(island.expansion.owner == 2 && island.askedDisplay == 2 && island.openedByHover
                     && pages(island) == 1,
                     "a page reached inside a copy's page stays on that display, keeps the pointer's claim, and is the only page")
        away()
        island.mirrorHover(2, entered: false)
        suite.expect(copy.hoverWork != nil, "leaving the copy's page asks for its close")
        let closed = island.closures
        copy.runHoverWork()
        suite.expect(island.closures == closed + 1 && island.expansion.owner == nil && pages(island) == 0,
                     "the page a copy's hover opened, opened wider by a card, closes at that copy's own pause")

        // The pointer crossing to another island retires the page the first display
        // owned and leaves no stale expansion behind: one page, on the island the
        // pointer is on, answered by that island's own leaving.
        let carried = island.closures
        away()
        over(copy)
        island.mirrorHover(2, entered: true)
        copy.runHoverWork()
        island.syncExpansion()
        suite.expect(island.expansion.owner == 2 && pages(island) == 1, "precondition: the copy carries the page")
        overIsland(island)
        island.hover(true)
        island.hoverWork?.perform()
        island.syncExpansion()
        suite.expect(island.expansion.owner == 1 && island.pageIsOnIslandDisplay && !copy.model.expanded
                     && pages(island) == 1 && island.openedByHover,
                     "the display the pointer reached takes the page, the copy keeps none, and one page is open")
        away()
        island.hover(false)
        suite.expect(island.hoverWork != nil, "the display that took the page answers its own leaving")
        DispatchQueue.main.advance(0.36)
        suite.expect(island.closures == carried + 1 && island.expansion.owner == nil,
                     "and closes the page it carries at its own pause")

        // A display unplugged while its page was pinned leaves no pin, and no
        // pointer's claim, to hold every island's hover shut.
        let unplugged = fresh()
        let second = unplugged.addMirror(3, screen: CGRect(x: 1920, y: 0, width: 1920, height: 1080))
        over(second)
        unplugged.mirrorHover(3, entered: true)
        second.runHoverWork()
        unplugged.syncExpansion()
        unplugged.pinned = true
        suite.expect(unplugged.expansion.owner == 3 && unplugged.pinned, "precondition: a copy's page is pinned")
        unplugged.showsOnAllDisplays = false
        unplugged.retireExpansion()
        unplugged.syncExpansion()
        suite.expect(unplugged.expansion.owner == nil && !unplugged.expanded && !unplugged.pinned
                     && !unplugged.openedByHover && pages(unplugged) == 0,
                     "the page whose window has gone is closed, and the pin and the pointer's claim made for it go with it")
        unplugged.showsOnAllDisplays = true
        overIsland(unplugged)
        unplugged.hover(true)
        suite.expect(unplugged.hoverWork != nil, "the island's hover answers again with nothing left holding it shut")
        DispatchQueue.main.advance(0.26)
        suite.expect(unplugged.expanded && unplugged.expansion.owner == 1,
                     "and the island opens on its own display, where its window stands")
    }

    /// One hover lifecycle, asked of the island's own window and of each copy's
    /// in the same order, on the same clock: the entry, the delay the person
    /// chose, the page that delay opens there, the open page that is part of the
    /// region the pointer is inside, and the leaving that closes it.
    ///
    /// The island's window and a copy's window are the same island at two
    /// places, and the answers a window reports - the entry, and the leaving -
    /// are its own. A copy answers a leaving it was never told about as well:
    /// its own entry starts the pointer's moves being followed, so the leaving
    /// that its opening makes unreportable still closes the page. That is the
    /// whole of the difference the external displays lived on.
    static func hoverParityChecks(_ suite: TestSuite) {
        func away() { NSEvent.mouseLocation = CGPoint(x: -12_000, y: -12_000) }
        /// The pointer's moves, as the monitors each island asked to follow hear
        /// them - the global monitor only, and once per move, as a move over the
        /// rest of the system is answered. No report of a leaving is among them:
        /// that is the point.
        func reportMove() {
            let event = NSEvent()
            NSEvent.global.values.forEach { $0(event) }
        }
        func fresh() -> Service {
            DispatchQueue.main = NotchScreenRefreshContract.Scheduler()
            UserDefaults.standard = UserDefaults.Preferences()
            UserDefaults.standard.delay = 0.2
            NSEvent.global = [:]
            NSEvent.local = [:]
            AssistiveKeyboard.active = false
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion = true
            away()
            let service = Service()
            service.displayID = 1
            service.updateBounds()
            return service
        }
        func pages(_ service: Service) -> Int {
            (service.pageIsOnIslandDisplay ? 1 : 0) + service.mirrors.values.filter { $0.model.expanded }.count
        }
        func overIsland(_ service: Service) {
            NSEvent.mouseLocation = CGPoint(x: service.geometry.screen.midX,
                                            y: service.geometry.screen.maxY - service.geometry.collapsed.height / 2)
        }
        func over(_ mirror: Mirror) {
            NSEvent.mouseLocation = CGPoint(x: mirror.host.rect.midX, y: mirror.host.rect.midY)
        }

        let service = fresh()
        let second = service.addMirror(2, screen: CGRect(x: 1920, y: 0, width: 1920, height: 1080))
        let third = service.addMirror(3, screen: CGRect(x: 3840, y: 0, width: 1920, height: 1080))
        // Production's syncMirrors wires a copy's hover to that copy, named for
        // its own display; the fixture builds the window, so the same wiring is
        // done here.
        for copy in [second, third] {
            copy.host.setHoverHandler { [weak service] entered in service?.mirrorHover(copy.id, entered: entered) }
        }

        // The island's own window, step by step.
        overIsland(service)
        service.hover(true)
        suite.expect(service.hoverWork != nil && service.hoverExitMonitors.count == 2 && !service.expanded,
                     "the island follows the pointer's moves from its own entry, at the chosen delay")
        service.hoverWork?.perform()
        suite.expect(service.expanded && service.expansion.owner == 1 && pages(service) == 1,
                     "precondition: the island's hover opened the page on its own display")
        // The open page is the island grown: a pointer inside it is inside the
        // whole island, and the island keeps the page it was asked for.
        service.updateBounds()
        overIsland(service)
        service.hover(false)
        suite.expect(service.expanded && service.hoverWork == nil && service.expansion.owner == 1
                     && pages(service) == 1,
                     "the pointer moving into the open page of the island's display closes nothing")
        away()
        service.hover(false)
        suite.expect(service.hoverWork != nil, "the island's leaving asks for its close at the chosen pause")
        service.hoverWork?.perform()
        suite.expect(!service.expanded && service.expansion.owner == nil && pages(service) == 0,
                     "the island collapses when its pointer leaves the whole island")

        // Each copy, step for step the same, with the copy's window reporting
        // nothing but the entry: every answer after it comes from the moves that
        // entry started being followed.
        for copy in [second, third] {
            let id = copy.id
            over(copy)
            copy.host.hoverHandler?(true)
            suite.expect(copy.hoverWork != nil && service.pointerWatchMonitors.count == 2 && !service.expanded,
                         "display \(id) follows the pointer's moves from its own entry, at the same delay the island keeps")
            copy.runHoverWork()
            service.syncExpansion()
            suite.expect(service.expanded && service.expansion.owner == id && copy.model.expanded
                         && pages(service) == 1 && service.pointerWatchMonitors.count == 2,
                         "display \(id) draws the page its pointer opened, and keeps following while it is open")
            // The page is this copy's window grown: the pointer moves down into
            // it, and the moves followed say the pointer is inside the island.
            copy.host.rect = copy.model.geometry.frame(for: copy.model.geometry.expanded)
            over(copy)
            reportMove()
            suite.expect(service.expanded && copy.hoverWork == nil && service.expansion.owner == id
                         && pages(service) == 1,
                         "the pointer moving into display \(id)'s open page is inside the whole island and closes nothing")
            away()
            reportMove()
            suite.expect(copy.hoverWork != nil, "a move followed out of display \(id)'s whole island asks for its close")
            // The same leaving told again, as it is told in the living app: the
            // copy's own window reports the pointer going, and more moves follow.
            // The deadline the first report asked for is kept through them, as the
            // island's own window keeps its close, and the page goes at the pause
            // the person chose - not never.
            copy.host.hoverHandler?(false)
            reportMove()
            reportMove()
            suite.expect(copy.hoverWork != nil, "the reports that follow display \(id)'s leaving keep the close it asked for, as the island's own reports keep its close")
            copy.runHoverWork()
            service.syncExpansion()
            suite.expect(!service.expanded && service.expansion.owner == nil && !copy.model.expanded
                         && pages(service) == 0 && service.pointerWatchMonitors.isEmpty,
                         "display \(id) collapses on a leaving told by the moves it follows, and follows nothing after")
        }

        // The pointer crossing from one display to the next: the page moves, the
        // display it leaves closes, and never two pages are open.
        over(second)
        second.host.hoverHandler?(true)
        second.runHoverWork()
        service.syncExpansion()
        suite.expect(service.expansion.owner == 2 && second.model.expanded, "precondition: display 2 carries the page")
        second.host.rect = second.model.geometry.frame(for: second.model.geometry.expanded)
        over(third)
        third.host.hoverHandler?(true)
        reportMove()
        suite.expect(second.hoverWork != nil && service.expansion.owner == 2,
                     "the pointer crossing away asks the display it leaves to close")
        third.runHoverWork()
        service.syncExpansion()
        suite.expect(service.expansion.owner == 3 && third.model.expanded && !second.model.expanded
                         && pages(service) == 1,
                     "the display the pointer reaches draws the one page, and the display it left is closed")
        let closures = service.closures
        second.runHoverWork()
        suite.expect(service.closures == closures && service.expansion.owner == 3 && pages(service) == 1,
                     "a close that finds the page on another display closes nothing, and opens none of its own")
        away()
        reportMove()
        third.runHoverWork()
        service.syncExpansion()
        suite.expect(service.closures == closures + 1 && service.expansion.owner == nil && pages(service) == 0,
                     "the last display's leaving closes the last page, and no island is left expanded")

        // A pointer that passes through and is gone leaves no state behind.
        over(second)
        second.host.hoverHandler?(true)
        suite.expect(second.hoverWork != nil && service.pointerWatchMonitors.count == 2, "precondition: display 2 is armed")
        away()
        second.host.hoverHandler?(false)
        suite.expect(second.hoverWork == nil && !second.inside && service.pointerWatchMonitors.isEmpty
                         && service.expansion.owner == nil && pages(service) == 0,
                     "a pointer that leaves before the delay opens nothing, closes nothing, and follows nothing after")
    }

    static func run(_ suite: TestSuite) {
        func expect(_ condition: Bool, _ message: String) {
            suite.expect(condition, message)
        }
        let volume = NotchNotice(event: .volume, title: "Volume", detail: "50%", symbol: "speaker.wave.2.fill", level: 0.5)
        // A mirrored notification is the person's own message, so the pointer
        // holds it and opens its card in place; the island's page stays closed.
        let message = NotchNotice(event: .systemNotification, title: "Alex", detail: "Hello", symbol: "bell.fill",
                                  notification: NotchNotificationContent(app: "Chat", title: "Alex", subtitle: "",
                                                                         body: "Hello"),
                                  notificationID: UUID())
        func fixture(physical: Bool = false) -> Service {
            DispatchQueue.main = NotchScreenRefreshContract.Scheduler()
            UserDefaults.standard = UserDefaults.Preferences()
            // Each case starts with no observers left by a pointer an earlier case never moved.
            NSEvent.global = [:]
            NSEvent.local = [:]
            AssistiveKeyboard.active = false
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion = false
            let service = Service()
            if physical {
                service.geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1470, height: 956),
                                                 safeAreaTop: 32, cameraWidth: 180, compactSideRoom: 64)
            }
            service.updateBounds()
            NSEvent.mouseLocation = CGPoint(x: service.geometry.screen.midX, y: service.geometry.screen.maxY)
            return service
        }
        func leave(_ service: Service) {
            NSEvent.mouseLocation = CGPoint(x: service.geometry.screen.minX, y: service.geometry.screen.minY)
            service.hover(false)
        }
        // The island's entry asks nothing: the page it opens holds every
        // activity at once, so no state of a resting island - two activities
        // running, a menu left open, an open page, capture controls, a notice,
        // full-screen hiding, Reduce Motion - brings back the old panel of
        // named choices and the way to combine two of them.
        for physical in [false, true] {
            for reduced in [false, true] {
                let picker = fixture(physical: physical)
                picker.compactActivity = .agents
                picker.compactActivities = [.agents, .music]
                NSWorkspace.shared.accessibilityDisplayShouldReduceMotion = reduced
                picker.hover(true)
                suite.expect(!picker.showsCompactActivityPicker,
                             "hovering an island with two activities running shows no chooser, including Reduce Motion")
                DispatchQueue.main.advance(2)
                suite.expect(picker.openings == 1 && !picker.showsCompactActivityPicker,
                             "the hover goes on to the island itself, and nothing is asked about the activities")
                picker.activityPickerMenuOpen = true
                suite.expect(!picker.showsCompactActivityPicker, "an open combination menu shows no chooser")
                picker.activityPickerMenuOpen = false
                leave(picker)
                suite.expect(!picker.showsCompactActivityPicker, "leaving shows no chooser")
                picker.expanded = true
                picker.inside = true
                suite.expect(!picker.showsCompactActivityPicker, "an open page shows no chooser")
                picker.expanded = false
                picker.captureControls = true
                suite.expect(!picker.showsCompactActivityPicker, "capture controls retain priority")
                picker.captureControls = nil
                picker.notice = volume
                suite.expect(!picker.showsCompactActivityPicker, "system notices retain priority")
                picker.notice = nil
                picker.hiddenInFullscreen = true
                suite.expect(!picker.showsCompactActivityPicker, "full-screen content hiding retains priority")
            }
        }
        for physical in [false, true] {
            let clickOnly = fixture(physical: physical)
            UserDefaults.standard.enabled = false
            let resting = clickOnly.surfaceSize
            clickOnly.hover(true)
            let emphasized = clickOnly.surfaceSize
            suite.expect(emphasized.height == resting.height + 5 && emphasized.width >= resting.width
                         && emphasized.width <= resting.width + 20 && clickOnly.hoverWork == nil,
                         "click-only islands pulse within available menu space without scheduling an opening")
            leave(clickOnly)
            suite.expect(clickOnly.surfaceSize == resting,
                         "leaving restores the resting island size")
        }
        let hiddenPulse = fixture()
        UserDefaults.standard.hides = true
        hiddenPulse.windowHost?.visible = false
        let hiddenResting = hiddenPulse.surfaceSize
        hiddenPulse.hover(true)
        suite.expect(hiddenPulse.surfaceSize == hiddenResting,
                     "an invisible island does not pulse before its hover reveal")
        let reducedMotion = fixture()
        UserDefaults.standard.enabled = false
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion = true
        let reducedResting = reducedMotion.surfaceSize
        reducedMotion.hover(true)
        suite.expect(reducedMotion.surfaceSize == reducedResting,
                     "Reduce Motion leaves the resting island still on hover")
        for physical in [false, true] {
            for opensOnHover in [false, true] {
                let compactPulse = fixture(physical: physical)
                UserDefaults.standard.enabled = opensOnHover
                compactPulse.compactActivity = .music
                compactPulse.updateBounds()
                let compactResting = compactPulse.surfaceSize
                compactPulse.hover(true)
                suite.expect(compactPulse.surfaceSize.height == compactResting.height + (opensOnHover ? 0 : 5)
                             && compactPulse.hoverEmphasized == !opensOnHover,
                             "a compact activity waits at rest for a hover opening and pulses for a click opening")
                leave(compactPulse)
                suite.expect(compactPulse.surfaceSize == compactResting,
                             "the compact activity returns to its original size on exit")
            }
        }
        for physical in [false, true] {
            for hides in [false, true] {
                for expands in [false, true] {
                    let hiddenFullscreen = fixture(physical: physical)
                    UserDefaults.standard.hides = hides
                    UserDefaults.standard.expands = expands
                    hiddenFullscreen.hiddenInFullscreen = true
                    hiddenFullscreen.windowHost?.visible = physical
                    hiddenFullscreen.syncHiddenHoverMonitoring()
                    hiddenFullscreen.hover(true)
                    DispatchQueue.main.advance(0.26)
                    suite.expect(NSEvent.global.isEmpty && NSEvent.local.isEmpty
                                 && hiddenFullscreen.hoverWork == nil && !hiddenFullscreen.peeking
                                 && hiddenFullscreen.openings == 0,
                                 "fullscreen hiding blocks hover unless separately enabled, on every display and opening mode")
                    hiddenFullscreen.hiddenInFullscreen = false
                    hiddenFullscreen.windowHost?.visible = !hides
                    hiddenFullscreen.syncHiddenHoverMonitoring()
                    hiddenFullscreen.hover(true)
                    DispatchQueue.main.advance(0.26)
                    suite.expect(expands ? hiddenFullscreen.openings == 1 : hiddenFullscreen.peeking,
                                 "leaving fullscreen restores the selected hover mode without changing its preferences")
                }
            }
            let cancelledFullscreen = fixture(physical: physical)
            UserDefaults.standard.fullscreenHover = true
            cancelledFullscreen.hiddenInFullscreen = true
            cancelledFullscreen.windowHost?.visible = physical
            cancelledFullscreen.syncHiddenHoverMonitoring()
            cancelledFullscreen.hover(true)
            suite.expect(cancelledFullscreen.hoverWork != nil,
                         "fullscreen hover waits for its configured deadline")
            UserDefaults.standard.fullscreenHover = false
            cancelledFullscreen.syncHiddenHoverMonitoring()
            DispatchQueue.main.advance(0.26)
            suite.expect(cancelledFullscreen.openings == 0 && !cancelledFullscreen.peeking
                         && NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                         "turning off fullscreen hover stops observers and prevents a pending reveal")

            let fullscreenOnly = fixture(physical: physical)
            UserDefaults.standard.enabled = false
            UserDefaults.standard.fullscreenHover = true
            fullscreenOnly.hiddenInFullscreen = true
            fullscreenOnly.windowHost?.visible = physical
            fullscreenOnly.syncHiddenHoverMonitoring()
            fullscreenOnly.hover(true)
            DispatchQueue.main.advance(0.26)
            suite.expect(fullscreenOnly.openings == 1 && fullscreenOnly.openedByHover,
                         "fullscreen-only hover opens independently of click-to-open outside fullscreen")
            leave(fullscreenOnly)
            DispatchQueue.main.advance(UserDefaults.standard.closeDelay + 0.01)
            suite.expect(!fullscreenOnly.expanded,
                         "a fullscreen-only hover opening closes when the pointer leaves")
            fullscreenOnly.hiddenInFullscreen = false
            fullscreenOnly.windowHost?.visible = true
            fullscreenOnly.syncHiddenHoverMonitoring()
            NSEvent.mouseLocation = CGPoint(x: fullscreenOnly.geometry.screen.midX, y: fullscreenOnly.geometry.screen.maxY)
            fullscreenOnly.hover(true)
            DispatchQueue.main.advance(0.26)
            suite.expect(fullscreenOnly.openings == 1 && !fullscreenOnly.peeking
                         && !UserDefaults.standard.enabled && !UserDefaults.standard.hides,
                         "fullscreen-only hover leaves click-to-open and visibility unchanged on the desktop")
        }
        let fullscreen = fixture(physical: true)
        UserDefaults.standard.fullscreenHover = true
        fullscreen.hiddenInFullscreen = true
        fullscreen.compactActivity = .music
        UserDefaults.standard.hides = true
        UserDefaults.standard.expands = false
        fullscreen.updateBounds()
        let blackSize = fullscreen.surfaceSize
        fullscreen.hover(true)
        suite.expect(blackSize == fullscreen.geometry.restingSize(showsContent: false)
                     && !fullscreen.hoverEmphasized && fullscreen.hoverWork != nil,
                     "fullscreen keeps the cutout black but schedules configured hover access even with cached music")
        DispatchQueue.main.advance(0.26)
        suite.expect(fullscreen.peeking && fullscreen.openings == 0,
                     "hover preview remains available from the black fullscreen cutout")
        // A simulated cutout kept out of full screen has no window to enter, so
        // the hover set to open it follows the pointer over its place instead.
        for expands in [true, false] {
            let simulatedFullscreen = fixture()
            UserDefaults.standard.fullscreenHover = true
            UserDefaults.standard.expands = expands
            simulatedFullscreen.hiddenInFullscreen = true
            simulatedFullscreen.windowHost?.visible = false
            simulatedFullscreen.syncHiddenHoverMonitoring()
            simulatedFullscreen.syncHiddenHoverMonitoring()
            suite.expect(NSEvent.global.count == 1 && NSEvent.local.count == 1,
                         "a simulated cutout hidden in full screen keeps one pair of movement observers")
            // The strip's far end, beyond the bare cutout full screen keeps.
            let strip = simulatedFullscreen.geometry.collapsed
            NSEvent.mouseLocation = CGPoint(x: simulatedFullscreen.geometry.screen.midX + strip.width / 2 - 2,
                                            y: simulatedFullscreen.geometry.screen.maxY)
            for handler in Array(NSEvent.global.values) { handler(NSEvent()) }
            DispatchQueue.main.advance(0.20)
            suite.expect(simulatedFullscreen.openings == 0 && !simulatedFullscreen.peeking,
                         "a simulated cutout hidden in full screen honors the hover delay")
            DispatchQueue.main.advance(0.06)
            suite.expect(expands ? simulatedFullscreen.openings == 1 && simulatedFullscreen.openedByHover
                                 : simulatedFullscreen.peeking && simulatedFullscreen.openings == 0,
                         "hovering a simulated cutout hidden in full screen opens it as hover is set to")
        }
        let clickFullscreen = fixture()
        UserDefaults.standard.enabled = false
        clickFullscreen.hiddenInFullscreen = true
        clickFullscreen.windowHost?.visible = false
        clickFullscreen.syncHiddenHoverMonitoring()
        clickFullscreen.hover(true)
        DispatchQueue.main.advance(0.26)
        suite.expect(NSEvent.global.isEmpty && NSEvent.local.isEmpty && clickFullscreen.hoverWork == nil
                     && !clickFullscreen.peeking && clickFullscreen.openings == 0,
                     "a simulated cutout hidden in full screen waits for a shortcut when it opens on click")
        let leavingFullscreen = fixture()
        UserDefaults.standard.fullscreenHover = true
        leavingFullscreen.hiddenInFullscreen = true
        leavingFullscreen.windowHost?.visible = false
        leavingFullscreen.syncHiddenHoverMonitoring()
        leavingFullscreen.hiddenInFullscreen = false
        leavingFullscreen.windowHost?.visible = true
        leavingFullscreen.syncHiddenHoverMonitoring()
        suite.expect(NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                     "leaving full screen hands hover back to the island's own window")
        // A timed capture still attached to the closed island keeps its
        // dismissal while the pointer moves elsewhere, and hears only the
        // pointer reaching the hidden island's place or leaving it.
        let heldFullscreen = fixture()
        UserDefaults.standard.fullscreenHover = true
        var heldPreviewHovered: [Bool] = []
        heldFullscreen.captureHover = { heldPreviewHovered.append($0) }
        heldFullscreen.hiddenInFullscreen = true
        heldFullscreen.windowHost?.visible = false
        heldFullscreen.syncHiddenHoverMonitoring()
        let heldAway = CGPoint(x: heldFullscreen.geometry.screen.minX, y: heldFullscreen.geometry.screen.minY)
        let heldTop = CGPoint(x: heldFullscreen.geometry.screen.midX, y: heldFullscreen.geometry.screen.maxY)
        for point in [heldAway, CGPoint(x: heldAway.x + 40, y: heldAway.y + 40)] {
            NSEvent.mouseLocation = point
            for handler in Array(NSEvent.global.values) { handler(NSEvent()) }
        }
        suite.expect(heldPreviewHovered.isEmpty,
                     "moves followed over a simulated cutout hidden in full screen leave a held capture's dismissal alone")
        for point in [heldTop, CGPoint(x: heldTop.x + 4, y: heldTop.y)] {
            NSEvent.mouseLocation = point
            for handler in Array(NSEvent.global.values) { handler(NSEvent()) }
        }
        suite.expect(heldPreviewHovered == [true] && heldFullscreen.hoverWork != nil,
                     "the pointer reaching a simulated cutout hidden in full screen pauses its held capture once")
        NSEvent.mouseLocation = heldAway
        for handler in Array(NSEvent.global.values) { handler(NSEvent()) }
        suite.expect(heldPreviewHovered == [true, false],
                     "the pointer leaving a simulated cutout hidden in full screen lets its held capture dismiss again")
        for physical in [false, true] {
            let service = fixture(physical: physical)
            let resting = service.surfaceSize
            service.hover(true)
            let initial = service.hoverWork
            suite.expect(!service.hoverEmphasized && service.surfaceSize == resting && initial != nil,
                         "hover opening keeps either display's island at rest instead of previewing before expansion")
            DispatchQueue.main.advance(0.20)
            suite.expect(service.openings == 0 && service.surfaceSize == resting,
                         "the island stays at rest throughout the configured hover opening delay")
            service.hover(false) // A tracking exit while the pointer is still inside.
            suite.expect(service.hoverWork === initial, "duplicate tracking events preserve the original opening deadline")
            DispatchQueue.main.advance(0.06)
            suite.expect(service.openings == 1 && service.openedByHover && service.hoverWork == nil,
                   "a deliberate hover opens after the default 250 ms on both physical and simulated cutouts")
            leave(service)
            let closing = service.hoverWork
            DispatchQueue.main.advance(0.10)
            service.hover(false)
            suite.expect(service.hoverWork === closing, "overlapping exit events do not postpone closing")
            DispatchQueue.main.advance(0.09)
            suite.expect(service.closures == 1 && service.hoverWork == nil,
                   "leaving either display's expanded island closes it within 190 ms")
            // The exit reported inside started following the pointer; the next
            // move after the island closed hands hover back to window tracking.
            for handler in Array(NSEvent.global.values) { handler(NSEvent()) }
            suite.expect(NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                   "the first move after the hover-opened island closed releases the pointer observers")
        }
        for physical in [false, true] {
            for local in [false, true] {
                let hidden = fixture(physical: physical)
                UserDefaults.standard.hides = true
                hidden.windowHost?.visible = false
                hidden.notice = volume // A notice already present when the preference changes.
                hidden.syncHiddenHoverMonitoring()
                for _ in 0..<100 { hidden.syncHiddenHoverMonitoring() }
                suite.expect(NSEvent.global.count == 1 && NSEvent.local.count == 1,
                       "hidden mode keeps one pair of native movement observers")
                func move(to point: CGPoint) {
                    NSEvent.mouseLocation = point
                    let event = NSEvent()
                    if local {
                        for handler in Array(NSEvent.local.values) {
                            suite.expect(handler(event) === event, "hidden hover never consumes the original local event")
                        }
                    } else { for handler in Array(NSEvent.global.values) { handler(event) } }
                }
                let top = CGPoint(x: hidden.geometry.screen.midX, y: hidden.geometry.screen.maxY)
                move(to: top)
                DispatchQueue.main.advance(0.20)
                suite.expect(hidden.openings == 0, "a hidden island honors the saved activation delay")
                move(to: CGPoint(x: hidden.geometry.screen.minX, y: hidden.geometry.screen.minY))
                DispatchQueue.main.advance(0.20)
                suite.expect(hidden.openings == 0, "leaving the invisible region cancels pending activation")
                move(to: top)
                DispatchQueue.main.advance(0.26)
                suite.expect(hidden.openings == 1 && hidden.openedByHover,
                       "local and global movement reveal either display without a visible window or menu measurement")
                hidden.windowHost?.visible = true
                hidden.syncHiddenHoverMonitoring()
                suite.expect(NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                       "revealing hands hover back to native window tracking")
                leave(hidden)
                DispatchQueue.main.advance(0.20)
                suite.expect(hidden.closures == 1 && hidden.hiddenUntilHover,
                       "leaving returns the revealed island to its hidden state")
                hidden.syncHiddenHoverMonitoring()
                hidden.running = false
                hidden.syncHiddenHoverMonitoring()
                suite.expect(NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                       "stopping releases both hidden hover observers")
            }
        }
        for expands in [false, true] {
            let hidden = fixture()
            UserDefaults.standard.hides = true
            UserDefaults.standard.expands = expands
            hidden.windowHost?.visible = false
            hidden.windowHost?.isConcealedForMissionControl = true
            hidden.hover(true)
            suite.expect(!hidden.inside && hidden.hoverWork == nil,
                         "Mission Control cannot start a hidden island's hover deadline")
            hidden.windowHost?.isConcealedForMissionControl = false
            hidden.hover(true)
            suite.expect(hidden.inside && hidden.hoverWork != nil,
                         "leaving Mission Control allows a fresh hidden hover deadline")
            hidden.windowHost?.isConcealedForMissionControl = true
            DispatchQueue.main.advance(0.26)
            suite.expect(hidden.openings == 0 && !hidden.peeking && hidden.windowHost?.revealChecks == 1,
                         "Mission Control starting during the hover delay blocks expansion and preview")

            let visible = fixture()
            UserDefaults.standard.expands = expands
            visible.hover(true)
            suite.expect(visible.inside && visible.hoverWork != nil,
                         "a visible island has a pending hover deadline before Mission Control")
            visible.windowHost?.isConcealedForMissionControl = true
            DispatchQueue.main.advance(0.26)
            suite.expect(visible.openings == 0 && !visible.peeking && visible.windowHost?.revealChecks == 1,
                         "Mission Control blocks a pending visible hover without a mouse-exit event")
            visible.windowHost?.isConcealedForMissionControl = false
            visible.missionControlDidRestore()
            suite.expect(visible.hoverWork != nil,
                         "restoring Mission Control restarts a hover deadline when the pointer stayed over the island")
            DispatchQueue.main.advance(0.26)
            suite.expect(expands ? visible.openings == 1 : visible.peeking,
                         "the restored hover opens the island after its normal delay")
        }
        let capturePreview = fixture()
        capturePreview.expanded = true
        capturePreview.updateBounds()
        var previewHovered: Bool?
        capturePreview.captureHover = { previewHovered = $0 }
        capturePreview.windowHost?.isConcealedForMissionControl = true
        capturePreview.windowHost?.isConcealedForMissionControl = false
        capturePreview.missionControlDidRestore()
        suite.expect(previewHovered == true,
                     "restoring with the pointer over a capture preview keeps its auto-dismiss paused")

        let departed = fixture()
        departed.hover(true)
        DispatchQueue.main.advance(0.26)
        suite.expect(departed.expanded && departed.openedByHover,
                     "the island is open from hover before Mission Control")
        departed.windowHost?.isConcealedForMissionControl = true
        NSEvent.mouseLocation = CGPoint(x: departed.geometry.screen.minX, y: departed.geometry.screen.minY)
        departed.windowHost?.isConcealedForMissionControl = false
        departed.missionControlDidRestore()
        suite.expect(!departed.inside && departed.hoverWork != nil,
                     "restoration notices that the pointer left while Mission Control owned input")
        DispatchQueue.main.advance(0.19)
        suite.expect(departed.closures == 1,
                     "the hover-open island closes after its normal pointer exit delay")

        // AppKit's last exit can come while the pointer is still in the margin
        // around the floating controls. Leaving from there over transparent
        // pixels or out of the window reports nothing more to the island.
        func openWithPointerInMargin() -> Service {
            let service = fixture()
            service.hover(true)
            DispatchQueue.main.advance(0.26)
            let island = service.windowHost!.rect
            service.windowHost?.controls = [CGRect(x: island.midX - 38, y: island.minY - 72, width: 76, height: 88)]
            NSEvent.mouseLocation = CGPoint(x: island.midX, y: island.minY - 60)
            service.hover(false)
            return service
        }
        func follow(to point: CGPoint, local: Bool = false) {
            NSEvent.mouseLocation = point
            let event = NSEvent()
            if local {
                for handler in Array(NSEvent.local.values) {
                    suite.expect(handler(event) === event, "following the pointer never consumes its local event")
                }
            } else { for handler in Array(NSEvent.global.values) { handler(event) } }
        }
        let margin = openWithPointerInMargin()
        let island = margin.windowHost!.rect
        suite.expect(margin.expanded && margin.inside && margin.hoverWork == nil
                     && NSEvent.global.count == 1 && NSEvent.local.count == 1,
                     "an exit reported in the controls' margin keeps the island open and follows the pointer")
        follow(to: CGPoint(x: island.midX + 20, y: island.minY - 30), local: true)
        DispatchQueue.main.advance(0.5)
        suite.expect(margin.expanded && margin.closures == 0, "slow travel through the margin keeps the island open")
        follow(to: CGPoint(x: island.midX, y: island.minY - 400))
        DispatchQueue.main.advance(0.10)
        follow(to: CGPoint(x: island.midX - 20, y: island.minY - 50))
        DispatchQueue.main.advance(0.20)
        suite.expect(margin.expanded && margin.closures == 0,
                     "slipping back into the margin unreported cancels the pending close")
        follow(to: CGPoint(x: island.midX, y: island.minY - 400))
        DispatchQueue.main.advance(0.19)
        suite.expect(margin.closures == 1, "leaving from the margin with no further report still closes the island")
        follow(to: CGPoint(x: island.midX, y: island.minY - 420))
        suite.expect(NSEvent.global.isEmpty && NSEvent.local.isEmpty, "the closed island stops following the pointer")

        let reported = openWithPointerInMargin()
        reported.hover(true)
        suite.expect(NSEvent.global.isEmpty && NSEvent.local.isEmpty && reported.expanded,
                     "an entry AppKit reports hands hover back to its tracking")
        let stopped = openWithPointerInMargin()
        stopped.running = false
        follow(to: CGPoint(x: island.midX, y: island.minY - 400))
        suite.expect(NSEvent.global.isEmpty && NSEvent.local.isEmpty && stopped.closures == 0,
                     "stopping the island releases the pointer observers")
        // Pinning, a drag from the shelf, or a menu or dialog keeps the island
        // and ends the watch. A menu that closes with the pointer still in the
        // margin starts it again.
        for protect: (Service) -> Void in [{ $0.pinned = true }, { $0.heldDrag = true }, { $0.keepsWorkingSurface = true }] {
            let held = openWithPointerInMargin()
            protect(held)
            follow(to: CGPoint(x: island.midX, y: island.minY - 400))
            DispatchQueue.main.advance(1)
            suite.expect(held.expanded && held.closures == 0 && NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                         "pinning, a shelf drag, a menu or a dialog keeps the island and stops following the pointer")
        }
        let menu = openWithPointerInMargin()
        menu.keepsWorkingSurface = true
        follow(to: CGPoint(x: island.midX + 20, y: island.minY - 30))
        menu.keepsWorkingSurface = false
        menu.hover(false)
        suite.expect(NSEvent.global.count == 1 && NSEvent.local.count == 1,
                     "a menu that closes with the pointer in the margin follows the pointer again")
        follow(to: CGPoint(x: island.midX, y: island.minY - 400))
        DispatchQueue.main.advance(0.19)
        follow(to: CGPoint(x: island.midX, y: island.minY - 420))
        suite.expect(menu.closures == 1 && NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                     "leaving after the menu closes the island and releases the pointer observers")
        let clickOpened = fixture()
        clickOpened.open(takeFocus: true)
        clickOpened.windowHost?.controls = [CGRect(x: island.midX - 38, y: island.minY - 72, width: 76, height: 88)]
        NSEvent.mouseLocation = CGPoint(x: island.midX, y: island.minY - 60)
        clickOpened.hover(false)
        suite.expect(NSEvent.global.count == 1 && NSEvent.local.count == 1,
                     "a page opened by a click follows the pointer once the pointer leaves it")
        // Passing quickly over the closed island to a display above: the last
        // exit arrives while the pointer still touches the island's top edge.
        do {
            let passed = fixture()
            UserDefaults.standard.enabled = false
            let top = passed.windowHost!.rect
            NSEvent.mouseLocation = CGPoint(x: top.midX, y: top.maxY - 1)
            passed.hover(true)
            passed.hover(false)
            suite.expect(passed.hoverEmphasized && NSEvent.global.count == 1 && NSEvent.local.count == 1,
                         "an exit reported at the top edge keeps the emphasis and follows the pointer")
            follow(to: CGPoint(x: top.midX, y: top.maxY + 300))
            suite.expect(!passed.hoverEmphasized && !passed.inside,
                         "the first move on the display above clears the closed island's hover emphasis")
            suite.expect(NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                         "the closed island stops following the pointer once the emphasis is gone")
            // Fast enough, AppKit reports no exit at all after the entry.
            let silent = fixture()
            UserDefaults.standard.enabled = false
            NSEvent.mouseLocation = CGPoint(x: top.midX, y: top.maxY - 1)
            silent.hover(true)
            suite.expect(silent.hoverEmphasized && NSEvent.global.count == 1 && NSEvent.local.count == 1,
                         "the closed island follows the pointer while its hover emphasis shows")
            follow(to: CGPoint(x: top.midX + 10, y: top.maxY - 2))
            suite.expect(silent.hoverEmphasized, "moving over the island keeps its hover emphasis")
            follow(to: CGPoint(x: top.midX, y: top.maxY + 300))
            suite.expect(!silent.hoverEmphasized && NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                         "an unreported exit to the display above still clears the emphasis and its observers")
            // A mirrored notification the pointer holds open in place leaves
            // the island emphasized under a resting pointer, so following goes
            // on past the deadline. The island's own banners do not hold the
            // opening back; the page opens over them.
            let interrupted = fixture()
            UserDefaults.standard.expands = false
            NSEvent.mouseLocation = CGPoint(x: top.midX, y: top.maxY - 1)
            interrupted.hover(true)
            interrupted.notice = message
            DispatchQueue.main.advance(1)
            interrupted.notice = nil
            suite.expect(!interrupted.peeking && interrupted.hoverWork == nil && interrupted.hoverEmphasized
                         && NSEvent.global.count == 1 && NSEvent.local.count == 1,
                         "the preview of a notification the pointer holds keeps following the emphasized island")
            follow(to: CGPoint(x: top.midX, y: top.maxY + 300))
            suite.expect(!interrupted.hoverEmphasized && !interrupted.inside
                         && NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                         "an unreported exit after the notice still clears the emphasis and its observers")
            // A second activity that starts during a hover opening shows the
            // picker instead, which still needs the pointer followed out.
            let joined = fixture()
            joined.compactActivity = .agents
            joined.compactActivities = [.agents]
            NSEvent.mouseLocation = CGPoint(x: top.midX, y: top.maxY - 1)
            joined.hover(true)
            joined.compactActivities = [.agents, .music]
            DispatchQueue.main.advance(1)
            suite.expect(joined.openings == 1 && !joined.showsCompactActivityPicker,
                         "a hover that gains a second activity goes on to the island, and offers no chooser")
            follow(to: CGPoint(x: top.midX, y: top.maxY + 300))
            suite.expect(!joined.showsCompactActivityPicker && NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                         "an unreported exit to the display above still releases the hover's observers")
        }
        // A full opening has no hover emphasis, but still needs an uninterrupted
        // stay. Leaving without a tracking exit must discard the old deadline.
        for physical in [false, true] {
            for reduced in [false, true] {
                for local in [false, true] {
                    let returning = fixture(physical: physical)
                    UserDefaults.standard.delay = 0.6
                    NSWorkspace.shared.accessibilityDisplayShouldReduceMotion = reduced
                    let top = returning.windowHost!.rect
                    let entry = CGPoint(x: top.midX, y: top.maxY - 1)
                    let resting = returning.surfaceSize
                    NSEvent.mouseLocation = entry
                    returning.hover(true)
                    let first = returning.hoverWork
                    suite.expect(!returning.hoverEmphasized && returning.surfaceSize == resting
                                 && NSEvent.global.count == 1 && NSEvent.local.count == 1,
                                 "hover opening follows the pointer without emphasizing the island, including Reduce Motion")
                    DispatchQueue.main.advance(0.4)
                    follow(to: CGPoint(x: top.midX, y: top.maxY + 300), local: local)
                    suite.expect(!returning.inside && first?.isCancelled == true && returning.hoverWork == nil,
                                 "a move to the display above cancels the opening even without an AppKit tracking exit")
                    suite.expect(NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                                 "leaving a pending hover opening releases both pointer observers")
                    DispatchQueue.main.advance(0.05)
                    NSEvent.mouseLocation = entry
                    returning.hover(true)
                    suite.expect(returning.hoverWork != nil && returning.hoverWork !== first,
                                 "returning after an unreported exit starts a fresh hover deadline")
                    DispatchQueue.main.advance(0.16)
                    suite.expect(returning.openings == 0 && returning.surfaceSize == resting,
                                 "the original opening deadline cannot open an island the pointer left and reentered")
                    DispatchQueue.main.advance(0.43)
                    suite.expect(returning.openings == 0,
                                 "reentry waits for the full configured delay")
                    DispatchQueue.main.advance(0.02)
                    suite.expect(returning.openings == 1 && returning.openedByHover
                                 && NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                                 "the fresh hover opens once and releases the pending opening's pointer observers")
                    returning.collapse()
                    returning.hover(true)
                    suite.expect(returning.hoverState.suppressed && returning.hoverWork == nil
                                 && NSEvent.global.count == 1 && NSEvent.local.count == 1,
                                 "an explicit close under the pointer follows its departure without reopening")
                    follow(to: CGPoint(x: top.midX, y: top.maxY + 300), local: local)
                    suite.expect(!returning.hoverState.suppressed && NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                                 "an unreported departure rearms hover after an explicit close and releases its observers")
                    NSEvent.mouseLocation = entry
                    returning.hover(true)
                    DispatchQueue.main.advance(0.59)
                    suite.expect(returning.openings == 1, "reopening after an explicit close waits for the full hover delay")
                    DispatchQueue.main.advance(0.02)
                    suite.expect(returning.openings == 2 && NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                                 "the first return after an explicit close opens normally even without a tracking exit")
                }
            }
        }
        // A timed capture still attached to the closed island would hear each
        // followed move as the pointer leaving and restart its dismissal.
        do {
            let attached = fixture()
            UserDefaults.standard.enabled = false
            var previewHovered: Bool?
            attached.captureHover = { previewHovered = $0 }
            let top = attached.windowHost!.rect
            NSEvent.mouseLocation = CGPoint(x: top.midX, y: top.maxY - 1)
            attached.hover(true)
            suite.expect(attached.hoverEmphasized && previewHovered == true
                            && NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                         "the closed island holding a capture keeps it paused and does not follow the pointer")
        }
        // A capture preview drawn by a copy's window is that copy's to hear. The
        // island's own strip, under a pointer that has travelled to another
        // display, says nothing to a preview it does not draw — entering it is no
        // pause for a dismissal on another display, and leaving is no dismissal.
        do {
            let handed = fixture()
            UserDefaults.standard.enabled = false
            var previewHovered: [Bool] = []
            handed.captureHover = { previewHovered.append($0) }
            handed.capturePreviewOnCopy = true
            let top = handed.windowHost!.rect
            NSEvent.mouseLocation = CGPoint(x: top.midX, y: top.maxY - 1)
            handed.hover(true)
            suite.expect(handed.inside, "precondition: the pointer is on the island's own strip")
            handed.hover(false)
            suite.expect(previewHovered.isEmpty,
                         "the island's own pointer, entering and leaving, says nothing to a preview a copy draws")
        }
        // Hidden until hover, the island follows every move on screen to see
        // the pointer arrive. A timed capture still attached to it would hear
        // each one as an entry and never dismiss while the island stays hidden.
        for local in [false, true] {
            let hidden = fixture()
            UserDefaults.standard.hides = true
            hidden.windowHost?.visible = false
            var heard: [Bool] = []
            hidden.captureHover = { heard.append($0) }
            hidden.syncHiddenHoverMonitoring()
            let top = CGPoint(x: hidden.geometry.screen.midX, y: hidden.geometry.screen.maxY)
            let away = CGPoint(x: hidden.geometry.screen.midX, y: hidden.geometry.screen.midY)
            follow(to: away, local: local)
            follow(to: CGPoint(x: away.x + 40, y: away.y - 40), local: local)
            suite.expect(heard.isEmpty, "moves away from the hidden island never tell its timed capture the pointer entered")
            follow(to: top, local: local)
            follow(to: CGPoint(x: top.x + 4, y: top.y), local: local)
            suite.expect(heard == [true], "the pointer reaching the hidden island's place pauses its timed capture once")
            follow(to: away, local: local)
            suite.expect(heard == [true, false],
                         "the pointer leaving the hidden island's place lets its timed capture dismiss again")
        }
        // Closed under the pointer, the island hides with its capture paused,
        // and the pointer moving on from its place lets the capture go.
        do {
            let closed = fixture()
            UserDefaults.standard.hides = true
            var heard: [Bool] = []
            closed.captureHover = { heard.append($0) }
            closed.open(takeFocus: true)
            closed.hover(true)
            closed.collapse()
            closed.windowHost?.visible = false
            closed.syncHiddenHoverMonitoring()
            follow(to: CGPoint(x: closed.geometry.screen.midX, y: closed.geometry.screen.midY))
            suite.expect(heard == [true, false],
                         "a capture paused over the open island resumes once it hides and the pointer moves away")
        }
        // Set to show activity, a hidden island beside a simulated cutout
        // draws one only with room from the menus. With none it stays out of
        // sight, so it keeps following the pointer to open where it waits.
        for silhouette in [NotchSilhouette.notch, .capsule] {
            for room in [64, nil] as [CGFloat?] {
                let waiting = fixture()
                UserDefaults.standard.hides = true
                waiting.hiddenShowsActivity = true
                waiting.geometry = NotchGeometry(screen: waiting.geometry.screen, safeAreaTop: 0, cameraWidth: 0,
                                                 menuBarHeight: 22, compactSideRoom: room, silhouette: silhouette)
                waiting.compactActivity = .timer
                waiting.compactActivities = [.timer]
                waiting.windowHost?.visible = room != nil
                waiting.updateBounds()
                waiting.syncHiddenHoverMonitoring()
                guard room == nil else {
                    suite.expect(!waiting.hiddenUntilHover && NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                                 "with room beside a simulated cutout, a hidden island set to show activity shows it")
                    continue
                }
                suite.expect(waiting.hiddenUntilHover && NSEvent.global.count == 1 && NSEvent.local.count == 1,
                             "with no room beside a simulated cutout, a hidden island set to show activity waits out of sight")
                let place = waiting.geometry.frame(for: waiting.geometry.collapsed)
                follow(to: CGPoint(x: place.midX, y: place.minY - 200))
                follow(to: CGPoint(x: place.midX, y: place.maxY - 1))
                DispatchQueue.main.advance(0.26)
                suite.expect(waiting.openings == 1 && waiting.openedByHover,
                             "with no room beside a simulated cutout, a hidden island set to show activity still opens under the pointer")
            }
        }
        // Opening or peeking on hover ends the closed island's follow at once,
        // so the next move cannot tell a page or preview the pointer left.
        for expands in [true, false] {
            let opening = fixture()
            UserDefaults.standard.expands = expands
            let top = opening.windowHost!.rect
            NSEvent.mouseLocation = CGPoint(x: top.midX, y: top.maxY - 1)
            opening.hover(true)
            suite.expect(opening.hoverEmphasized == !expands && NSEvent.global.count == 1 && NSEvent.local.count == 1,
                         "both hover modes follow the pointer before revealing content, while only the preview emphasizes it")
            DispatchQueue.main.advance(0.26)
            suite.expect((expands ? opening.openings == 1 : opening.peeking)
                            && NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                         "opening or peeking on hover drops the closed island's pointer observers")
        }
        for disable: (Service) -> Void in [
            { $0.suspended = true }, { $0.windowHost = nil },
            { _ in UserDefaults.standard.hides = false }, { _ in UserDefaults.standard.enabled = false }
        ] {
            let hidden = fixture()
            UserDefaults.standard.hides = true
            hidden.syncHiddenHoverMonitoring()
            disable(hidden)
            hidden.syncHiddenHoverMonitoring()
            suite.expect(NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                   "suspension, missing display and preference changes release hidden hover observers")
        }
        let passing = fixture()
        passing.hover(true)
        DispatchQueue.main.advance(0.20)
        leave(passing)
        DispatchQueue.main.advance(1)
        suite.expect(passing.openings == 0, "leaving before the opening deadline cancels expansion")

        let reentering = fixture()
        reentering.hover(true)
        DispatchQueue.main.advance(0.20)
        leave(reentering)
        DispatchQueue.main.advance(0.02)
        NSEvent.mouseLocation = CGPoint(x: reentering.geometry.screen.midX, y: reentering.geometry.screen.maxY)
        reentering.hover(true)
        DispatchQueue.main.advance(0.20)
        suite.expect(reentering.openings == 0, "separate short passes cannot accumulate time toward opening")
        DispatchQueue.main.advance(0.06)
        suite.expect(reentering.openings == 1, "reentering requires a fresh uninterrupted activation delay")

        for delay in [0.10, 0.25, 0.65, 1.0] {
            for expands in [false, true] {
                let custom = fixture()
                UserDefaults.standard.delay = delay
                UserDefaults.standard.expands = expands
                custom.hover(true)
                DispatchQueue.main.advance(delay - 0.01)
                suite.expect(custom.openings == 0 && !custom.peeking, "hover waits for the full configured delay in both opening modes")
                DispatchQueue.main.advance(0.02)
                suite.expect(expands ? custom.openings == 1 : custom.peeking,
                       "both expansion and preview honor the selected activation time")
            }
        }

        let adjusted = fixture()
        adjusted.hover(true)
        leave(adjusted)
        UserDefaults.standard.delay = 0.65
        NSEvent.mouseLocation = CGPoint(x: adjusted.geometry.screen.midX, y: adjusted.geometry.screen.maxY)
        adjusted.hover(true)
        DispatchQueue.main.advance(0.30)
        suite.expect(adjusted.openings == 0, "a changed activation time applies on the next entry without restarting")
        DispatchQueue.main.advance(0.36)
        suite.expect(adjusted.openings == 1, "the updated activation time completes normally")

        for physical in [false, true] {
            for hides in [false, true] {
                for delay in [0.10, 0.18, 0.65, 1.5, 2.0] {
                    let custom = fixture(physical: physical)
                    UserDefaults.standard.hides = hides
                    UserDefaults.standard.closeDelay = delay
                    custom.hover(true)
                    DispatchQueue.main.advance(0.26)
                    leave(custom)
                    let closing = custom.hoverWork
                    DispatchQueue.main.advance(delay - 0.01)
                    suite.expect(custom.closures == 0, "a hover-opened island waits for the selected closing time")
                    custom.hover(false)
                    suite.expect(custom.hoverWork === closing, "duplicate exits preserve a custom closing deadline")
                    DispatchQueue.main.advance(0.02)
                    suite.expect(custom.closures == 1 && custom.hoverWork == nil,
                                 "the selected closing time applies to visible and hidden islands on either display")
                }
            }
        }

        let changedClosing = fixture()
        changedClosing.hover(true)
        DispatchQueue.main.advance(0.26)
        UserDefaults.standard.closeDelay = 1.5
        leave(changedClosing)
        DispatchQueue.main.advance(1.0)
        suite.expect(changedClosing.closures == 0, "a changed closing time applies on the next exit without restarting")
        NSEvent.mouseLocation = CGPoint(x: changedClosing.geometry.screen.midX, y: changedClosing.geometry.screen.maxY)
        changedClosing.hover(true)
        DispatchQueue.main.advance(1.0)
        suite.expect(changedClosing.closures == 0 && changedClosing.openings == 1,
                     "returning during a custom closing delay cancels the close without reopening")

        for protect: (Service) -> Void in [
            { $0.running = false }, { $0.pinned = true }, { $0.keepsWorkingSurface = true }
        ] {
            let protected = fixture()
            UserDefaults.standard.closeDelay = 1.5
            protected.hover(true)
            DispatchQueue.main.advance(0.26)
            leave(protected)
            protect(protected)
            DispatchQueue.main.advance(1.51)
            suite.expect(protected.closures == 0 && protected.hoverWork == nil,
                         "a custom closing deadline rechecks whether the island may collapse")
        }

        let active = fixture()
        active.compactActivity = .music
        active.hover(true)
        DispatchQueue.main.advance(0.26)
        expect(active.openings == 1 && active.requestedModule == nil && active.askedWholeDashboard,
               "hover asks for the whole dashboard and names no page, over the song the island shows")
        leave(active)

        // A countdown that has ended leaves its mark and its clock on the
        // closed island. A pointer reaching in there asks for the island's
        // page - the whole dashboard - and not for the ended countdown's own
        // page, which is what the island was already showing.
        for activity in [NotchCompactActivity.timer, .downloads, .calendar, .agents, .keepAwake] {
            let strip = fixture()
            strip.compactActivity = activity
            strip.hover(true)
            DispatchQueue.main.advance(0.26)
            expect(strip.openings == 1 && strip.requestedModule == nil && strip.askedWholeDashboard,
                   "hover over a \(activity) strip opens the whole dashboard, not the activity's page")
            leave(strip)
        }

        // A countdown that has ended, a song that changed, a volume that moved:
        // the island's own news is drawn over the strip it came from, and while
        // it is on screen that strip is the only place left to reach the island
        // from. So the strip keeps the island's own answers: a pointer reaching
        // in over the banner opens the whole dashboard, as it does the moment the
        // banner is gone, and an island that a pointer closed with the pointer
        // resting on it stays closed, banner or no banner. A mirrored
        // notification is the person's own message: it is held under the pointer,
        // where a deliberate hover opens its card in place, and it leaves the
        // island's page closed.
        let completion = NotchNotice(event: .timer, title: "Timer", detail: "Time is up",
                                     symbol: "alarm.fill")
        for banner in [volume, completion] {
            for physical in [false, true] {
                // The banner is the island's own news, and the strip a click used
                // to open is off screen under it: the whole surface the banner
                // draws is the island's place, so a point out at the far wing -
                // far outside the strip at rest - asks for the page.
                let covering = fixture(physical: physical)
                covering.compactActivity = .timer
                _ = covering.show(banner)
                let place = covering.islandAreaUnderNotice ?? .zero
                let frame = covering.geometry.frame(for: covering.surfaceSize)
                expect(place == CGRect(origin: .zero, size: covering.surfaceSize),
                       "the island's own banner leaves the whole surface as the island's place, \(physical)")
                let at = CGPoint(x: frame.minX + place.maxX - 1, y: frame.maxY - 6)
                leave(covering)

                // The pointer on the strip opens the island, and a click on the
                // island's own place closes it while the pointer stays: the
                // island is suppressed, and the news arrives under that pointer.
                let resting = fixture(physical: physical)
                resting.compactActivity = .timer
                resting.compactActivities = [.timer]
                resting.hover(true)
                DispatchQueue.main.advance(0.26)
                resting.collapse()
                expect(resting.openings == 1 && resting.hoverState.suppressed && !resting.expanded,
                       "a pointer that closed the island stayed on the strip, \(physical)")
                _ = resting.show(banner)
                expect(resting.islandAreaUnderNotice != nil,
                       "the closed island under its own banner keeps a place of its own, \(physical)")
                expect(resting.geometry.contains(at, in: resting.surfaceSize, area: resting.islandAreaUnderNotice!),
                       "the far wing of the island's own banner answers the pointer, \(physical)")
                // A pointer that closed the island and never left is a dismissal
                // the island honours, banner or no banner.
                DispatchQueue.main.advance(0.26)
                expect(resting.openings == 1 && !resting.expanded,
                       "the island's own news does not reopen an island a pointer closed, \(physical)")
                // The pointer leaves and reaches in again: the strip the banner
                // covers is the island's own place, and it opens on the whole
                // dashboard, as it does the moment the banner is gone.
                leave(resting)
                NSEvent.mouseLocation = at
                resting.hover(true)
                DispatchQueue.main.advance(0.26)
                expect(resting.openings == 2 && resting.expanded && resting.askedWholeDashboard,
                       "a pointer reaching the strip a banner covers opens the whole dashboard, \(physical)")
                leave(resting)

                // A pointer reaching in after the banner is on screen.
                let reaching = fixture(physical: physical)
                reaching.compactActivity = .timer
                _ = reaching.show(banner)
                NSEvent.mouseLocation = at
                reaching.hover(true)
                DispatchQueue.main.advance(0.26)
                expect(reaching.openings == 1 && reaching.expanded && reaching.askedWholeDashboard,
                       "a pointer reaching the strip a banner covers opens the whole dashboard, \(physical)")
                leave(reaching)
            }

            // The person's own message, mirrored: it is held under the pointer,
            // which opens the card in place and leaves the island's page closed.
            let mirrored = fixture(physical: true)
            mirrored.compactActivity = .timer
            _ = mirrored.show(message)
            expect(mirrored.islandAreaUnderNotice == nil,
                   "a mirrored notification leaves the strip to the message it carries")
            NSEvent.mouseLocation = CGPoint(x: mirrored.geometry.screen.midX, y: mirrored.geometry.screen.maxY - 6)
            mirrored.hover(true)
            DispatchQueue.main.advance(2)
            expect(!mirrored.expanded && mirrored.openings == 0,
                   "a pointer resting on a mirrored notification opens no page of the island")
            leave(mirrored)
        }

        // A banner that ends leaves the island smaller under a pointer that has
        // not moved, so there is no entry for that pointer to report: the
        // pointer resting on the island is asked about again, and the island
        // opens within the hover's own delay - not seconds later, and not only
        // once the pointer has left and come back.
        for banner in [volume, completion] {
            let stationary = fixture(physical: true)
            stationary.compactActivity = .timer
            _ = stationary.show(banner)
            NSEvent.mouseLocation = CGPoint(x: stationary.geometry.screen.midX,
                                            y: stationary.geometry.screen.maxY - 6)
            // Production learns the pointer is inside from a tracking event; the
            // banner was shown under it, so it is.
            stationary.inside = true
            expect(stationary.hoverWork == nil, "a resting pointer on a banner has no opening pending")
            // The banner leaves: the island shrinks under that pointer.
            stationary.notice = nil
            stationary.rearmUnderRestingPointer()
            expect(stationary.hoverWork != nil && !stationary.expanded,
                   "the island shrinking under a resting pointer asks for the opening again")
            DispatchQueue.main.advance(0.26)
            expect(stationary.openings == 1 && stationary.expanded && stationary.askedWholeDashboard,
                   "a banner ending under a resting pointer opens the whole dashboard within the delay")
            leave(stationary)
        }

        // A preview, over a strip with wings: the music strip keeps its own
        // answer - its cover names the song, its bars play it - while every
        // other strip gives the way to a preview, which is what a preview
        // opening is for. The complete dashboard is the expand mode's own ask.
        for activity in [NotchCompactActivity.timer, .downloads, .calendar, .agents, .keepAwake] {
            let preview = fixture()
            UserDefaults.standard.expands = false
            preview.compactActivity = activity
            preview.hover(true)
            DispatchQueue.main.advance(0.26)
            expect(preview.peeking && preview.openings == 0,
                   "a preview opens over a \(activity) strip with wings, where the strip keeps no control")
            leave(preview)
        }
        let musicPreview = fixture()
        UserDefaults.standard.expands = false
        musicPreview.compactActivity = .music
        musicPreview.hover(true)
        DispatchQueue.main.advance(0.26)
        expect(!musicPreview.peeking && musicPreview.openings == 0,
               "a preview does not open over the music strip's own cover and bars")
        leave(musicPreview)
        UserDefaults.standard.expands = true

        let returning = fixture()
        returning.hover(true)
        DispatchQueue.main.advance(0.26)
        leave(returning)
        DispatchQueue.main.advance(0.10)
        NSEvent.mouseLocation = CGPoint(x: returning.geometry.screen.midX, y: returning.geometry.screen.maxY)
        returning.hover(true)
        DispatchQueue.main.advance(1)
        suite.expect(returning.openings == 1 && returning.closures == 0,
               "returning before the closing deadline cancels closing without reopening")

        let preview = fixture()
        UserDefaults.standard.expands = false
        UserDefaults.standard.closeDelay = 2.0
        preview.hover(true)
        DispatchQueue.main.advance(0.26)
        suite.expect(preview.peeking && preview.openings == 0 && preview.feedbacks == 1 && preview.hoverWork == nil,
               "preview-only mode responds promptly without expanding the panel")
        leave(preview)
        DispatchQueue.main.advance(0.13)
        suite.expect(preview.closures == 1, "a preview keeps its own closing delay when an expansion delay was saved")

        for protect: (Service) -> Void in [
            { $0.pinned = true }, { $0.heldDrag = true }, { $0.keepsWorkingSurface = true },
            { $0.captureControls = true }, { $0.hoverState.close(pointerInside: true) },
            { $0.notice = message }, { $0.dragPlaceholder = true }, { $0.suspended = true }, { $0.running = false },
            { _ in UserDefaults.standard.enabled = false }
        ] {
            let protected = fixture()
            protected.hover(true)
            protect(protected)
            DispatchQueue.main.advance(1)
            suite.expect(protected.openings == 0 && protected.hoverWork == nil,
                   "a pending hover rechecks eligibility before opening")
            follow(to: CGPoint(x: protected.geometry.screen.minX, y: protected.geometry.screen.minY))
            suite.expect(NSEvent.global.isEmpty && NSEvent.local.isEmpty,
                         "an aborted hover opening releases its pointer observers once the pointer moves away")
        }
        for protect: (Service) -> Void in [
            { $0.pinned = true }, { $0.heldDrag = true }, { $0.keepsWorkingSurface = true },
            { $0.captureControls = true }, { $0.suspended = true }, { $0.running = false }
        ] {
            let protected = fixture()
            protected.open(nil, takeFocus: false)
            leave(protected)
            protect(protected)
            DispatchQueue.main.advance(1)
            suite.expect(protected.closures == 0 && protected.hoverWork == nil,
                   "a pending departure cannot interrupt pinning, dragging, capture, a menu or suspension")
        }
        let clicked = fixture()
        clicked.open(nil, takeFocus: true)
        leave(clicked)
        DispatchQueue.main.advance(1)
        suite.expect(clicked.closures == 1,
                     "a panel opened by click collapses on pointer exit, as every expanded page does")

        let keyboard = fixture()
        keyboard.open(nil, takeFocus: false)
        leave(keyboard)
        AssistiveKeyboard.active = true
        DispatchQueue.main.advance(1)
        expect(keyboard.closures == 0, "moving to the Accessibility Keyboard preserves the working panel")

        let popover = fixture()
        popover.open(nil, takeFocus: false)
        popover.childWindowFrames = [CGRect(x: popover.geometry.screen.minX, y: popover.geometry.screen.minY,
                                            width: 240, height: 200)]
        leave(popover)
        DispatchQueue.main.advance(1)
        expect(popover.closures == 0 && popover.inside,
               "moving into a popover hanging from the island keeps a hover-opened panel")
        notificationContracts(fixture: fixture, leave: leave, expect: expect)
        trackNoticeContracts(fixture: fixture, expect: expect)
        musicStripContracts(fixture: fixture, leave: leave, expect: expect)
        musicStripClickContracts(fixture: fixture, leave: leave, expect: expect)
        musicStripCapsuleSizingContracts(fixture: fixture, leave: leave, expect: expect)
        shelfDragContracts(fixture: fixture, expect: expect)
        temporaryPresentationContracts(fixture: fixture, leave: leave, expect: expect)
        displayExpansionChecks(suite)
    }

    /// A deliberate hover goes past whatever the island is showing at the
    /// moment — a countdown that ended, a song changing, a strip at rest, two
    /// activities at once, a level's reading — and opens the island's page.
    /// The presentation it goes past is left as it was: the banner keeps its
    /// place and its own dismissal, the song a skip held stays held, and the
    /// opening decides nothing about the activity behind it, so a ringing
    /// countdown keeps ringing and a changing song keeps changing.
    private static func temporaryPresentationContracts(fixture: (Bool) -> Service, leave: (Service) -> Void,
                                                       expect: (Bool, String) -> Void) {
        let finished = NotchNotice(event: .timer, title: "Time is up", detail: "Timer", symbol: "timer")
        let changing = NotchNotice(event: .track, title: "The song after", detail: "An artist", symbol: "music.note")
        let level = NotchNotice(event: .volume, title: "Volume", detail: "50%",
                                symbol: "speaker.wave.2.fill", level: 0.5)
        for physical in [false, true] {
            for banner in [finished, changing, level] {
                let service = fixture(physical)
                service.notice = banner
                service.scheduleNoticeDismissal(after: banner.event.duration)
                service.updateBounds()
                let dismissal = service.noticeWork
                service.hover(true)
                expect(service.hoverWork != nil,
                       "a hover over the island's own \(banner.event) banner schedules the opening, \(physical)")
                DispatchQueue.main.advance(0.20)
                expect(service.openings == 0 && !service.expanded,
                       "the banner's own moment does not shorten the hover's delay")
                DispatchQueue.main.advance(0.06)
                expect(service.openings == 1 && service.expanded && service.openedByHover,
                       "the hover opens the island's page over the \(banner.event) banner")
                expect(service.notice == banner && service.noticeWork === dismissal && !service.noticeExpanded,
                       "and leaves the banner in place with the dismissal it already had")
                leave(service)
                DispatchQueue.main.advance(UserDefaults.standard.closeDelay + 0.01)
                expect(service.closures == 1 && !service.expanded,
                       "leaving collapses the page as any hover opening does")
                expect(service.notice == banner && service.noticeWork === dismissal,
                       "the banner outlives the page it opened, untouched by the hover")
            }
            for activity in [NotchCompactActivity.timer, .watch, .downloads, .agents, .calendar, .music, .keepAwake] {
                let strip = fixture(physical)
                strip.compactActivity = activity
                strip.compactActivities = [activity]
                strip.updateBounds()
                strip.hover(true)
                DispatchQueue.main.advance(0.26)
                expect(strip.openings == 1 && strip.requestedModule == nil,
                       "a hover over the \(activity) strip opens the island, naming no page, \(physical)")
                expect(strip.compactActivity == activity,
                       "the activity the strip shows is left running behind the page")
                leave(strip)
                DispatchQueue.main.advance(UserDefaults.standard.closeDelay + 0.01)
                expect(strip.closures == 1, "and the page closes as the pointer leaves")
            }
            // Two activities at once, and a banner over an activity: the page
            // holds every activity, so a hover goes straight to it.
            let paired = fixture(physical)
            paired.compactActivity = .timer
            paired.compactActivities = [.timer, .music]
            paired.notice = changing
            paired.heldMusic = NotchCompactMusicSnapshot(title: "The song before")
            paired.updateBounds()
            paired.hover(true)
            DispatchQueue.main.advance(0.26)
            expect(paired.openings == 1 && paired.expanded,
                   "a hover opens the page over two activities and a banner, \(physical)")
            expect(paired.compactActivity == .timer && paired.compactActivities == [.timer, .music]
                   && paired.heldMusic?.title == "The song before" && paired.notice == changing,
                   "and asks nothing of the activities, the song a skip held, or the banner")
        }
        // A song leaving for the next one: the hover opens the page while the
        // transition plays out, and the strip's song stays held behind it.
        let transitioning = fixture(false)
        transitioning.compactActivity = .music
        transitioning.presentedMusic = NotchCompactMusicSnapshot(title: "The song before")
        transitioning.heldMusic = NotchCompactMusicSnapshot(title: "The song before")
        transitioning.notice = changing
        transitioning.updateBounds()
        transitioning.hover(true)
        DispatchQueue.main.advance(0.26)
        expect(transitioning.openings == 1 && transitioning.notice?.event == .track
               && transitioning.heldMusic?.title == "The song before"
               && transitioning.presentedMusic?.title == "The song before"
               && transitioning.compactActivity == .music,
               "a hover through a song's transition opens the page and leaves the transition to finish")
        // A mirrored notification is the person's own message, so it is held
        // under the pointer, where the hover opens its whole card in place.
        let banner = NotchNotice(event: .systemNotification, title: "Alex", detail: "Hello", symbol: "bell.fill",
                                 notification: NotchNotificationContent(app: "Chat", title: "Alex", subtitle: "",
                                                                        body: "Hello"),
                                 notificationID: UUID())
        let message = fixture(false)
        message.notice = banner
        message.scheduleNoticeDismissal(after: banner.event.duration)
        message.updateBounds()
        message.hover(true)
        DispatchQueue.main.advance(0.26)
        expect(message.noticeExpanded && message.openings == 0,
               "a mirrored notification is opened in place, as its own expansion")
        // A pinned island, a dialog, a drag and the capture controls keep what
        // they hold against a hover; the page is not opened over them.
        for hold: (Service) -> Void in [{ $0.pinned = true }, { $0.heldDrag = true },
                                        { $0.keepsWorkingSurface = true }, { $0.captureControls = true }] {
            let held = fixture(false)
            held.notice = finished
            held.updateBounds()
            held.hover(true)
            hold(held)
            DispatchQueue.main.advance(1)
            expect(held.openings == 0 && held.notice == finished,
                   "pinning, a drag, a dialog or the capture controls keep the island against a hover over a banner")
        }
        // An island the person closed by hand under the pointer stays closed,
        // and a banner on it does not change that.
        let closed = fixture(false)
        closed.notice = finished
        closed.updateBounds()
        closed.hoverState.close(pointerInside: true)
        closed.hover(true)
        DispatchQueue.main.advance(1)
        expect(closed.openings == 0 && closed.notice == finished,
               "a hover suppressed by an explicit close stays suppressed over a banner")
    }

    /// A shelf tile dragged out of the open island closes it once the tile
    /// stays out for the close delay, so what the island covers, such as a
    /// browser's tabs, can take the drop.
    private static func shelfDragContracts(fixture: (Bool) -> Service, expect: (Bool, String) -> Void) {
        func dragging(physical: Bool = false) -> (Service, inside: CGPoint, outside: CGPoint) {
            let service = fixture(physical)
            service.open(.files, takeFocus: true)
            service.heldDrag = true
            let island = service.geometry.frame(for: service.surfaceSize)
            // Just below the open island, where a browser's tabs sit.
            return (service, CGPoint(x: island.midX, y: island.midY), CGPoint(x: island.midX, y: island.minY - 20))
        }
        func move(_ service: Service, to point: CGPoint) {
            NSEvent.mouseLocation = point
            service.shelfDragMoved(to: point)
        }
        for physical in [false, true] {
            let (service, inside, outside) = dragging(physical: physical)
            move(service, to: inside)
            DispatchQueue.main.advance(1)
            expect(service.expanded && service.closures == 0 && service.shelfDragExitWork == nil,
                   "a tile dragged within the island keeps it open")
            move(service, to: outside)
            let exit = service.shelfDragExitWork
            DispatchQueue.main.advance(0.1)
            move(service, to: outside)
            expect(exit != nil && service.shelfDragExitWork === exit && service.expanded,
                   "further moves outside keep the first deadline")
            move(service, to: inside)
            DispatchQueue.main.advance(1)
            expect(service.expanded && service.closures == 0 && service.heldDrag,
                   "a tile brought back before the close delay keeps the island open")
            move(service, to: outside)
            DispatchQueue.main.advance(0.1)
            move(service, to: inside)
            DispatchQueue.main.advance(0.05)
            move(service, to: outside)
            DispatchQueue.main.advance(0.1)
            expect(service.expanded, "leaving again starts the close delay over")
            move(service, to: inside)
            DispatchQueue.main.advance(1)
            move(service, to: outside)
            DispatchQueue.main.advance(0.17)
            expect(service.expanded, "the island waits for the close delay before stepping aside")
            DispatchQueue.main.advance(0.02)
            expect(!service.expanded && service.closures == 1 && !service.heldDrag
                   && service.shelfDragExitWork == nil,
                   "a tile that stays out closes the island on either display and lets the drag go on without it")
            move(service, to: outside)
            expect(service.shelfDragExitWork == nil, "a closed island has nothing left to close")
        }

        let slow = dragging()
        UserDefaults.standard.closeDelay = 0.6
        move(slow.0, to: slow.outside)
        DispatchQueue.main.advance(0.5)
        expect(slow.0.expanded, "a longer close delay keeps the island a little longer")
        DispatchQueue.main.advance(0.11)
        expect(!slow.0.expanded, "the island steps aside after the chosen close delay")

        // Pinning, a menu or dialog, or a popover under the pointer keeps the
        // island, as an ending drag does.
        let protections: [(Service, CGPoint) -> Void] = [
            { service, _ in service.pinned = true },
            { service, _ in service.keepsWorkingSurface = true },
            { service, outside in service.childWindowFrames = [CGRect(x: outside.x - 50, y: outside.y - 50,
                                                                     width: 100, height: 100)] },
            { service, _ in service.heldDrag = false },
        ]
        for protect in protections {
            let held = dragging()
            protect(held.0, held.outside)
            move(held.0, to: held.outside)
            DispatchQueue.main.advance(1)
            expect(held.0.expanded && held.0.closures == 0,
                   "pinning, a menu or dialog, a popover or a finished drag keeps the island open")
        }
        let ended = dragging()
        move(ended.0, to: ended.outside)
        ended.0.heldDrag = false
        DispatchQueue.main.advance(1)
        expect(ended.0.expanded && ended.0.closures == 0, "a drag that ends before the delay leaves the island alone")
    }

    /// The production capsule sizing branch must measure the same song the
    /// view shows through a nameless reading, without lending that hold to copies.
    private static func musicStripCapsuleSizingContracts(fixture: (Bool) -> Service, leave: (Service) -> Void,
                                                         expect: (Bool, String) -> Void) {
        let music = NotchMusicService.shared
        defer { music.playback = nil; music.reset() }
        let service = fixture(false)
        UserDefaults.standard.enabled = false
        service.geometry = NotchGeometry(screen: service.geometry.screen, safeAreaTop: 0, cameraWidth: 0,
                                          menuBarHeight: 24, compactSideRoom: 500, silhouette: .capsule)
        service.compactActivity = .music
        service.updateBounds()
        let title = "A considerably longer song title whose name must keep its width"
        let context = NotchPlaybackContext(pid: 42, revision: UUID())
        func reading(_ title: String?, pid: Int32 = 42, context: NotchPlaybackContext?, playing: Bool = false) -> NotchPlayback {
            NotchPlayback(track: RadialNowPlayingSnapshot(title: title, artist: title == nil ? nil : "Artist", album: nil,
                                                          artworkData: nil, appBundleIdentifier: "org.example.player", appPID: pid),
                          isPlaying: playing, elapsed: 0, duration: 200, rate: playing ? 1 : 0, sampledAt: Date(),
                          canSeek: false, commandContext: context, canSendCommandsDirectly: true)
        }
        func size(_ title: String?, geometry: NotchGeometry? = nil) -> CGSize {
            NotchCapsuleLayout.musicSurface(title: title, geometry: geometry ?? service.geometry)
        }
        func holdSong() {
            music.playback = reading(title, context: context, playing: true)
            service.presentedMusic = NotchCompactMusicSnapshot(title: title)
            service.hoverMusicStrip(.bars, entered: true)
            service.activateMusicStrip()
        }
        music.playback = reading(title, context: context, playing: true)
        service.hover(true)
        service.hoverMusicStrip(.cover, entered: true)
        DispatchQueue.main.advance(NotchMusicStripLayout.namingDelay + 0.01)
        let before = service.capsuleStripSize(for: .music, companion: nil)
        expect(service.musicStripNamesSong && before == size(title),
               "a named capsule measures its live song before a pause")
        holdSong()
        music.playback = reading(title, context: context)
        service.endMusicStripSong(music.playback)
        expect(service.musicStripHeldSong == context && service.musicStripStandIn(for: music.playback) == nil
               && service.capsuleStripSize(for: .music, companion: nil) == before,
               "the paused song's named reading needs no stand-in and keeps the capsule's width")

        music.playback = reading(nil, context: nil)
        service.endMusicStripSong(music.playback)
        let shown = service.musicStripStandIn(for: music.playback)
        expect(shown?.playback.track.title == title
               && service.capsuleStripSize(for: .music, companion: nil) == size(shown?.playback.track.title)
               && service.capsuleStripSize(for: .music, companion: nil) == before,
               "a nameless reading keeps the held title's width, so the capsule's ends stay under the pointer")

        let copy = NotchGeometry(screen: service.geometry.screen, safeAreaTop: 0, cameraWidth: 0,
                                 menuBarHeight: 20, compactSideRoom: 200, silhouette: .capsule)
        let fallback = FeatureStrings.radialMenu(L10n.shared.language).mediaNowPlaying
        expect(service.capsuleStripSize(for: .music, companion: nil, geometry: copy) == size(nil, geometry: copy),
               "another display's capsule ignores the pointer's request to name the song")
        service.capsuleMusicTitleShown = true
        expect(service.capsuleStripSize(for: .music, companion: nil, geometry: copy) == size(fallback, geometry: copy),
               "a copy naming a new reading uses its own geometry and live title, never the pointer's held song")
        service.heldMusic = NotchCompactMusicSnapshot(title: "Previous song")
        expect(service.capsuleStripSize(for: .music, companion: nil) == size("Previous song")
               && service.capsuleStripSize(for: .music, companion: nil, geometry: copy) == size("Previous song", geometry: copy),
               "a song held for its notice takes precedence on both the island and its copies")
        service.heldMusic = nil
        service.capsuleMusicTitleShown = false

        music.playback = reading("Next", context: NotchPlaybackContext(pid: 42, revision: UUID()))
        service.endMusicStripSong(music.playback)
        expect(service.musicStripHeldSong == nil && service.musicStripStandIn(for: music.playback) == nil
               && service.capsuleStripSize(for: .music, companion: nil) == size("Next"),
               "the next named song replaces the hold and supplies the capsule's width")
        holdSong()
        music.playback = reading(nil, pid: 43, context: nil)
        service.endMusicStripSong(music.playback)
        expect(service.musicStripHeldSong == nil && service.musicStripStandIn(for: music.playback) == nil
               && service.capsuleStripSize(for: .music, companion: nil) == size(fallback),
               "another player's nameless reading never borrows the previous player's title or width")
        holdSong()
        music.playback = reading(nil, context: nil)
        service.endMusicStripSong(music.playback)
        leave(service)
        expect(service.musicStripHeldSong == nil && service.musicStripStandIn(for: music.playback) == nil
               && !service.musicStripNamesSong && service.capsuleStripSize(for: .music, companion: nil) == size(nil),
               "leaving the island releases the held song and the width requested by hover")
    }

    /// A click on the bars while they show the button plays or pauses the
    /// song in place. Anywhere else, or for a player that cannot take the
    /// command, the strip opens the island as before.
    private static func musicStripClickContracts(fixture: (Bool) -> Service, leave: (Service) -> Void,
                                                 expect: (Bool, String) -> Void) {
        let context = NotchPlaybackContext(pid: 42, revision: UUID())
        func song(playing: Bool = true, direct: Bool = true) -> NotchPlayback {
            NotchPlayback(track: RadialNowPlayingSnapshot(title: "Song", artist: "Artist", album: nil, artworkData: nil,
                                                          appBundleIdentifier: "org.example.player", appPID: 42),
                          isPlaying: playing, elapsed: 0, duration: 200, rate: playing ? 1 : 0, sampledAt: Date(),
                          canSeek: false, commandContext: context, canSendCommandsDirectly: direct)
        }
        let music = NotchMusicService.shared
        defer { music.playback = nil; music.reset() }
        func strip(_ playback: NotchPlayback = song()) -> Service {
            let service = fixture(true)
            UserDefaults.standard.enabled = false
            service.compactActivity = .music
            service.updateBounds()
            music.reset()
            music.playback = playback
            service.hover(true)
            return service
        }
        let cover = strip()
        cover.hoverMusicStrip(.cover, entered: true)
        cover.activateMusicStrip()
        expect(cover.openedActivities == [.music] && music.sent.isEmpty && !cover.musicStripShowsControl,
               "a click on the cover still opens the island on the song")

        let bars = strip()
        bars.hoverMusicStrip(.bars, entered: true)
        expect(bars.musicStripShowsControl, "resting on the bars shows the button for a player that takes commands")
        bars.activateMusicStrip()
        expect(bars.openedActivities.isEmpty && music.sent == [context] && bars.musicStripRequest == false
               && bars.musicStripHeldSong == context,
               "a click on the button pauses in place, shows the paused word at once, and keeps the song while the pointer stays")
        bars.activateMusicStrip()
        expect(music.sent == [context, context] && bars.musicStripRequest == true && bars.musicStripHeldSong == context,
               "a second click before the player answers asks for the state after the first, and the song stays meanwhile")
        DispatchQueue.main.advance(1.6)
        expect(bars.musicStripRequest == nil, "a player that never answers gets its own word back after a moment")
        bars.activateMusicStrip()
        let syncsBeforeLeaving = bars.menuSpaceSyncs
        leave(bars)
        expect(bars.musicStripHeldSong == nil && bars.musicStripPointer == nil && !bars.musicStripShowsControl,
               "leaving the island lets a song paused from the button go, as any paused song does")
        expect(bars.menuSpaceSyncs > syncsBeforeLeaving, "and the menus' room follows the strip that goes with it")

        // A player can drop the song's name for a moment and give it back as a new recording.
        func reading(_ title: String?, pid: Int32 = 42, context: NotchPlaybackContext?) -> NotchPlayback {
            NotchPlayback(track: RadialNowPlayingSnapshot(title: title, artist: title == nil ? nil : "Artist", album: nil,
                                                          artworkData: nil, appBundleIdentifier: "org.example.player",
                                                          appPID: pid),
                          isPlaying: false, elapsed: 0, duration: 200, rate: 0, sampledAt: Date(), canSeek: false,
                          commandContext: context)
        }
        let blanking = strip()
        blanking.presentedMusic = NotchCompactMusicSnapshot(title: "Song")
        blanking.hoverMusicStrip(.bars, entered: true)
        blanking.activateMusicStrip()
        let refreshesBefore = blanking.refreshes
        expect(blanking.musicStripStandIn(for: music.playback) == nil, "a reading with its name needs no stand-in")
        music.playback = reading(nil, context: nil)
        blanking.endMusicStripSong(music.playback)
        expect(blanking.musicStripHeldSong == context && blanking.refreshes == refreshesBefore,
               "a reading from the held song's player without its name keeps the song held")
        expect(blanking.musicStripStandIn(for: music.playback) == NotchCompactMusicSnapshot(title: "Song"),
               "and the strip keeps showing the held song whole meanwhile")
        expect(blanking.musicStripStandIn(for: reading(nil, pid: 43, context: nil)) == nil,
               "another player's reading without a name gets no stand-in")
        music.playback = song()
        expect(!NotchPlayback.sameRecording(reading(nil, context: nil), reading(nil, pid: 43, context: nil))
               && NotchPlayback.sameRecording(reading(nil, context: nil), reading(nil, context: nil))
               && !NotchPlayback.sameRecording(song(), reading(nil, context: nil)),
               "readings without a name are told apart by their player, so another player's reaches the hold")
        let returned = NotchPlaybackContext(pid: 42, revision: UUID())
        blanking.endMusicStripSong(reading("Song", context: returned))
        expect(blanking.musicStripHeldSong == returned, "the same song back as a new recording keeps its hold")
        blanking.endMusicStripSong(reading("Other", context: NotchPlaybackContext(pid: 42, revision: UUID())))
        expect(blanking.musicStripHeldSong == nil && blanking.refreshes == refreshesBefore + 1,
               "another song from the same player ends the hold")
        let replaced = strip()
        replaced.hoverMusicStrip(.bars, entered: true)
        replaced.activateMusicStrip()
        replaced.endMusicStripSong(reading(nil, pid: 43, context: nil))
        expect(replaced.musicStripHeldSong == nil, "another player's reading without a name ends it too")

        let slow = strip(song(direct: false))
        slow.hoverMusicStrip(.bars, entered: true)
        slow.activateMusicStrip()
        expect(music.sent == [context] && slow.musicStripRequest == nil && slow.musicStripHeldSong == context,
               "a player reached another way pauses too, but waits for its own word")
        music.performs = false
        music.commandPending = true
        expect(slow.musicStripShowsControl, "a command still on its way keeps the button")
        music.accepts = false
        slow.activateMusicStrip()
        expect(slow.openedActivities.isEmpty, "and a click meanwhile never opens the island instead")
        expect(slow.toggleMusicStripSong(), "VoiceOver's play or pause waits for it too, rather than opening the page")

        // Between songs the player takes no command, though it still looks able to.
        let gap = strip()
        music.accepts = false
        gap.hoverMusicStrip(.bars, entered: true)
        expect(gap.musicStripShowsControl && !gap.toggleMusicStripSong() && gap.musicStripHeldSong == nil
               && gap.musicStripRequest == nil,
               "a command the player refuses holds no song and asks for nothing, so VoiceOver opens the page instead")
        gap.activateMusicStrip()
        expect(gap.openedActivities.isEmpty && gap.musicStripHeldSong == nil, "and a click on the button stays a no-op")

        let refused = strip()
        music.performs = false
        refused.hoverMusicStrip(.bars, entered: true)
        refused.activateMusicStrip()
        expect(!refused.musicStripShowsControl && refused.openedActivities == [.music] && music.sent.isEmpty,
               "a player that cannot take the command keeps its bars, and a click opens its page")

        let skipping = strip()
        skipping.heldMusic = NotchCompactMusicSnapshot(title: "Old")
        skipping.hoverMusicStrip(.bars, entered: true)
        expect(!skipping.musicStripShowsControl && !skipping.toggleMusicStripSong() && music.sent.isEmpty,
               "the song a skip left on the strip has no button, so a click never reaches the next song")

        let stillBars = strip()
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion = true
        stillBars.hover(true)
        stillBars.hoverMusicStrip(.bars, entered: true)
        let followedBefore = !NSEvent.global.isEmpty
        stillBars.activateMusicStrip()
        expect(!followedBefore && stillBars.musicStripHeldSong == context && !NSEvent.global.isEmpty,
               "with Reduce Motion, a song paused from the button keeps the pointer followed until it leaves")
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion = false

        let away = strip()
        away.inside = false
        expect(away.toggleMusicStripSong() && away.musicStripHeldSong == nil && music.sent == [context],
               "playing or pausing with no pointer on the island, as VoiceOver does, lets a paused song go")

        let empty = strip()
        music.playback = nil
        expect(!empty.toggleMusicStripSong() && music.sent.isEmpty, "nothing playing leaves nothing to toggle")
    }

    /// The closed music strip names its song for a pointer resting on its
    /// cover and keeps it named while the pointer stays on the island. It
    /// answers the pointer only where hovering never opens the island.
    private static func musicStripContracts(fixture: (Bool) -> Service, leave: (Service) -> Void,
                                            expect: (Bool, String) -> Void) {
        func strip(_ physical: Bool, capsule: Bool = false) -> Service {
            let service = fixture(physical)
            if capsule {
                service.geometry = NotchGeometry(screen: service.geometry.screen, safeAreaTop: 0, cameraWidth: 0,
                                                 menuBarHeight: 22, compactSideRoom: 64, silhouette: .capsule)
            }
            UserDefaults.standard.enabled = false
            service.compactActivity = .music
            service.updateBounds()
            return service
        }
        for (physical, capsule) in [(false, false), (true, false), (false, true)] {
            let named = strip(physical, capsule: capsule)
            named.hover(true)
            expect(named.musicStripAnswers(.cover) && named.musicStripAnswers(.bars),
                   "the music strip of an island opened by a click answers the pointer")
            named.hoverMusicStrip(.cover, entered: true)
            let refreshes = named.refreshes
            DispatchQueue.main.advance(NotchMusicStripLayout.namingDelay - 0.01)
            expect(!named.musicStripNamed && named.refreshes == refreshes,
                   "a pass over the cover on the way elsewhere leaves the song unnamed")
            DispatchQueue.main.advance(0.02)
            expect(named.musicStripNamed && named.musicStripFitsInPlace && named.musicNamingWork == nil
                   && (capsule ? named.capsuleMusicRefreshes == 1 : named.refreshes == refreshes + 1),
                   "resting on the cover names the song, fitting the strip in place")
            named.hoverMusicStrip(.bars, entered: true)
            named.hoverMusicStrip(.cover, entered: false)
            expect(named.musicStripNamed && named.musicStripPointer == .bars,
                   "the song stays named while the pointer moves on to the bars, whatever order the reports take")
            named.hoverMusicStrip(.bars, entered: false)
            expect(named.musicStripPointer == nil && named.musicStripNamed,
                   "leaving the bars for the camera keeps the name and drops the button")
            let beforeLeaving = named.refreshes
            leave(named)
            expect(!named.musicStripNamed && named.musicStripPointer == nil && named.refreshes == beforeLeaving + 1,
                   "leaving the island takes the name back in the same refresh as the emphasis")
        }

        // Without the emphasis, only the name going back calls for a refresh.
        let still = strip(true)
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion = true
        still.hover(true)
        still.hoverMusicStrip(.cover, entered: true)
        DispatchQueue.main.advance(NotchMusicStripLayout.namingDelay + 0.01)
        let namedRefreshes = still.refreshes
        leave(still)
        expect(!still.hoverEmphasized && !still.musicStripNamed && still.refreshes == namedRefreshes + 1,
               "with Reduce Motion, leaving still fits the strip back to its cover and bars")
        // A pass up through the top edge, or a name narrowing past a still
        // pointer, can leave AppKit's exit unreported.
        let unreported = strip(true)
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion = true
        unreported.hover(true)
        unreported.hoverMusicStrip(.cover, entered: true)
        DispatchQueue.main.advance(NotchMusicStripLayout.namingDelay + 0.01)
        expect(unreported.musicStripNamed && !NSEvent.global.isEmpty && !NSEvent.local.isEmpty,
               "with Reduce Motion, the pointer is still followed while the strip names its song")
        NSEvent.mouseLocation = CGPoint(x: unreported.geometry.screen.minX, y: unreported.geometry.screen.minY)
        NSEvent.global.values.forEach { $0(NSEvent()) }
        expect(!unreported.inside && !unreported.musicStripNamed && NSEvent.global.isEmpty && NSEvent.local.isEmpty,
               "so the next move off the island takes the name back, and following ends with it")
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion = false

        let passing = strip(true)
        passing.hover(true)
        passing.hoverMusicStrip(.cover, entered: true)
        DispatchQueue.main.advance(0.1)
        passing.hoverMusicStrip(.cover, entered: false)
        DispatchQueue.main.advance(1)
        expect(!passing.musicStripNamed && passing.musicNamingWork == nil,
               "leaving the cover before the moment passes keeps the song unnamed")
        passing.hoverMusicStrip(.cover, entered: true)
        leave(passing)
        DispatchQueue.main.advance(1)
        expect(!passing.musicStripNamed && passing.musicNamingWork == nil && passing.musicStripPointer == nil,
               "leaving the island from the cover keeps the song unnamed")

        // SwiftUI can report the cover before the window reports the pointer.
        let early = strip(true)
        early.inside = false
        early.hoverMusicStrip(.cover, entered: true)
        early.hover(true)
        expect(early.musicStripPointer == .cover && early.musicNamingWork != nil,
               "the window reporting the pointer after the cover keeps the cover's report")
        DispatchQueue.main.advance(NotchMusicStripLayout.namingDelay + 0.01)
        expect(early.musicStripNamed, "and the song is named after the same moment")

        let stale = strip(true)
        stale.musicStripNamed = true
        stale.hover(true)
        expect(!stale.musicStripNamed, "coming back onto the island starts from the cover and bars")

        let unknown = strip(true)
        unknown.hover(true)
        unknown.hoverMusicStrip(.cover, entered: true)
        unknown.windowHost?.rect = .zero
        NSEvent.mouseLocation = CGPoint(x: unknown.geometry.screen.minX, y: unknown.geometry.screen.minY)
        unknown.inside = false
        DispatchQueue.main.advance(1)
        expect(!unknown.musicStripNamed, "a pointer no longer on the island never gets the song named")

        for (opens, expands, hides) in [(true, true, false), (true, true, true)] {
            let opening = strip(true)
            UserDefaults.standard.enabled = opens
            UserDefaults.standard.expands = expands
            UserDefaults.standard.hides = hides
            opening.hoverMusicStrip(.cover, entered: true)
            opening.hoverMusicStrip(.bars, entered: true)
            expect(!opening.musicStripAnswers(.cover) && !opening.musicStripAnswers(.bars)
                   && opening.musicStripPointer == nil && opening.musicNamingWork == nil,
                   "an island that opens or appears on hover leaves its strip to that opening")
        }
        let preview = strip(true)
        UserDefaults.standard.enabled = true
        UserDefaults.standard.expands = false
        expect(preview.musicStripAnswers(.cover) && preview.musicStripAnswers(.bars),
               "an island that only previews on hover keeps its strip's answers")
        for block: (Service) -> Void in [{ $0.expanded = true }, { $0.peeking = true }, { $0.dragPlaceholder = true },
                                         { $0.captureControls = true }, { $0.compactActivity = .timer },
                                         { $0.hiddenInFullscreen = true },
                                         { $0.notice = NotchNotice(event: .volume, title: "Volume", detail: "50%",
                                                                   symbol: "speaker.wave.2.fill", level: 0.5) }] {
            let other = strip(true)
            block(other)
            expect(!other.musicStripAnswers(.cover) && !other.musicStripAnswers(.bars),
                   "anything else on the island takes the strip's place for the pointer")
        }
        for opens in [false, true] {
            let picking = strip(true)
            UserDefaults.standard.enabled = opens
            picking.compactActivities = [.music, .timer]
            picking.hover(true)
            picking.hoverMusicStrip(.cover, entered: true)
            DispatchQueue.main.advance(1)
            // No chooser sits above the strip, so the strip keeps its own
            // answers: its cover names the song and its bars are the button,
            // except where opening the island on hover covers a strip that has
            // no wings of its own.
            expect(!picking.showsCompactActivityPicker, "the island's entry offers no chooser over the strip")
            expect(picking.musicStripAnswers(.cover) == !opens,
                   "the strip at rest answers its cover, with no chooser above it")
            picking.hoverMusicStrip(.bars, entered: true)
            expect(picking.musicStripAnswers(.bars) == !opens,
                   "its bars answer the way its cover does, with no chooser narrowing the strip")
            expect(picking.musicStripPointer == (opens ? nil : .bars),
                   "the pointer takes the bars where they answer, and nowhere they do not")
        }

        // Where the menus leave a capsule no wings, a preview opens on hover.
        let crowded = strip(false, capsule: true)
        UserDefaults.standard.enabled = true
        UserDefaults.standard.expands = false
        expect(crowded.musicStripAnswers(.cover) && crowded.musicStripAnswers(.bars),
               "precondition: a capsule with wings keeps its strip's answers while previews open on hover")
        crowded.geometry.compactSideRoom = 30
        crowded.updateBounds()
        expect(crowded.compactActivityGeometry.compactActivityWingWidth == 0
               && !crowded.musicStripAnswers(.cover) && !crowded.musicStripAnswers(.bars),
               "a capsule without wings leaves its strip to the preview that opens over it")

        // The song a skip held goes back to the live one, which a named strip fits.
        let releasing = strip(true)
        releasing.hover(true)
        releasing.hoverMusicStrip(.cover, entered: true)
        DispatchQueue.main.advance(NotchMusicStripLayout.namingDelay + 0.01)
        releasing.heldMusic = NotchCompactMusicSnapshot(title: "Old")
        releasing.musicStripFitsInPlace = false
        let beforeRelease = releasing.refreshes
        releasing.releaseTrackHold()
        expect(releasing.heldMusic == nil && releasing.musicStripFitsInPlace && releasing.refreshes == beforeRelease + 1,
               "a strip naming the song a skip held fits the live song's name in place")
        let unnamed = strip(true)
        unnamed.heldMusic = NotchCompactMusicSnapshot(title: "Old")
        let beforePlain = unnamed.refreshes
        unnamed.releaseTrackHold()
        expect(unnamed.heldMusic == nil && unnamed.refreshes == beforePlain && !unnamed.musicStripFitsInPlace,
               "an unnamed strip takes the live song with no refresh of its own")
    }

    /// A new song's notice waits for playback to settle, and the compact
    /// strip keeps the song it showed until the notice covers it.
    private static func trackNoticeContracts(fixture: (Bool) -> Service, expect: (Bool, String) -> Void) {
        func song(_ title: String, playing: Bool = true) -> NotchPlayback {
            NotchPlayback(track: RadialNowPlayingSnapshot(title: title, artist: "Artist", album: nil, artworkData: nil,
                                                          appBundleIdentifier: "org.example.player", appPID: 42),
                          isPlaying: playing, elapsed: 0, duration: 200, rate: 1, sampledAt: Date(), canSeek: false)
        }
        defer { NotchMusicService.shared.playback = nil }
        let skipped = fixture(false)
        skipped.presentedMusic = NotchCompactMusicSnapshot(title: "Old")
        NotchMusicService.shared.playback = song("New")
        skipped.scheduleTrackNotice()
        expect(skipped.heldMusic?.title == "Old" && skipped.notice == nil,
               "a new song leaves the strip on the song it showed while the notice waits")
        DispatchQueue.main.advance(0.3)
        skipped.presentedMusic = NotchCompactMusicSnapshot(title: "New")
        NotchMusicService.shared.playback = song("Newer")
        skipped.scheduleTrackNotice()
        DispatchQueue.main.advance(0.49)
        expect(skipped.heldMusic?.title == "Old" && skipped.notice == nil,
               "skipping again restarts the wait and keeps the song still on screen")
        DispatchQueue.main.advance(0.02)
        expect(skipped.notice?.event == .track && skipped.notice?.title == "Newer" && skipped.heldMusic == nil,
               "the notice shows where playback settled and releases the strip behind it")
        for block: (Service) -> Void in [{ $0.expanded = true },
                                         { _ in NotchMusicService.shared.playback = song("New", playing: false) }] {
            let blocked = fixture(false)
            blocked.presentedMusic = NotchCompactMusicSnapshot(title: "Old")
            NotchMusicService.shared.playback = song("New")
            blocked.scheduleTrackNotice()
            block(blocked)
            DispatchQueue.main.advance(0.5)
            expect(blocked.notice == nil && blocked.heldMusic == nil,
                   "a notice that cannot show releases the strip to the current song")
        }
        let hidden = fixture(false)
        NotchMusicService.shared.playback = song("New")
        hidden.scheduleTrackNotice()
        expect(hidden.heldMusic == nil, "nothing is held when the strip was not on screen")

        // A long gap takes the strip away before the next song plays.
        let arriving = fixture(false)
        NotchMusicService.shared.playback = song("New")
        arriving.scheduleTrackNotice()
        expect(arriving.awaitsTrackNotice && arriving.heldMusic == nil,
               "a new song with no strip song to keep waits for its notice too")
        DispatchQueue.main.advance(0.5)
        expect(arriving.notice?.title == "New" && !arriving.awaitsTrackNotice && arriving.menuSpaceSyncs == 1,
               "the notice shows the song first, and the closed island may show it after, with its menu room read again")
        let unnoticed = fixture(false)
        NotchMusicService.shared.playback = song("New")
        unnoticed.scheduleTrackNotice()
        unnoticed.expanded = true
        let refreshes = unnoticed.refreshes
        DispatchQueue.main.advance(0.5)
        expect(unnoticed.notice == nil && !unnoticed.awaitsTrackNotice && unnoticed.refreshes > refreshes,
               "a song whose notice cannot show is released to the island at once")
        let kept = fixture(false)
        kept.presentedMusic = NotchCompactMusicSnapshot(title: "Old")
        NotchMusicService.shared.playback = song("New")
        kept.scheduleTrackNotice()
        expect(!kept.awaitsTrackNotice && kept.heldMusic?.title == "Old",
               "a song on the strip is kept in place instead")
        let ending = fixture(false)
        ending.holdEndingTrack()
        expect(ending.heldMusic == nil, "nothing is held for a song that was not on the strip")
        ending.presentedMusic = NotchCompactMusicSnapshot(title: "Old")
        ending.holdEndingTrack()
        ending.presentedMusic = NotchCompactMusicSnapshot(title: "Other")
        ending.holdEndingTrack()
        expect(ending.heldMusic?.title == "Old", "a song that ends leaves the strip as the song it showed")
    }

    /// A mirrored banner arrives with its own dismissal pending, as `show`
    /// leaves it when the pointer is elsewhere.
    private static func notificationContracts(fixture: (Bool) -> Service, leave: (Service) -> Void,
                                              expect: (Bool, String) -> Void) {
        let volume = NotchNotice(event: .volume, title: "Volume", detail: "50%", symbol: "speaker.wave.2.fill", level: 0.5)
        func banner(_ body: String = "Hello") -> NotchNotice {
            NotchNotice(event: .systemNotification, title: "Alex", detail: body, symbol: "bell.fill",
                        notification: NotchNotificationContent(app: "Chat", title: "Alex", subtitle: "", body: body),
                        notificationID: UUID())
        }
        func arrive(_ service: Service, _ notice: NotchNotice = banner()) {
            service.notice = notice
            service.scheduleNoticeDismissal(after: notice.event.duration)
            service.updateBounds()
        }
        for physical in [false, true] {
            let service = fixture(physical)
            arrive(service)
            service.hover(true)
            expect(service.noticeWork == nil && service.notice != nil,
                   "a banner under the pointer waits there like a native one instead of timing out")
            DispatchQueue.main.advance(0.20)
            expect(!service.noticeExpanded && service.openings == 0, "the preview honors the activation delay")
            DispatchQueue.main.advance(0.06)
            expect(service.noticeExpanded && service.openings == 0 && service.feedbacks == 1 && service.hoverWork == nil,
                   "a deliberate hover opens the whole message in place rather than the island's page")
            expect(service.surfaceSize.width == service.geometry.notificationPreviewWidth
                   && service.surfaceSize.height > service.geometry.notice.height,
                   "the held preview grows into a card sized for its message")
            DispatchQueue.main.advance(5)
            expect(service.noticeExpanded && service.notice != nil, "an opened preview stays as long as the pointer does")
            service.hover(true) // A tracking re-entry after the resize.
            expect(service.hoverWork == nil && service.noticeWork == nil, "re-entry over an open preview schedules nothing")
            leave(service)
            DispatchQueue.main.advance(0.10)
            expect(service.notice != nil, "leaving gives the same short grace an expanded island gets")
            DispatchQueue.main.advance(0.09)
            expect(service.notice == nil && !service.noticeExpanded && service.closures == 0,
                   "leaving an opened preview closes it without touching the island's page")
        }

        let pass = fixture(false)
        arrive(pass)
        pass.hover(true)
        DispatchQueue.main.advance(0.10)
        leave(pass)
        DispatchQueue.main.advance(0.20)
        expect(!pass.noticeExpanded && pass.notice != nil && pass.noticeWork != nil,
               "a quick pass neither opens the preview nor drops the banner")
        DispatchQueue.main.advance(2.9)
        expect(pass.notice != nil, "after a pass the banner gets its full time again")
        DispatchQueue.main.advance(0.2)
        expect(pass.notice == nil, "the restarted banner still ends on its own")

        let clickOnly = fixture(false)
        UserDefaults.standard.enabled = false
        arrive(clickOnly)
        clickOnly.hover(true)
        DispatchQueue.main.advance(2)
        expect(clickOnly.noticeWork == nil && clickOnly.notice != nil && !clickOnly.noticeExpanded && clickOnly.hoverWork == nil,
               "click-only opening still holds the banner under the pointer without opening it")
        leave(clickOnly)
        DispatchQueue.main.advance(0.2)
        expect(clickOnly.notice != nil && clickOnly.noticeWork != nil, "the resumed banner counts from the moment the pointer left")
        DispatchQueue.main.advance(2.9)
        expect(clickOnly.notice != nil, "the resumed banner keeps its full duration")
        DispatchQueue.main.advance(0.2)
        expect(clickOnly.notice == nil, "a held banner resumes its timer once the pointer leaves")

        let preview = fixture(false)
        UserDefaults.standard.expands = false
        arrive(preview)
        preview.hover(true)
        DispatchQueue.main.advance(0.26)
        expect(preview.noticeExpanded && !preview.peeking,
               "hover-preview mode opens the message itself instead of the page strip")

        let suppressed = fixture(false)
        arrive(suppressed)
        suppressed.hoverState.close(pointerInside: true)
        suppressed.hover(true)
        DispatchQueue.main.advance(1)
        expect(!suppressed.noticeExpanded && suppressed.notice != nil && suppressed.noticeWork == nil,
               "a hover suppressed by a click still holds the banner but does not open it")

        let behind = fixture(false)
        behind.open(nil, takeFocus: true)
        arrive(behind)
        behind.hover(true)
        expect(behind.noticeWork != nil && !behind.noticeExpanded,
               "a banner hidden behind the open island keeps its own timer")

        for protect: (Service) -> Void in [{ $0.keepsWorkingSurface = true }, { _ in AssistiveKeyboard.active = true }] {
            let held = fixture(false)
            arrive(held)
            held.hover(true)
            DispatchQueue.main.advance(0.26)
            expect(held.noticeExpanded, "precondition: the preview is open")
            protect(held)
            leave(held)
            DispatchQueue.main.advance(0.2)
            expect(held.notice == nil && held.closures == 0,
                   "a dialog, menu or the Accessibility Keyboard keeps the island, never a banner the pointer left")
            AssistiveKeyboard.active = false
        }

        let hidden = fixture(false)
        UserDefaults.standard.hides = true
        hidden.windowHost?.visible = false
        arrive(hidden)
        hidden.hover(true)
        DispatchQueue.main.advance(0.26)
        expect(hidden.noticeWork != nil && !hidden.noticeExpanded && hidden.openings == 1,
               "hidden mode reveals the island as usual instead of holding a banner it cannot show")
        // Set to show activity, the hidden island shows the banner, so the
        // pointer holds it and opens it in place as on a visible island.
        let shown = fixture(false)
        UserDefaults.standard.hides = true
        shown.hiddenShowsActivity = true
        arrive(shown)
        shown.hover(true)
        DispatchQueue.main.advance(0.26)
        expect(shown.noticeExpanded && shown.openings == 0 && !shown.hiddenUntilHover,
               "a hidden island set to show activity holds a banner under the pointer and opens it in place")
        shown.notice = nil
        expect(shown.hiddenUntilHover, "with the banner gone, the island waits out of sight again")

        // Notification replacement and preference changes run the production handlers.
        let exitRace = fixture(false)
        arrive(exitRace)
        exitRace.hover(true)
        DispatchQueue.main.advance(0.26)
        leave(exitRace)
        DispatchQueue.main.advance(0.05)
        let fresh = banner("Fresh message after exit")
        expect(exitRace.show(fresh), "a new notification is accepted after exit")
        DispatchQueue.main.advance(0.14)
        expect(exitRace.notice?.notificationID == fresh.notificationID,
               "new notification must survive the previous preview exit deadline")
        expect(!exitRace.noticeExpanded && exitRace.noticeWork != nil,
               "a new message outside the pointer starts as a timed banner")
        DispatchQueue.main.advance(2.9)
        expect(exitRace.notice == nil, "the replacement closes after its own full display time")

        let whileInside = fixture(false)
        arrive(whileInside)
        whileInside.hover(true)
        DispatchQueue.main.advance(0.26)
        let freshInside = banner("Fresh message while inside")
        expect(whileInside.show(freshInside), "a new notification is accepted inside")
        DispatchQueue.main.advance(5)
        expect(whileInside.notice?.notificationID == freshInside.notificationID && whileInside.noticeExpanded,
               "replacing a held notification inside keeps the new message readable")
        leave(whileInside)
        DispatchQueue.main.advance(0.2)
        expect(whileInside.notice == nil, "leaving the replacement closes its preview")

        let preferenceChange = fixture(false)
        arrive(preferenceChange)
        preferenceChange.hover(true)
        DispatchQueue.main.advance(0.26)
        UserDefaults.standard.hides = true
        preferenceChange.syncNoticeWithPreferences()
        preferenceChange.windowHost?.visible = false
        leave(preferenceChange)
        DispatchQueue.main.advance(10)
        expect(preferenceChange.notice == nil || preferenceChange.noticeWork != nil,
               "enabling hidden mode must release the held notification after pointer exit")
        UserDefaults.standard.hides = false
        preferenceChange.updateBounds()
        expect(!preferenceChange.noticeExpanded,
               "returning from hidden mode must not resurrect a preview with the pointer elsewhere")

        for expandedPreview in [false, true] {
            let disabled = fixture(false)
            arrive(disabled)
            disabled.hover(true)
            if expandedPreview { DispatchQueue.main.advance(0.26) }
            disabled.routesNotices = false
            disabled.syncNoticeWithPreferences()
            DispatchQueue.main.advance(5)
            expect(disabled.notice == nil && disabled.hoverWork == nil && !disabled.noticeExpanded,
                   "disabling notification routing clears both a pending and an open preview")
        }
        let unchanged = fixture(false)
        arrive(unchanged)
        unchanged.hover(true)
        DispatchQueue.main.advance(0.26)
        unchanged.syncNoticeWithPreferences()
        expect(unchanged.noticeExpanded && unchanged.notice != nil,
               "an unrelated preference sync preserves a readable notification")

        let closingPeek = fixture(false)
        closingPeek.peeking = true
        arrive(closingPeek, volume)
        leave(closingPeek)
        closingPeek.routesNotices = false
        closingPeek.syncNoticeWithPreferences()
        DispatchQueue.main.advance(0.2)
        expect(closingPeek.closures == 1 && !closingPeek.peeking,
               "disabling feedback preserves the island's already scheduled pointer-exit close")

        let replaced = fixture(false)
        arrive(replaced)
        replaced.hover(true)
        DispatchQueue.main.advance(0.26)
        expect(replaced.noticeExpanded, "precondition: the preview is open")
        replaced.notice = volume
        replaced.noticeExpanded = false
        replaced.scheduleNoticeDismissal(after: volume.event.duration)
        leave(replaced)
        DispatchQueue.main.advance(0.2)
        expect(replaced.notice != nil && replaced.noticeWork != nil,
               "leaving after a different notice took over never touches that notice")

        let overPeek = fixture(false)
        UserDefaults.standard.expands = false
        overPeek.hover(true)
        DispatchQueue.main.advance(0.26)
        expect(overPeek.peeking, "precondition: the peek strip is open")
        expect(overPeek.show(banner("While peeking")), "a message is accepted over the peek strip")
        DispatchQueue.main.advance(0.26)
        expect(overPeek.noticeExpanded && !overPeek.peeking, "a message arriving over the peek strip opens as a preview in its place")
        leave(overPeek)
        DispatchQueue.main.advance(0.2)
        expect(overPeek.notice == nil && !overPeek.peeking && overPeek.closures == 0
               && overPeek.surfaceSize == overPeek.geometry.collapsed,
               "closing that preview returns the island to rest without a stale peek strip")

        let pendingOpen = fixture(false)
        pendingOpen.hover(true)
        DispatchQueue.main.advance(0.10)
        expect(pendingOpen.show(banner("Before the island opens")), "a message is accepted while an opening is pending")
        DispatchQueue.main.advance(0.20)
        expect(pendingOpen.openings == 0 && !pendingOpen.noticeExpanded, "the pending opening yields to the banner and the preview waits its own delay")
        DispatchQueue.main.advance(0.06)
        expect(pendingOpen.openings == 0 && pendingOpen.noticeExpanded, "the banner then opens as a preview instead of the island")

        let interrupted = fixture(false)
        arrive(interrupted)
        interrupted.hover(true)
        DispatchQueue.main.advance(0.26)
        expect(interrupted.show(volume) && interrupted.notice?.event == .volume && !interrupted.noticeExpanded,
               "volume feedback takes the place of an open preview as a plain notice")
        DispatchQueue.main.advance(1.7)
        expect(interrupted.notice == nil && interrupted.hoverWork == nil, "that feedback ends on its own and leaves nothing pending")
        leave(interrupted)
        DispatchQueue.main.advance(0.2)
        expect(interrupted.closures == 0 && interrupted.notice == nil, "leaving afterwards has nothing left to close")

        // A new reading of the same level only fits its width; another notice
        // takes its place the usual way.
        let reading = fixture(false)
        let full = NotchNotice(event: .volume, title: "Volume", detail: "100%", symbol: "speaker.wave.3.fill", level: 1)
        let bright = NotchNotice(event: .brightness, title: "Brightness", detail: "100%", symbol: "sun.max.fill", level: 1)
        expect(reading.show(volume) && !reading.noticeFitsInPlace, "a level shown on its own arrives the usual way")
        expect(reading.show(full) && reading.noticeFitsInPlace, "a new reading of the same level eases to its width in place")
        expect(reading.show(bright) && !reading.noticeFitsInPlace, "another kind of notice replaces it the usual way")

        // A burst keeps the banner's width, so the island does not resize
        // with each message and a banner held near its end stays in reach.
        let wide = banner(String(repeating: "A long message in a busy chat ", count: 8))
        let burst = fixture(false)
        leave(burst)
        expect(burst.show(wide) && burst.show(banner("ok")), "precondition: a burst replaces the banner")
        expect(burst.surfaceSize == burst.geometry.noticeSize(wingWidth: wide.preferredWingWidth),
               "a message replacing a banner still on screen keeps its width")
        DispatchQueue.main.advance(3.1)
        let alone = banner("ok")
        expect(burst.notice == nil && burst.show(alone) && alone.preferredWingWidth < wide.preferredWingWidth
               && burst.surfaceSize == burst.geometry.noticeSize(wingWidth: alone.preferredWingWidth),
               "the next message on its own takes only the width it needs")
        let held = fixture(false)
        leave(held)
        expect(held.show(wide), "precondition: a wide banner is shown")
        let frame = held.geometry.frame(for: held.surfaceSize)
        NSEvent.mouseLocation = CGPoint(x: frame.maxX - 4, y: frame.midY)
        held.hover(true)
        expect(held.show(banner("ok")) && held.windowHost?.containsHover(NSEvent.mouseLocation) == true
               && held.noticeWork == nil,
               "a message arriving over a banner held near its end stays under the pointer")
    }
}
