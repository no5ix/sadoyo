// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics
import Foundation

/// Production presentation and consumer methods run against a controlled
/// playback reader. Its last reply deliberately survives stop, so cached music
/// cannot make the assertions pass merely because a test double cleared it.
enum NotchMusicVisibilityTests {
    enum ReviewDefaults { static var current: UserDefaults! }
    final class NotchMusicService {
        static var shared = NotchMusicService()
        struct Track { var appPID: Int32? = nil }
        struct Playback { var isPlaying: Bool; var commandContext: NotchPlaybackContext? = nil; var track = Track() }
        var playback: Playback?
        var running = false
        func start() { running = true }
        func stop() { running = false }
    }
    enum PowerSampler { static var hasInternalBattery = true }
    struct MonitorNeeds {
        var disk = false
        var fanSpeed = false
        var connectedDevices = false
        static let none = Self()
    }
    struct Metric { let monitorNeeds = MonitorNeeds.none }
    final class SystemMonitor {
        static let shared = SystemMonitor()
        var detailNeeds = MonitorNeeds.none
        func setNotchDetailNeeds(_ needs: MonitorNeeds) { detailNeeds = needs }
        func setNotchVisible(_ visible: Bool) {}
    }
    final class CameraPreviewService {
        static let shared = CameraPreviewService()
        func hideEmbedded() {}
    }
    struct CaptureControls {
        struct Tool { let capturesAudio = false }
        let selectedTool = Tool()
        var onSelectionProgressChange: ((Bool) -> Void)?
        var onCaptureControlsDragStart: ((CGPoint) -> Bool)?
        var onCaptureControlsDragMove: ((CGPoint) -> Void)?
        var onCaptureControlsDragEnd: ((CGPoint) -> Void)?
    }
    enum NotchContentTransition { case none, dismiss, depart }
    /// The island's window. A collapse hands its content to a departure, and the
    /// closure that finishes it holds the host weakly, so this is a class.
    final class Host {
        /// The window this host presents. The keyboard belongs to the window that
        /// draws the open page, which here is this island's own.
        let panel = Panel()
        func containsHover(_ point: CGPoint) -> Bool { false }
        /// A page leaves with the shape: the departure masks the content, and the
        /// settle hands it back. This contract measures the strip's visibility, so
        /// its host answers the departure's asks without animating.
        var departsContent = false
        func whenSettled(_ action: @escaping () -> Void) {}
        func finishDeparture() {}
    }
    final class Panel {
        var acceptsKeyFocus = false
        var level = 0
        func resignKey() {}
    }
    enum NotchPanel { static let normalLevel = 0 }
    enum NSEvent { static let mouseLocation = CGPoint.zero }

    class State {
        var activitySelection = NotchActivitySelection()
        /// The strip's pair rule asks whether the countdown is running, because a
        /// timer that is not running shows its own mark alone. This contract has
        /// no timer service, and its answer is a standing yes.
        var timerRunning = true
        var showsCompactActivityPicker = false
        var compactActivityPickerLayout = NotchActivityPickerLayout(
            count: 2, labelWidth: 80, stripSize: CGSize(width: 300, height: 32), screenWidth: 1440)
        var hiddenInFullscreen = false
        var running = true
        var suspended = false
        var expanded = false
        /// A collapse's blackout gate; this contract measures strip
        /// visibility, and a collapse's reveal is the departure suite's.
        var collapsing = false
        /// Talkify's presentation as the strip's measure sees it: a phase, a
        /// visual, and a scale. This contract measures surfaces, not HUD content.
        enum TalkifyHUDPhase {
            case listening, latched, transcribing, finalizing, shaping, message, transcriptReady
        }
        enum TalkifyVoiceVisual {
            case edgeGlow, edgeGlowDraft, flyingGhost
            var showsDraftWhileListening: Bool { true }
        }
        struct TalkifyHUDSnapshot {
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
            /// The presentation's identity: the island closes with a departing
            /// session's HUD mounted, and the strip's measure follows that.
            var sessionID: UUID?
            var phase: TalkifyHUDPhase = .listening
            var voiceVisual: TalkifyVoiceVisual?
            var hudScale: Double?
            var flyingGhostShowsDraft: Bool?
            var liveTranslationEnabled = false
        }
        var talkifyPresentation: TalkifyHUDSnapshot?
        var talkifyRevealAfterRelocationSessionID: UUID?
        /// The session whose HUD rides the island's closing shape.
        var talkifyDepartingSessionID: UUID?
        /// The display the island stands on, the display whose window draws the
        /// open page, and the geometry that page is measured for. This contract has
        /// one window, so the page is drawn by the island's own, at its own measure;
        /// the page's ownership is production's own type.
        var displayID: CGDirectDisplayID? = 1
        var expansion = NotchDisplayExpansion()
        var presentationGeometry: NotchGeometry { geometry }
        var expansionHost: Host? { windowHost }
        /// One window in this contract, and its tests open the island by setting
        /// `expanded`: the page is drawn by the island's own window whenever a page
        /// is open, so the page's presence answers which window draws it here.
        func presentsExpansion(on id: CGDirectDisplayID?) -> Bool { expanded }
        var peeking = false
        var showingAppPanel = false
        var showingSections = false
        var showingCommandBar = false
        var dashboardRequested = true
        var commandBarClosings = 0
        var commandBarSurfaceSize = CGSize(width: 616, height: 132)
        var mascotVisible = false
        func mascotShows(on geometry: NotchGeometry) -> Bool {
            mascotVisible && (geometry.floats || geometry.restingWingWidth > 0)
        }
        func commandBarDidClose() { commandBarClosings += 1 }
        var selected: NotchModule = .controls
        var selectedMetric: Metric?
        var modules: [NotchModule] = []
        var captureControls: CaptureControls?
        var captureControlsCollapsed = false
        var captureSelectionInProgress = false
        /// Closing the controls lets go of the bridge to a surface that is gone.
        var captureControlsDragPhase = ScreenshotSupport.CaptureControlsDrag.Phase.idle
        var captureControlsWork: DispatchWorkItem?
        var captureControlsSubscription: Bool?
        var captureControlsCancel: (() -> Void)?
        var captureClose: (() -> Void)?
        var captureClosesOnCollapse = false
        var captureID: UUID?
        var departingCaptureRemovalID: UUID?
        var pageDepartureHost: Host?
        var notice: NotchNotice?
        var noticeExpanded = false
        var noticeWork: DispatchWorkItem?
        var dragPlaceholder = false
        var hasTimerActivity = false
        var hasWatchActivity = false
        var hasDownloadActivity = false
        var downloadName: String?
        var hasAgentActivity = false
        var hasKeepAwakeActivity = false
        var awaitsTrackNotice = false
        var timerStripWing: CGFloat = 44
        func timerStripWing(for companion: NotchCompactActivity?, in geometry: NotchGeometry) -> CGFloat { timerStripWing }
        var agentStripWing: CGFloat = 58
        func agentStripWing(in geometry: NotchGeometry) -> CGFloat { agentStripWing }
        var watchStripWing: CGFloat = 60
        func watchStripWing(for companion: NotchCompactActivity?, in geometry: NotchGeometry) -> CGFloat { watchStripWing }
        var calendarStripWing: CGFloat = 120
        func calendarStripWing(for companion: NotchCompactActivity?, in geometry: NotchGeometry) -> CGFloat { calendarStripWing }
        var keepAwakeStripWing: CGFloat = 44
        func keepAwakeStripWing(for companion: NotchCompactActivity?, in geometry: NotchGeometry) -> CGFloat { keepAwakeStripWing }
        var musicStripWing: CGFloat = 44
        func musicStripWing(for companion: NotchCompactActivity, in geometry: NotchGeometry) -> CGFloat { musicStripWing }
        var notchNeedsMonitor = false
        var heldDrag = false
        var pinned = false
        var clipboardPinnedOnly = false
        var openedByHover = false
        var sectionQuery = ""
        var highlightedSection: NotchModule?
        var sectionRow = 0
        var hoverState = NotchHoverState()
        var hoverEmphasized = false
        var hoverWork: DispatchWorkItem?
        var windowHost: Host?
        var panel: Panel? = Panel()
        var geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1470, height: 956),
                                     safeAreaTop: 32, cameraWidth: 180, compactSideRoom: 100)
        var expandedSize: CGSize { geometry.expanded }
        var capsuleSurfaceSize: CGSize? { nil }
        /// Production computes the title's wings from what the strip shows. This
        /// fixture rests: the strip names no song, and a write is ignored.
        var namedMusicWings: NotchNoticeWings? { get { nil } set {} }
        var musicStripHeldSong: NotchPlaybackContext?
        var showsCopies = false
        var captureControlsLayout: NotchCaptureControlsLayout {
            NotchCaptureControlsLayout(geometry: geometry, titleWidth: 90, capturesAudio: false)
        }
        func syncMenuSpaceMonitoring() {}
        func removeCaptureControlsClickThrough() {}
        func refreshPresentation() {}
        func removeEventMonitors() {}
        func clearCapture() {
            captureClose = nil
            captureClosesOnCollapse = false
        }
        func mutatePresentation(transitionContent: NotchContentTransition, _ change: () -> Void) { change() }
    }

    static func run(_ suite: TestSuite) {
        let domain = "com.vorssaint.tests.notch-music-visibility"
        let defaults = UserDefaults(suiteName: domain)!
        defaults.removePersistentDomain(forName: domain)
        ReviewDefaults.current = defaults
        defer {
            ReviewDefaults.current = nil
            NotchMusicService.shared = NotchMusicService()
            defaults.removePersistentDomain(forName: domain)
        }
        for (key, value) in Defaults.registeredDefaults where key.hasPrefix("notch") { defaults.set(value, forKey: key) }
        for feature in AppFeature.allCases { defaults.set(true, forKey: feature.availabilityKey) }
        defaults.set(true, forKey: DefaultsKey.notchEnabled)
        defaults.set(false, forKey: DefaultsKey.notchTrackChange)
        let service = Service()
        let reader = NotchMusicService.shared
        service.modules = NotchSupport.modules(in: defaults)

        let devices = Service()
        devices.modules = [.system]
        devices.selected = .system
        defaults.set(false, forKey: DefaultsKey.menuBarConnectedDevices)
        for installed in [true, false] {
            defaults.set(installed, forKey: AppFeature.connectedDevices.availabilityKey)
            for expanded in [true, false] {
                for showingSections in [true, false] {
                    devices.expanded = expanded
                    devices.showingSections = showingSections
                    devices.syncVisibleConsumers()
                    suite.expect(SystemMonitor.shared.detailNeeds.connectedDevices == (installed && expanded && !showingSections),
                                 "USB sampling follows the visible System page and installed feature, independently of its widget")
                }
            }
        }
        defaults.set(true, forKey: AppFeature.connectedDevices.availabilityKey)
        devices.expanded = true
        devices.showingSections = false
        devices.syncVisibleConsumers()
        devices.releaseMonitor()
        suite.expect(!SystemMonitor.shared.detailNeeds.connectedDevices,
                     "releasing the island stops its connected device sampling demand")

        let persistentCapture = Service()
        var persistentCloseCount = 0
        persistentCapture.expanded = true
        persistentCapture.captureClose = { persistentCloseCount += 1 }
        persistentCapture.captureClosesOnCollapse = true
        persistentCapture.collapse()
        persistentCapture.collapse()
        suite.expect(persistentCloseCount == 1 && persistentCapture.captureClose == nil
                     && !persistentCapture.captureClosesOnCollapse,
                     "collapsing a persistent capture closes and detaches it exactly once")

        let timedCapture = Service()
        var timedCloseCount = 0
        timedCapture.expanded = true
        timedCapture.captureClose = { timedCloseCount += 1 }
        timedCapture.collapse()
        suite.expect(timedCloseCount == 0 && timedCapture.captureClose != nil,
                     "collapsing a timed capture leaves its timer-owned close path intact")

        // The clipboard's pinned filter sits in the header now, which shows
        // it only under the pointer; like the page that kept it, it lasts one opening.
        let clipboard = Service()
        clipboard.expanded = true
        clipboard.selected = .clipboard
        clipboard.clipboardPinnedOnly = true
        clipboard.collapse()
        suite.expect(!clipboard.clipboardPinnedOnly, "closing the island turns the clipboard's pinned filter off")

        for physical in [true, false] {
            service.geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1470, height: 956),
                                            safeAreaTop: physical ? 32 : 0, cameraWidth: physical ? 180 : 0,
                                            menuBarHeight: 32, compactSideRoom: 100)
            let closed = service.geometry.restingSize(showsContent: false)
            defaults.set(NotchIdleContent.music.rawValue, forKey: DefaultsKey.notchIdleContent)
            defaults.set(true, forKey: DefaultsKey.notchShowPlayingMusic)
            reader.playback = .init(isPlaying: true)
            service.syncVisibleConsumers()
            suite.expect(reader.running && service.compactActivity == .music && service.surfaceSize.width > closed.width,
                   "enabled playback first appears beside both physical and simulated cameras")

            service.hiddenInFullscreen = true
            service.syncVisibleConsumers()
            suite.expect(!reader.running && service.surfaceSize == closed,
                         "fullscreen keeps a black cutout and stops the automatic playback reader")
            let plain = service.geometry
            service.geometry = NotchGeometry(screen: plain.screen, safeAreaTop: physical ? 32 : 0,
                                             cameraWidth: physical ? 180 : 0, menuBarHeight: 32,
                                             compactSideRoom: 100, outline: true)
            suite.expect(service.surfaceSize == closed,
                         "fullscreen draws no outline, so its cutout keeps to the camera without the outline's room")
            service.geometry = plain
            service.showsCopies = true
            service.syncVisibleConsumers()
            suite.expect(reader.running, "copies on other displays keep the song while the island rests in fullscreen")
            service.showsCopies = false
            service.syncVisibleConsumers()
            suite.expect(!reader.running, "without copies fullscreen stops the reader again")
            service.expanded = true
            service.selected = .music
            service.syncVisibleConsumers()
            suite.expect(reader.running, "manually opening Music in fullscreen starts its reader")
            suite.expect(service.surfaceSize == service.expandedSize,
                         "and the island opened there is drawn at the page's size")
            service.collapse()
            suite.expect(!reader.running && service.surfaceSize == closed,
                         "closing Music in fullscreen stops its reader and restores the black cutout")
            service.hiddenInFullscreen = false
            service.syncVisibleConsumers()
            suite.expect(reader.running, "leaving fullscreen restarts the playback reader when music is enabled")

            defaults.set(NotchIdleContent.none.rawValue, forKey: DefaultsKey.notchIdleContent)
            service.syncVisibleConsumers()
            suite.expect(!reader.running && service.compactActivity == nil && service.idleContent == .none
                   && service.surfaceSize == closed,
                   "selecting Nothing retracts already visible music and stops its reader with cached playback still present")
            let reopened = Service()
            reopened.modules = service.modules
            reopened.geometry = service.geometry
            reopened.syncVisibleConsumers()
            suite.expect(!reader.running && reopened.compactActivity == nil && reopened.surfaceSize == closed,
                   "a fresh island honors saved Nothing while playback metadata is still available")
            defaults.set(true, forKey: DefaultsKey.notchTrackChange)
            service.syncVisibleConsumers()
            suite.expect(reader.running && service.compactActivity == nil && service.surfaceSize == closed,
                   "announcing new songs keeps the reader on with Nothing at rest, without a music strip")
            defaults.set(false, forKey: DefaultsKey.notchTrackChange)
            service.syncVisibleConsumers()
            suite.expect(!reader.running, "turning new song notices off stops that reader again")
            for automatic in [false, true] {
                defaults.set(automatic, forKey: DefaultsKey.notchShowPlayingMusic)
                for module in [NotchModule.music, .controls] {
                    service.selected = module
                    service.expanded = true
                    service.syncVisibleConsumers()
                    suite.expect(reader.running,
                           "Nothing still starts the music reader when its explicit controls open")
                    suite.expect(service.surfaceSize == service.expandedSize,
                           "and the island opened on its controls is drawn at the page's size")
                    for playing in [true, false, true] {
                        reader.playback = .init(isPlaying: playing)
                        service.syncVisibleConsumers()
                        suite.expect(reader.running && service.compactActivity == nil,
                               "playback updates keep manually opened controls usable without enabling automatic music")
                    }
                    service.collapse()
                    suite.expect(!reader.running && !service.expanded && service.surfaceSize == closed,
                           "closing manually opened controls stops the reader and never leaves a music strip behind")
                }
            }

            defaults.set(NotchIdleContent.music.rawValue, forKey: DefaultsKey.notchIdleContent)
            defaults.set(false, forKey: DefaultsKey.notchShowPlayingMusic)
            service.syncVisibleConsumers()
            suite.expect(!reader.running && service.idleContent == .none && service.compactActivity == nil
                   && service.surfaceSize == closed,
                   "disabled automatic music stops the reader even when resting content is Music")
            defaults.set(true, forKey: DefaultsKey.notchShowPlayingMusic)
            for playing in [true, false, true] {
                reader.playback = .init(isPlaying: playing)
                service.syncVisibleConsumers()
                suite.expect(reader.running && (service.compactActivity == .music) == playing
                       && (service.surfaceSize == closed) == !playing,
                       "re-enabling music detects resume while paused playback occupies no wings")
            }
            service.awaitsTrackNotice = true
            // The waiting song adds no strip and no wings: the island rests on
            // its idle content alone, cover included, until the notice is told.
            suite.expect(service.compactActivity == nil
                   && service.surfaceSize == service.geometry.restingSize(showsContent: service.idleContent != .none),
                   "a new song waiting for its notice leaves the island at rest on its idle content, cover included")
            service.awaitsTrackNotice = false
            suite.expect(service.compactActivity == .music, "once released, the playing song takes the strip")
            defaults.set(true, forKey: DefaultsKey.notchOpenOnHover)
            defaults.set(true, forKey: DefaultsKey.notchHideUntilHover)
            service.syncVisibleConsumers()
            suite.expect(!reader.running && service.hiddenUntilHover,
                   "hidden mode stops the resting music reader even with cached playing metadata")
            // Set to show activity, it shows the song's strip, and paused it
            // keeps reading so the next song can bring it into view.
            defaults.set(true, forKey: DefaultsKey.notchHiddenShowsActivity)
            service.syncVisibleConsumers()
            suite.expect(reader.running && service.compactActivity == .music && !service.hiddenUntilHover,
                   "a hidden island set to show activity reads the song and shows its strip")
            reader.playback = .init(isPlaying: false)
            service.syncVisibleConsumers()
            suite.expect(reader.running && service.compactActivity == nil && service.hiddenUntilHover,
                   "paused and out of sight, a hidden island set to show activity keeps reading for the next song")
            defaults.set(false, forKey: DefaultsKey.notchHiddenShowsActivity)
            service.syncVisibleConsumers()
            suite.expect(!reader.running, "turning that choice off stops the hidden island's music reader again")
            reader.playback = .init(isPlaying: true)
            service.selected = .music
            service.expanded = true
            service.syncVisibleConsumers()
            suite.expect(reader.running, "revealing hidden music controls starts their reader on demand")
            service.collapse()
            suite.expect(!reader.running && service.hiddenUntilHover,
                   "closing hidden music controls releases their reader again")
            // The capture presenter sets this state and synchronizes consumers;
            // cancellation below executes the production teardown method.
            service.captureControls = CaptureControls()
            service.syncVisibleConsumers()
            suite.expect(reader.running, "visible capture controls can retain enabled resting music")
            service.endCaptureControls()
            suite.expect(service.captureControls == nil && service.hiddenUntilHover && !reader.running,
                   "canceling capture returns hidden mode to rest without retaining the music reader")
            service.endCaptureControls()
            suite.expect(!reader.running, "a repeated capture cleanup cannot restart hidden music")
            defaults.set(false, forKey: DefaultsKey.notchHideUntilHover)
            service.syncVisibleConsumers()
            suite.expect(reader.running, "returning to a visible mode resumes the resting music reader")
            service.captureControls = CaptureControls()
            service.syncVisibleConsumers()
            service.endCaptureControls()
            suite.expect(reader.running, "ending capture in a visible mode preserves enabled resting music")
            defaults.set(NotchIdleContent.battery.rawValue, forKey: DefaultsKey.notchIdleContent)
            defaults.set(false, forKey: DefaultsKey.notchShowPlayingMusic)
            service.syncVisibleConsumers()
            suite.expect(!reader.running && service.idleContent == .battery && service.compactActivity == nil
                   && service.surfaceSize == service.geometry.restingSize(showsContent: true),
                   "hiding music preserves the chosen battery indicator during active playback")
            PowerSampler.hasInternalBattery = false
            service.syncVisibleConsumers()
            suite.expect(service.idleContent == .none && service.compactActivity == nil && service.surfaceSize == closed,
                   "a Mac without a battery rests empty instead of showing a battery without its charge")
            defaults.set(true, forKey: DefaultsKey.notchShowPlayingMusic)
            service.syncVisibleConsumers()
            suite.expect(reader.running && service.compactActivity == .music,
                   "a saved battery choice keeps showing playing music on a Mac without a battery")
            PowerSampler.hasInternalBattery = true
        }

        defaults.set(NotchIdleContent.none.rawValue, forKey: DefaultsKey.notchIdleContent)
        service.selected = .music
        service.expanded = true
        for surface in ["sections", "appPanel", "unrelated", "hiddenModule", "hiddenControl"] {
            service.showingSections = surface == "sections"
            service.showingAppPanel = surface == "appPanel"
            service.selected = surface == "unrelated" ? .files : surface == "hiddenControl" ? .controls : .music
            defaults.set(surface == "hiddenModule" ? "music" : "", forKey: DefaultsKey.notchHiddenModules)
            defaults.set(surface == "hiddenControl" ? "music" : "", forKey: DefaultsKey.notchHiddenControls)
            service.modules = NotchSupport.modules(in: defaults)
            service.syncVisibleConsumers()
            suite.expect(!reader.running, "\(surface) cannot retain an invisible on-demand music reader")
        }
        defaults.set("", forKey: DefaultsKey.notchHiddenModules)
        defaults.set("", forKey: DefaultsKey.notchHiddenControls)
        service.modules = NotchSupport.modules(in: defaults)
        service.collapse()
        service.hasTimerActivity = true
        service.hasDownloadActivity = true
        // The closed strip shows the two highest-priority activities running, the
        // higher at its leading end as the mark and the lower at its trailing end
        // as the reading. A download's strip has no room for another activity's
        // mark, so a countdown is the reading and the download is the mark, and
        // resting music - not playing - is not on the list at all.
        suite.expect(service.compactActivity == NotchCompactActivity.timer
                         && service.compactActivities == [NotchCompactActivity.timer, NotchCompactActivity.downloads]
                         && service.compactCompanion == NotchCompactActivity.downloads,
                     "the countdown outranks the download: it keeps the strip's reading, and the download is the mark")
        suite.expect(service.compactActivity != NotchCompactActivity.music
                         && !service.compactActivities.contains(.music),
                     "resting music is not an activity, so it takes nothing from the strip")
        // Priority answers the pair, and a pair kept from an earlier choice does
        // not move it: the strip is recomputed from what is running now, with no
        // memory of what was chosen, or drawn, a moment ago.
        service.activitySelection.select(.downloads, companion: .timer,
                                         available: service.compactActivities,
                                         companions: [.timer, .downloads])
        suite.expect(service.compactActivity == NotchCompactActivity.timer && service.compactCompanion == NotchCompactActivity.downloads
                         && service.compactActivities == [NotchCompactActivity.timer, NotchCompactActivity.downloads],
                     "a pair kept from an older choice does not override the two activities the strip answers to")
        service.activitySelection = NotchActivitySelection()
        // A song is third in the standing order, and the pair the strip draws is
        // answered by the rule over what is running - the song's rows, and the
        // transitions between them, are the activity contract's to measure.
        suite.expect(NotchSupport.stripPair([.timer, .music]) == NotchStripPair(reading: .music, mark: .timer)
                         && NotchSupport.stripPair([.splash, .timer, .music]) == NotchStripPair(reading: .timer, mark: .splash),
                     "a playing song shares the strip with the countdown, and is the one left out when a reading begins")
        // The countdown stops: the download is the only activity left, and its own
        // strip has room for nothing beside it - the island shows it alone.
        service.hasTimerActivity = false
        suite.expect(service.compactActivities == [NotchCompactActivity.downloads]
                         && service.compactActivity == NotchCompactActivity.downloads
                         && service.compactCompanion == nil,
                     "the countdown's stopping leaves the download alone on the strip, with nothing left of the clock")
        suite.expect(service.compactActivity == NotchCompactActivity.downloads && service.compactCompanion == nil,
                     "Nothing for resting music preserves active downloads")
        let notice = NotchNotice(event: .accessory, title: "Wireless Headphones", detail: "Connected", symbol: "headphones")
        service.notice = notice
        suite.expect(service.surfaceSize == service.geometry.noticeSize(wings: notice.wings(in: service.geometry))
               && service.surfaceSize.width > service.geometry.notice.width
               && service.surfaceShift == service.geometry.noticeShift(notice.wings(in: service.geometry))
               && service.surfaceShift < 0,
               "a device notice widens the actual presentation toward its longer name")
        service.notice = nil
        suite.expect(service.surfaceShift == 0, "the island returns to the camera's centre once the notice ends")
        suite.expect(service.surfaceSize == service.compactActivityGeometry.compactActivitySize,
               "dismissing a device notice restores the underlying activity's width")
        service.hasKeepAwakeActivity = true
        // Keeping the Mac awake stands above the download, and its strip has room
        // for a mark, so it takes the reading and the download is drawn at the
        // leading end: the two are visible, in the order of their standing.
        suite.expect(service.compactActivity == NotchCompactActivity.keepAwake
                         && service.compactCompanion == NotchCompactActivity.downloads,
                     "a Keep Awake session outranks the download and keeps the strip's reading beside its mark")
        suite.expect(service.compactActivities == [NotchCompactActivity.keepAwake, NotchCompactActivity.downloads],
                     "the two activities the strip draws are listed in the order it draws them, the mark first")
        service.hasDownloadActivity = false
        suite.expect(service.compactActivity == .keepAwake
                     && service.compactActivityGeometry == service.geometry.compactTimerGeometry(
                        showsDownloads: false, wing: service.keepAwakeStripWing)
                     && service.surfaceSize == service.compactActivityGeometry.compactActivitySize,
                     "a running Keep Awake session takes the timer's wings in the closed island")
        service.geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1470, height: 956), safeAreaTop: 32,
                                         cameraWidth: 180, menuBarHeight: 32, compactSideRoom: 100)
        service.calendarStripWing = 66
        suite.expect(service.compactGeometry(for: .calendar, companion: .music).compactActivityWingWidth == 66
                     && service.compactGeometry(for: .calendar).compactActivityWingWidth == 72,
                     "an event beside music takes the wings its pair needs, and alone keeps room for its title")

        // A song's title never creates extra wings or shifts the closed capsule.
        let naming = Service()
        naming.geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1470, height: 956), safeAreaTop: 32,
                                        cameraWidth: 180, menuBarHeight: 32, compactSideRoom: 100)
        naming.modules = NotchSupport.modules(in: defaults)
        defaults.set(NotchIdleContent.music.rawValue, forKey: DefaultsKey.notchIdleContent)
        defaults.set(true, forKey: DefaultsKey.notchShowPlayingMusic)
        reader.playback = .init(isPlaying: true)
        let plainStrip = naming.surfaceSize
        suite.expect(naming.compactActivity == .music && naming.surfaceShift == 0,
                     "precondition: the music strip rests beside the camera with even wings")
        naming.namedMusicWings = NotchNoticeWings(leading: 180, trailing: 44)
        suite.expect(naming.namedMusicWings == nil && naming.surfaceSize == plainStrip && naming.surfaceShift == 0,
                     "track-title wings are ignored, keeping the normal artwork-and-bars capsule width")
        naming.hoverEmphasized = true
        suite.expect(naming.surfaceShift == 0,
                     "hover emphasis does not introduce a title-driven shift")
        naming.notice = notice
        suite.expect(naming.surfaceShift == naming.geometry.noticeShift(notice.wings(in: naming.geometry)),
                     "unrelated notices retain their own presentation geometry")
        naming.notice = nil
        naming.expanded = true
        suite.expect(naming.surfaceShift == 0, "the open island stays on the camera's centre")
        naming.expanded = false
        naming.hoverEmphasized = false
        suite.expect(naming.surfaceSize == plainStrip && naming.surfaceShift == 0,
                     "the music capsule keeps its normal width after other presentation states end")
        // A song paused from the strip's button stays while the pointer does.
        let pausedSong = NotchPlaybackContext(pid: 42, revision: UUID())
        reader.playback = .init(isPlaying: false, commandContext: pausedSong)
        suite.expect(naming.compactActivity == nil, "a paused song leaves the closed island as before")
        naming.musicStripHeldSong = pausedSong
        suite.expect(naming.compactActivity == .music && naming.surfaceSize == plainStrip,
                     "a song paused from the strip's button keeps its strip for the button to play it again")
        reader.playback = .init(isPlaying: false, track: .init(appPID: 42))
        suite.expect(naming.compactActivity == .music,
                     "a reading from the held song's player without its name keeps the strip")
        reader.playback = .init(isPlaying: false, commandContext: NotchPlaybackContext(pid: 43, revision: UUID()))
        suite.expect(naming.compactActivity == nil,
                     "another player's paused song, taking over as the held one's player quits, is not held")
        reader.playback = .init(isPlaying: false, track: .init(appPID: 43))
        suite.expect(naming.compactActivity == nil, "nor is a reading without a name from another player")
        reader.playback = nil
        suite.expect(naming.compactActivity == nil, "a player that quits takes its held song with it")
        naming.musicStripHeldSong = nil
        reader.playback = .init(isPlaying: true)

        // The companion takes the wings beside the camera only at rest.
        let resting = Service()
        resting.geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1470, height: 956), safeAreaTop: 32,
                                         cameraWidth: 180, menuBarHeight: 32, compactSideRoom: 100)
        defaults.set(NotchIdleContent.none.rawValue, forKey: DefaultsKey.notchIdleContent)
        let bare = resting.geometry.restingSize(showsContent: false)
        suite.expect(resting.surfaceSize == bare, "without the companion the bare island keeps to the camera")
        resting.mascotVisible = true
        suite.expect(resting.surfaceSize == resting.geometry.collapsed && resting.surfaceSize.width > bare.width,
                     "the resting companion opens both wings, so it sits beside the camera and never under it")
        resting.hasTimerActivity = true
        suite.expect(resting.surfaceSize == resting.compactActivityGeometry.compactActivitySize,
                     "an activity takes the island's room from the companion")
        resting.hasTimerActivity = false
        resting.geometry.compactSideRoom = 20
        suite.expect(resting.surfaceSize == resting.geometry.restingSize(showsContent: false),
                     "menus that leave no wings keep the companion out instead of under the camera")

        // The Command Bar inside the island takes its own size and closes with it.
        let bar = Service()
        bar.expanded = true
        bar.showingCommandBar = true
        suite.expect(bar.surfaceSize == bar.commandBarSurfaceSize, "the open island fits the Command Bar inside it")
        bar.collapse()
        suite.expect(!bar.showingCommandBar && !bar.expanded && bar.commandBarClosings == 1,
                     "closing the island closes the Command Bar inside it once")
        bar.collapse()
        suite.expect(bar.commandBarClosings == 1, "closing an island without the bar leaves the bar alone")
        bar.expanded = true
        bar.showingCommandBar = true
        bar.selected = .camera
        bar.modules = [.camera]
        bar.syncVisibleConsumers()
        suite.expect(!reader.running, "the bar covering a page keeps that page's readers stopped")

        // The page's players come from the Now Playing adapter's own list, which
        // the music reader fills. The page asks for no reader of its own, so the
        // watching decided here is the music reader's, and every player that
        // reports a track comes with it.

    }
}
