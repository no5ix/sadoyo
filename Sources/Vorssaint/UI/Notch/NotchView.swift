// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

struct NotchView: View {
    @ObservedObject var service: NotchService
    /// Drawn by a copy's window: the page this display was opened on, at the
    /// size that display's window presents, and with none of the island's own
    /// rest, notice, capture controls or fullscreen state. One page, on the one
    /// display whose island was opened; the windows themselves never move.
    var presentsPage: Bool = false
    /// The size a copy's window draws the page at, and nil for the island's own
    /// window, which measures its own surface.
    var pageSurfaceSize: CGSize? = nil
    /// The display whose window draws this view: the island's own window, and a
    /// copy's window on the display it was built for. A window never moves, so
    /// this answer is fixed for everything this window draws. Every page this
    /// view opens names it, and a secondary-click menu built here keeps naming
    /// it after the pointer has moved to another display.
    var hostDisplayID: CGDirectDisplayID? = nil
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var launcher = QuickLauncherService.shared
    @ObservedObject private var updates = UpdateService.shared
    @AppStorage(DefaultsKey.notchLiquidGlassEnabled) private var glass = false
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var text: NotchStrings { FeatureStrings.notch(l10n.language) }

    var body: some View {
        surface
            // An activity arriving over the resting companion fades in as the
            // companion fades out, and one ending fades back into it, instead
            // of cutting from one to the other in a frame. A song leaving has its
            // own departure. A companion that stays to react is drawn over the
            // new strip where it stood, so the swap under it is left
            // unanimated: two of it crossfading in one place would dim it.
            .transaction(value: service.compactActivity) { transaction in
                guard !reduceMotion, !service.mascotLingers else { return }
                let arrives = service.compactActivity != nil && service.mascotJustRested
                let leaves = service.compactActivity == nil && service.mascotAtRest
                    && service.departingMusic == nil && service.lingeringMusic == nil
                guard arrives || leaves else { return }
                transaction.animation = .easeInOut(duration: NotchMascotMotion.restCrossfade)
            }
            // Observe the complete replacement surface, not just selected
            // compact-strip branches. The departure mask may only be released
            // after this host's new root content has reached a layer commit.
            .background { restingSurfaceRenderProbe }
            .frame(width: surfaceSize.width, height: surfaceSize.height, alignment: .top)
            .foregroundStyle(.white)
            // The window server leaves SwiftUI content that ignores hit tests
            // out of its own hit test unless it is fully opaque. The backdrop
            // ignores them (allowsHitTesting(false) in NotchSurfaceBackground),
            // and open glass has no opaque black beneath it, so a click or a
            // wheel over empty glass would reach the window behind: the page
            // stops scrolling between cards and the island loses focus. A fill
            // too faint to see takes hit tests and keeps the surface in this
            // window, as the opaque black of a black island does.
            .background(shape.offset(x: service.surfaceShift).fill(Color.black.opacity(0.01)))
            .contentShape(shape.offset(x: service.surfaceShift))
            // The backdrop is a separate, non-interactive hosting view. Claim
            // empty space here so SwiftUI keeps the taps that land on it. This
            // draws nothing, so it does not hold a click in this window at the
            // window server; the fill above does.
            .onTapGesture { }
            .onChange(of: reduceTransparency) {
                DispatchQueue.main.async { service.refreshPresentation(animated: false) }
            }
            .onChange(of: contrast) {
                DispatchQueue.main.async { service.refreshPresentation(animated: false) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .environment(\.colorScheme, .dark)
            .environment(\.notchPresentation, true)
            .environment(\.notchPageDisplay, hostDisplay)
            .environment(\.notchGlassSurface, usesGlassSurface)
            .tint(.white)
            .accessibilityIdentifier("notch.surface")
    }

    private var usesGlassSurface: Bool {
#if compiler(>=6.2)
        if #available(macOS 26, *), glass, !reduceTransparency {
            // Resting wings, compact activities and small status notices keep
            // blending into the physical camera cutout.
            return service.usesGlassSurface
        }
#endif
        return false
    }

    /// The surface this window draws: the island measures its own, and a copy is
    /// drawn at the size its host presents it at.
    private var surfaceSize: CGSize { pageSurfaceSize ?? service.surfaceSize }

    /// The display this window stands on, and the display every page this view
    /// opens belongs to. A window is built for one display and never moves, so
    /// the answer is this view's own and never the primary display, the key
    /// window, or where the pointer happens to be.
    private var hostDisplay: CGDirectDisplayID { hostDisplayID ?? service.displayID ?? 0 }

    /// The island's menu, answered by this window's display. Built once per draw
    /// of the surface, so the items of a menu opened on this island keep this
    /// display for as long as that menu lives.
    private var islandActions: NotchIslandMenu { service.islandMenuActions(on: hostDisplay) }

    /// Whether this window draws the open page: the island's own window while the
    /// page belongs to its display, and a copy's window where the pointer opened
    /// the page on that display.
    private var showsPage: Bool { presentsPage || service.pageIsOnIslandDisplay }

    /// The geometry of the surface drawn: the island's own, and the display whose
    /// island was opened, for a copy's page.
    private var pageGeometry: NotchGeometry { presentsPage ? service.expandedGeometry : service.geometry }

    private var shape: NotchShape {
        NotchShape.island(height: surfaceSize.height, geometry: pageGeometry)
    }

    @ViewBuilder private var surface: some View {
        if service.fullscreenCompact {
            Color.clear.accessibilityHidden(true)
        } else if service.collapsing {
            // The page is closing: draw nothing but the backdrop's black.
            // The strip's activity arrives with the departure's reveal,
            // never inside the closing shape.
            Color.clear.accessibilityHidden(true)
        } else if let talkify = service.talkifyPresentation {
            // The HUD is the island's content while the island owns the shape.
            // During a departure it stays mounted, at rest, and rides out with
            // the closing spring.
            TalkifyHUDView(snapshot: talkify, liveState: service.talkifyLiveState,
                          housingHeight: max(service.geometry.stripHeight, service.geometry.safeContentTop),
                          surfaceWidth: service.talkifyHUDLayoutWidth,
                          isDeparting: service.isTalkifyDeparting)
        } else if let options = service.captureControls {
            if service.captureControlsCollapsed, floats {
                NotchCapsuleCaptureStrip(symbol: options.selectedTool.systemImageName, geometry: service.geometry,
                                         size: service.surfaceSize)
            } else if service.captureControlsCollapsed {
                HStack(spacing: 0) {
                    Image(systemName: options.selectedTool.systemImageName).frame(width: 28)
                    Color.clear.frame(width: service.geometry.cameraWidth)
                    Image(systemName: "chevron.down").frame(width: 28)
                }
                .font(.system(size: 10, weight: .semibold))
                .frame(maxHeight: .infinity)
                .accessibilityHidden(true)
            } else {
                NotchCaptureControlsView(options: options, service: service, layout: service.captureControlsLayout)
            }
        } else if showsPage {
            if service.showingCommandBar {
                commandBarPage
            } else {
                expanded
            }
        } else if service.dragPlaceholder {
            Group {
                if service.mascotOn {
                    // The companion stands by the hint and watches the file come.
                    HStack(spacing: 8) {
                        NotchMascotView(look: NotchMascotSupport.look(), size: 20, followsDrag: true)
                            .frame(width: 20, height: 20)
                            .accessibilityHidden(true)
                        Text(text.dropHint)
                    }
                } else {
                    Label(text.dropHint, systemImage: "tray.and.arrow.down")
                }
            }
                .font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(.white.opacity(0.24),
                                      style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .allowsHitTesting(false)
                }
                .padding(.horizontal, 18)
                .padding(.top, service.geometry.safeContentTop)
        } else if let notice = service.notice ?? (service.peeking ? nil : service.departingNotice) {
            if service.noticeExpanded, let content = notice.notification {
                NotchNotificationPreviewView(notice: notice, content: content, service: service)
                    .padding(.horizontal, NotchLayout.horizontalInset)
                    .padding(.top, service.geometry.safeContentTop)
                    .padding(.bottom, NotchLayout.bottomInset)
                    .frame(width: service.surfaceSize.width, height: service.surfaceSize.height, alignment: .top)
            } else {
                Button {
                    service.activateNotice(notice)
                } label: {
                    Group {
                        if floats {
                            // A departing notice keeps its own row while the capsule closes.
                            NotchCapsuleNoticeView(notice: notice, geometry: service.geometry,
                                                   size: service.notice == nil ? service.capsuleNoticeSurface(notice)
                                                       : service.surfaceSize)
                        } else {
                            NotchNoticeView(notice: notice, geometry: service.geometry, hidesMascot: service.mascotBridging)
                        }
                    }
                    // Beside a camera the notice reaches further toward its
                    // wider side, and takes clicks all the way to its end.
                    .contentShape(Rectangle().offset(x: floats ? 0
                        : service.geometry.noticeShift(notice.wings(in: service.geometry))))
                }
                // A floating capsule lights up under the pointer. Beside a
                // camera the wash would outline the housing, so the notch keeps
                // its notices plain, as its other strips are.
                .buttonStyle(NotchButtonStyle(cornerRadius: 14, lifts: false, highlights: floats))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(notice.accessibilityText)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { service.activateNotice(notice) }
                .accessibilityHint(text.open)
                .transition(.opacity)
            }
        } else if service.peeking {
            NotchPeekSurface(service: service, hostDisplayID: hostDisplayID)
        } else if let activity = service.stripContent.activity {
            // Hover grows the capsule around its strip, as it grows the
            // notch around its wings. Drawn at the grown size, a song's
            // cover and bars jumped out at once while the shape still grew.
            let strip = service.compactStripSize(for: activity, companion: service.stripContent.companion)
            activityStrip(activity, size: strip)
                .modifier(NotchMascotActivityVisit(service: service,
                                                   track: service.mascotTrack(overActivityStrip: strip),
                                                   ownStrip: true))
                .transition(companionSwap)
        } else if let departingMusic = service.departingMusic ?? service.lingeringMusic {
            Group {
                if floats { NotchCapsuleMusicStrip(service: service, snapshot: departingMusic) }
                else { NotchMusicStrip(service: service, snapshot: departingMusic) }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        } else if floats {
            NotchCapsuleRestingView(service: service, size: service.surfaceSize)
                .transition(companionSwap)
        } else {
            compact
                .transition(companionSwap)
        }
    }

    /// A collapse's reveal waits for this, so the page the island closed on is
    /// never what the mask comes off over. A copy's window draws a page of its
    /// own display, so its report says nothing about the window that carried
    /// the page: the service accepts a report only from the window and the
    /// departure generation this probe was mounted for.
    @ViewBuilder private var restingSurfaceRenderProbe: some View {
        if !showsPage, let generation = service.departureRevealGeneration {
            NotchRestingSurfaceRenderProbe { [weak service] in
                service?.restingSurfaceDidCommit(generation: generation, hostDisplayID: hostDisplayID)
            }
            .frame(width: 1, height: 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// The island floats as a capsule, whose strips run end to end.
    private var floats: Bool { service.geometry.floats }

    /// A strip and the companion at rest swap through black, where a
    /// crossfade would show it half faded over the strip's text.
    private var companionSwap: AnyTransition { service.mascotAtRest ? .notchFadeThrough : .opacity }

    /// `size` is the capsule's; a hanging strip keeps the camera's geometry.
    @ViewBuilder private func activityStrip(_ activity: NotchCompactActivity, size: CGSize) -> some View {
        if floats {
            switch activity {
            case .timer: NotchCapsuleTimerStrip(service: service, size: size)
            case .splash: NotchCapsuleSplashStrip(service: service, size: size)
            case .watch: NotchCapsuleWatchStrip(service: service, size: size)
            case .downloads: NotchCapsuleDownloadStrip(service: service, size: size)
            case .agents: NotchCapsuleAgentStrip(service: service, size: size)
            case .calendar: NotchCapsuleCalendarStrip(service: service, size: size)
            case .music: NotchCapsuleMusicStrip(service: service, size: size, interactive: true)
            case .keepAwake: NotchCapsuleKeepAwakeStrip(service: service, size: size)
            }
        } else {
            // Handed down, the wings stay as they were drawn while a strip
            // whose activity just ended leaves, instead of following the
            // service to an island with no activity, where they are empty.
            let geometry = service.compactActivityGeometry
            switch activity {
            case .timer: NotchTimerStrip(service: service, displayGeometry: geometry)
            case .splash: NotchSplashStrip(service: service, displayGeometry: geometry)
            case .watch: NotchWatchStrip(service: service, displayGeometry: geometry)
            case .downloads: NotchDownloadStrip(service: service, displayGeometry: geometry)
            case .agents: NotchAgentStrip(service: service, displayGeometry: geometry)
            case .calendar: NotchCalendarStrip(service: service, displayGeometry: geometry)
            case .music: NotchMusicStrip(service: service, displayGeometry: geometry, interactive: true)
            case .keepAwake: NotchKeepAwakeStrip(service: service, displayGeometry: geometry)
            }
        }
    }

    private var compact: some View { NotchRestingStrip(service: service) }

    /// The Command Bar in the open island: its field below the camera, its
    /// list below the field, and the island as tall as the two.
    private var commandBarPage: some View {
        CommandBarView(presentation: .island)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { service.updateCommandBarHeight($0) }
            .padding(.top, service.geometry.safeContentTop)
            .frame(width: service.surfaceSize.width, height: service.surfaceSize.height, alignment: .top)
    }

    private var showsDetail: Bool { service.showingAppPanel || service.selectedMetric != nil }

    /// The open island names no page. Its top row holds the page's own
    /// controls, beside the camera where they fit, as a phone's island wraps
    /// its camera, and the page takes the rest; the player wraps the camera
    /// itself. Pin, Settings and Close live in the island's menu, a secondary
    /// click away anywhere on it, and Settings on Command-Comma too.
    private var expanded: some View {
        let geometry = service.expandedGeometry
        let band = NotchBand(geometry: geometry, contentWidth: service.contentSize.width)
        let wraps = geometry.pageTop == .wrapsCamera
        return page
            .frame(width: service.contentSize.width, height: service.contentSize.height, alignment: .top)
            .clipShape(NotchPageClip(top: geometry.pageTopInset))
            // With no title on screen, VoiceOver still names the page.
            .accessibilityElement(children: .contain)
            .accessibilityLabel(pageName)
            // The island's own actions sit in its secondary-click menu, with
            // no button of their own in the row; VoiceOver lists them here.
            .accessibilityAction(named: service.pinned ? text.unpin : text.pin) { islandActions.togglePin() }
            .accessibilityAction(named: l10n.s.menuSettings) { islandActions.openSettings() }
            .accessibilityAction(named: text.collapse) { islandActions.collapse() }
            .padding(.top, geometry.pageTopInset - geometry.headerTopInset)
            .overlayPreferenceValue(NotchBandKey.self, alignment: .top) { items in
                if geometry.headerRowHeight > 0 {
                    bandRow(items, band: band, wraps: wraps)
                } else if let feedback = headerFeedback {
                    // With no row, the reading covers the page's top corner on
                    // the side a row would give it, for the moment it shows.
                    NotchExpandedLevelView(notice: feedback)
                        .padding(.horizontal, 10)
                        .frame(width: 170, height: 28)
                        .background(.black, in: Capsule())
                        .frame(maxWidth: .infinity, alignment: wraps ? .trailing : .leading)
                }
            }
            .environment(\.notchBand, band)
            .padding(.horizontal, NotchLayout.horizontalInset)
            .padding(.top, geometry.headerTopInset)
            .padding(.bottom, NotchLayout.bottomInset)
            .frame(width: service.expandedSize.width, height: service.expandedSize.height, alignment: .top)
            .contentShape(Rectangle())
            .contextMenu { islandMenu }
            // Opening the island makes its panel key, so Keyboard navigation would ring
            // the first control. Show the ring once keyboard input begins.
            .focusEffectDisabled(!service.showsKeyboardFocus)
            .onAppear { UpdateService.shared.checkIfStale() }
    }

    private var pageName: String {
        if service.showingSections { return text.sectionsTitle }
        if service.showsDashboard { return text.title }
        if showsDetail || service.modules.isEmpty { return service.detailTitle }
        return service.selected.title(l10n.language)
    }

    @ViewBuilder private var page: some View {
        if service.showingSections {
            NotchSectionsView(service: service)
        } else if service.showsDashboard {
            dashboard
        } else if scrollsVertically {
            ScrollView {
                content
                    // A detail measures itself before the page's frame, so the
                    // island is as tall as the reading it shows and a long one
                    // scrolls instead of losing its last row.
                    .onGeometryChange(for: CGFloat.self) { $0.size.height }
                    action: { service.updateDetailHeight($0) }
                    .frame(height: contentOverflows ? pageSize.height : nil)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.bottom, 4)
                    .contentShape(Rectangle())
            }
            .scrollIndicators(.automatic)
            .notchScrollEdgeFade()
        } else {
            content
        }
    }

    /// The island's one page. It scrolls only where the page measures taller
    /// than the display allows, which is the same question every page asks.
    @ViewBuilder private var dashboard: some View {
        if service.expandedScrolls {
            ScrollView {
                NotchDashboardView(service: service)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.bottom, 4)
                    .contentShape(Rectangle())
            }
            .scrollIndicators(.automatic)
            .notchScrollEdgeFade()
        } else {
            NotchDashboardView(service: service)
        }
    }

    /// The row: the island's way back or to the sections leads it, and an
    /// update or the pin ends it, around what the page puts there. A page
    /// that wraps the camera lays out the leading side itself. The pin is
    /// asked of the row and the row answers with nothing where the page does
    /// not carry it, so a page never keeps a mark's room it was not given.
    private func bandRow(_ items: NotchBandItems, band: NotchBand, wraps: Bool) -> some View {
        let feedback = headerFeedback
        // Across a full row the home page's levels fill the leading side, so
        // a reading takes the trailing end and they make room for it.
        let homeRow = !band.besideCamera && service.selected == .controls && !showsDetail
            && !service.showingSections && !service.modules.isEmpty
        let homeReading = homeRow
            ? NotchLayout.homeReadingWidth(levels: NotchSupport.controls().filter(\.isLevel).count, side: band.leadingRoom) : nil
        let side: HorizontalEdge = wraps || homeReading != nil ? .trailing : .leading
        let readingWidth = homeReading ?? (band.besideCamera ? band.side : min(band.side, 220))
        let makesRoom = homeReading != nil && feedback != nil
        // A level reading covers its side for the moment it shows; the
        // controls there stay mounted, so a search keeps its focus.
        return NotchBandRow(band: band, covered: feedback == nil ? nil : side) {
            if !wraps {
                bandLeading(band)
                items.leading
            }
        } trailing: {
            if makesRoom {
                Color.clear.frame(width: readingWidth)
            } else {
                // The island's own marks follow the page's controls while they
                // fit their side, never pushing them under the camera; the menu
                // offers the same actions either way.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { items.trailing; trailingSections(band); updateControl(band); pinMark }
                    HStack(spacing: 6) {
                        items.trailing; trailingSections(band)
                        NotchUpdateControl(action: islandActions.showUpdate, compact: true); pinMark
                    }
                    HStack(spacing: 6) { items.trailing; trailingSections(band); pinMark }
                    HStack(spacing: 6) { items.trailing; trailingSections(band) }
                }
            }
        }
        // The levels ease aside for the reading and back.
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: makesRoom)
        // The kept-open mark is inserted in this row, so the row is where its
        // coming out and going back are animated.
        .animation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.24), value: service.pinned)
        .overlay(alignment: side == .leading ? .leading : .trailing) {
            if let feedback {
                NotchExpandedLevelView(notice: feedback, showsDetail: readingWidth >= NotchLayout.levelReadingDetailWidth)
                    .frame(width: readingWidth)
            }
        }
        // Drawn here rather than in the page, the row's controls read the
        // island's language for their dates and numbers, as the page does.
        .environment(\.locale, l10n.language.formattingLocale())
    }

    /// A page that lays out its leading side itself ends its row with the
    /// way to the sections, after its own controls, where they fit together.
    @ViewBuilder private func trailingSections(_ band: NotchBand) -> some View {
        if band.trailingSectionsButton { NotchSectionsButton(action: { islandActions.openSections() }) }
    }

    private func updateControl(_ band: NotchBand) -> some View {
        NotchUpdateControl(action: islandActions.showUpdate, compact: band.besideCamera)
    }

    /// A kept-open island says so on the pages that carry the island's own
    /// marks, and one click lets it go. The dashboard is not one of them: its
    /// row is the page's sliders, its menu asks the keeping and the letting go,
    /// and the mark would sit in the corner of the page the island rests on.
    @ViewBuilder private var pinMark: some View {
        if NotchDashboardSupport.showsKeptOpenMark(pinned: service.pinned,
                                                   dashboard: service.showsDashboard) {
            NotchIconButton(symbol: "pin.fill", title: text.unpin, selected: true) { service.pinned = false }
                // The mark comes out of the corner it lands in and goes back the
                // way it came, so the keeping is seen to arrive and not painted.
                .transition(reduceMotion ? .opacity
                            : .scale(scale: 0.4, anchor: .topTrailing).combined(with: .opacity))
        }
    }

    private var updateOffered: Bool {
        if case .available = updates.state { return true }
        return false
    }

    @ViewBuilder private func bandLeading(_ band: NotchBand) -> some View {
        if service.showingSections {
            NotchIconButton(symbol: "chevron.left", title: l10n.s.obBack, action: { islandActions.openSections() })
            // Beside the camera the field takes the rest of its side.
            NotchSectionSearch(service: service, maximumFieldWidth: band.besideCamera ? .infinity : 150)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if showsDetail {
            NotchBandBackButton(title: service.detailTitle, action: service.goBack)
        } else if service.canReturnToDashboard {
            // A page opened from the dashboard's marks returns to the dashboard.
            // The sections the person just tapped their way out of are not the
            // destination's way back, so the grid's marks do not lead the row.
            NotchBandBackButton(title: service.selected.title(l10n.language), action: service.showDashboard)
        } else if band.sectionsButton {
            // Without the floating button, the sections stay one click away;
            // the row keeps it room before the page's own controls.
            NotchSectionsButton(action: { islandActions.openSections() })
        }
    }

    /// The island's own actions, on a secondary click anywhere a page has no
    /// menu of its own. The floating buttons and the keys reach them too.
    ///
    /// The actions are answered by the display whose island was clicked, named
    /// once when this menu is built. A menu outlives the pointer that opened it,
    /// so an item chosen after the pointer travelled to another display still
    /// opens its page here, on the island the menu was opened on.
    @ViewBuilder private var islandMenu: some View {
        let actions = islandActions
        if !service.modules.isEmpty {
            Button(action: actions.openSections) {
                Label(service.showingSections ? l10n.s.obBack : text.sectionsTitle, systemImage: "square.grid.2x2")
            }
        }
        Button(action: actions.togglePin) {
            Label(service.pinned ? text.unpin : text.pin, systemImage: service.pinned ? "pin.slash" : "pin")
        }
        Button(action: actions.openSettings) {
            Label(l10n.s.menuSettings, systemImage: "gearshape")
        }
        // An offer the row has no room for still reaches the island.
        if updateOffered {
            Button(action: actions.showUpdate) {
                Label(l10n.s.updateBannerAction, systemImage: "arrow.down.circle")
            }
        }
        Divider()
        Button(action: actions.collapse) {
            Label(text.collapse, systemImage: "chevron.up")
        }
    }

    /// The page's height: what the page's content measures, the island's chrome
    /// around it, and the display's 80% over both. Each page's shortest usable
    /// layout is a floor inside that shared rule (`NotchPageFloor`), not a
    /// height kept here, so no page is sized by a rule of its own and no fixed
    /// height overrides the content. The outer silhouette stays unchanged.
    private var pageSize: CGSize {
        service.contentSize
    }

    /// The page on screen measures taller than the island: it scrolls to its
    /// last row. A page that fits the display is drawn whole, with no scroller.
    private var contentOverflows: Bool { service.expandedScrolls }

    private var scrollsVertically: Bool {
        guard !service.showingAppPanel else { return false }
        return contentOverflows || service.selectedMetric != nil
            || (service.selected == .captures && service.captureContent != nil)
            || (service.selected == .tools && launcher.isEditing && launcher.activeUtility == nil)
    }

    private var headerFeedback: NotchNotice? {
        guard let notice = service.notice, notice.level != nil,
              [.volume, .brightness, .keyboardLight].contains(notice.event) else { return nil }
        // The home page shows its levels in the top row, or just below it,
        // where they already move with the key; a reading over one would only
        // repeat it. A level key's event shares its name with the level it moves.
        // Brightness moves there only while its slider shows the display the
        // key moved.
        if service.selected == .controls, !showsDetail, !service.showingSections, !service.modules.isEmpty,
           let level = NotchControlItem(rawValue: notice.event.rawValue),
           NotchSupport.controls().contains(level),
           level != .brightness || BrightnessService.shared.islandSliderShowsFocusedDisplay {
            return nil
        }
        return notice
    }

    @ViewBuilder private var content: some View {
        // A reading's detail page is the page the island draws, with the panel
        // open behind it or not: the menu bar's indicator of a reading and the
        // System page's card of the same reading land on one page, and the
        // panel is never the destination of a reading's own click.
        if NotchDashboardLayout.showsMetricDetail(metricSelected: service.selectedMetric != nil,
                                                  appPanel: service.showingAppPanel),
           let metric = service.selectedMetric {
            if metric == .fan {
                NotchFanControlView()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { service.updateFanDetailHeight($0) }
            } else {
                MetricDetailView(kind: metric)
            }
        } else if service.showingAppPanel {
            MenuPanelView(notchSize: pageSize)
        } else if service.modules.isEmpty {
            NotchEmptyView(symbol: "slider.horizontal.3", message: text.empty) {
                NotchPillButton(title: l10n.s.menuSettings, prominent: true, action: islandActions.openSettings)
            }
        } else {
            switch service.selected {
            case .timer: NotchTimerView(size: pageSize)
            case .camera:
                NotchCameraView(size: pageSize)
                    .notchBand(leading: { NotchCameraChooser() }, trailing: { NotchCameraStopButton() })
            case .notifications:
                NotchNotificationsView(size: pageSize)
                    .notchBand(trailing: { NotchClearNotificationsButton() })
            case .downloads: NotchDownloadsView(size: pageSize)
            case .calendar: NotchCalendarView(size: pageSize)
            case .controls: NotchControlsView(service: service, size: pageSize)
            case .mixer: NotchMixerView(size: pageSize)
            case .music: NotchMusicView(size: pageSize, extrasHeight: service.geometry.musicExtrasHeight)
            case .clipboard: NotchClipboardView(service: service, size: pageSize)
            case .captures:
                if let capture = service.captureContent {
                    // The capture's own toolbar takes a full row, below a camera.
                    capture.frame(maxWidth: .infinity)
                        .notchBand(trailing: { service.captureActions?.fixedSize() })
                } else {
                    RecentCapturesView(onClose: nil, notchSize: pageSize)
                        .notchBand(trailing: { NotchClearCapturesButton() })
                }
            case .files: NotchFilesView(service: service)
            case .system:
                NotchSystemView(size: pageSize) { service.showMetric($0, on: hostDisplay) }
            // The launcher hands the row its own controls, which a row set
            // here would replace.
            case .tools: QuickLauncherView(notchSize: pageSize)
            case .scratchpad: NotchScratchpadView(service: service)
            case .agents: NotchAgentsView(size: pageSize)
            case .watch: NotchWatchView(size: pageSize)
            case .splash: NotchSplashView(size: pageSize)
            }
        }
    }
}

/// Observes the history on its own, so a new capture does not redraw the island.
struct NotchClearCapturesButton: View {
    @ObservedObject private var history = RecentCaptureService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        NotchIconButton(symbol: "trash", title: FeatureStrings.recentCaptures(l10n.language).clear,
                        action: RecentCapturesView.confirmClearAboveIsland)
            .disabled(RecentCapturesView.visible(history.entries).isEmpty)
    }
}

/// Read-only RPM telemetry stays available when the protected fan helper fails.
private struct NotchFanControlView: View {
    @ObservedObject private var monitor = SystemMonitor.shared

    var body: some View {
        FanControlSection(collapsible: false, fallbackFanSpeeds: monitor.snapshot.fanSpeeds)
    }
}

/// The charge the closed island rests with, beside a camera or in the capsule.
enum NotchRestingBattery {
    /// Both halves of the charge turn amber, then red, together as it runs low.
    static func tint(for power: PowerReading, tint: Bool, threshold: Int,
                     early: Bool, earlyThreshold: Int) -> Color {
        switch NotchSupport.batteryWarning(percent: power.chargePercent,
                                           externalConnected: power.externalConnected,
                                           tint: tint, threshold: threshold,
                                           early: early, earlyThreshold: earlyThreshold) {
        case .low: return .red
        case .early: return .orange
        case .none: return .white.opacity(0.9)
        }
    }

    /// The icon empties with the charge, as the menu bar's does.
    static func symbol(for power: PowerReading) -> String {
        BatteryPowerSupport.menuBarSymbol(percent: power.chargePercent ?? 100,
                                          isCharging: power.isCharging,
                                          externalConnected: power.externalConnected)
    }
}

/// The closed island at rest beside a camera: the wings with the charge,
/// the song or the AI allowance the person chose, when the menus leave room.
/// The companion rests in a wing when nothing else is there, and walks
/// through on its visits.
struct NotchRestingStrip: View {
    @ObservedObject var service: NotchService
    /// Another display's strip, when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil
    @ObservedObject private var music = NotchMusicService.shared
    @AppStorage(DefaultsKey.notchLowBatteryTint) private var lowBatteryTint = false
    @AppStorage(DefaultsKey.notchLowBatteryThreshold) private var lowBatteryThreshold = NotchSupport.defaultLowBatteryThreshold
    @AppStorage(DefaultsKey.notchLowBatteryEarly) private var earlyBatteryWarning = false
    @AppStorage(DefaultsKey.notchLowBatteryEarlyThreshold) private var earlyBatteryThreshold = NotchSupport.defaultEarlyBatteryThreshold
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var geometry: NotchGeometry { displayGeometry ?? service.geometry }

    private var batteryTint: Color {
        NotchRestingBattery.tint(for: service.power, tint: lowBatteryTint, threshold: lowBatteryThreshold,
                                 early: earlyBatteryWarning, earlyThreshold: earlyBatteryThreshold)
    }

    private var batterySymbol: String { NotchRestingBattery.symbol(for: service.power) }

    /// Centre battery content inside the wing's visible area, past its curved shoulder.
    private var restingBatteryInset: CGFloat {
        // Leave enough of the 44-point wing for the full 100% label at every height.
        min(16, NotchLayout.shoulder(height: geometry.stripHeight) + NotchLayout.compactEdgeGap)
    }

    /// A visit walks over what the island rests with, which steps aside
    /// meanwhile. Reacting in its own wing, it takes only that one, as over
    /// an activity, and the other side stays in view.
    private func wingStepsAside(_ side: NotchMascotSide) -> Bool {
        guard service.mascotStepsAside, !service.mascotAtRest else { return false }
        return service.mascotVisit?.kind.takesOnlyItsWing != true || side == service.mascotSide
    }

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                if service.idleContent != .none, geometry.restingWingWidth > 0 {
                    // Each wing keeps its width even when it has nothing to
                    // show, or the other one slides toward the camera.
                    ZStack(alignment: .trailing) {
                        Color.clear
                        switch service.idleContent {
                        case .music:
                            if let artwork = music.artwork {
                                Image(nsImage: artwork).resizable().scaledToFill()
                                    .frame(width: min(22, geometry.stripHeight - 6), height: min(22, geometry.stripHeight - 6))
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                            }
                        case .battery:
                            Image(systemName: batterySymbol).font(.system(size: 12))
                                .foregroundStyle(batteryTint)
                                .padding(.leading, restingBatteryInset)
                        case .agents:
                            NotchAgentRestingWing(leading: true)
                                .padding(.leading, restingBatteryInset)
                        case .none: EmptyView()
                        }
                    }
                    .frame(width: geometry.restingWingWidth)
                    .opacity(wingStepsAside(.left) ? 0 : 1)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: wingStepsAside(.left))
                    Color.clear.frame(width: geometry.cameraWidth)
                    ZStack(alignment: .leading) {
                        Color.clear
                        switch service.idleContent {
                        case .music:
                            if music.playback?.isPlaying == true {
                                NotchLiveEqualizerBars(bars: 3, barWidth: 2, height: 11,
                                                       tint: music.artworkTint?.color ?? .white)
                            }
                        case .battery:
                            if let percent = service.power.chargePercent {
                                Text("\(percent)%").font(.system(size: 9, weight: .medium)).monospacedDigit()
                                    .foregroundStyle(batteryTint)
                                    .lineLimit(1)
                                    .padding(.trailing, restingBatteryInset)
                            }
                        case .agents:
                            NotchAgentRestingWing(leading: false)
                                .padding(.trailing, restingBatteryInset)
                        case .none: EmptyView()
                        }
                    }
                    .frame(width: geometry.restingWingWidth)
                    .opacity(wingStepsAside(.right) ? 0 : 1)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: wingStepsAside(.right))
                } else { Color.clear }
            }
            if service.mascotShows(on: geometry) {
                NotchMascotTrackView(look: NotchMascotSupport.look(),
                                     track: NotchMascotSupport.track(stripWidth: geometry.collapsed.width,
                                                                     stripHeight: geometry.stripHeight,
                                                                     wing: geometry.restingWingWidth,
                                                                     cameraWidth: geometry.cameraWidth, floats: false,
                                                                     bodyHeight: geometry.stripBodyHeight,
                                                                     side: service.mascotSide),
                                     rests: service.mascotAtRest, visit: service.mascotVisit,
                                     mood: service.mascotRestingMood, reaction: service.mascotReaction,
                                     yieldsToActivities: true)
                    .frame(width: geometry.collapsed.width, height: geometry.stripHeight)
                    // The window's own layer shows it while the island closes around it.
                    .opacity(service.mascotBridging && displayGeometry == nil ? 0 : 1)
                    .animation(nil, value: service.mascotBridging)
                    .allowsHitTesting(false)
            }
        }
        .foregroundStyle(.white.opacity(0.9))
        // The strip stays in its band at the top: hover grows the island
        // around it, and centring it in the taller shape dropped it half
        // the growth in one frame.
        .frame(height: geometry.stripHeight)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .accessibilityHidden(true)
    }
}

struct NotchShape: Shape {
    var attached: Bool
    var radius: CGFloat
    /// A capsule floating this far inside the top and bottom of the rect,
    /// with its own corners, instead of the outline hanging from the edge.
    var floatingGap: CGFloat? = nil
    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    /// The island's outline at a surface of `height`, as its display draws it.
    static func island(height: CGFloat, geometry: NotchGeometry) -> NotchShape {
        NotchShape(attached: true, radius: NotchLayout.surfaceRadius(height: height), floatingGap: geometry.floatingGap)
    }

    func path(in rect: CGRect) -> Path {
        guard attached else { return Path(roundedRect: rect, cornerRadius: radius) }
        if let floatingGap { return Path(NotchLayout.capsulePath(in: rect, gap: floatingGap)) }
        let shoulder = NotchLayout.shoulder(height: rect.height)
        let bottom = min(radius, rect.height / 2, (rect.width - shoulder * 2) / 2)
        let tangent: CGFloat = 0.55228475
        var path = Path()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: rect.width, y: 0))
        path.addCurve(to: CGPoint(x: rect.width - shoulder, y: shoulder),
                      control1: CGPoint(x: rect.width - shoulder * tangent, y: 0),
                      control2: CGPoint(x: rect.width - shoulder, y: shoulder * (1 - tangent)))
        path.addLine(to: CGPoint(x: rect.width - shoulder, y: rect.height - bottom))
        path.addCurve(to: CGPoint(x: rect.width - shoulder - bottom, y: rect.height),
                      control1: CGPoint(x: rect.width - shoulder, y: rect.height - bottom * (1 - tangent)),
                      control2: CGPoint(x: rect.width - shoulder - bottom * (1 - tangent), y: rect.height))
        path.addLine(to: CGPoint(x: shoulder + bottom, y: rect.height))
        path.addCurve(to: CGPoint(x: shoulder, y: rect.height - bottom),
                      control1: CGPoint(x: shoulder + bottom * (1 - tangent), y: rect.height),
                      control2: CGPoint(x: shoulder, y: rect.height - bottom * (1 - tangent)))
        path.addLine(to: CGPoint(x: shoulder, y: shoulder))
        path.addCurve(to: .zero,
                      control1: CGPoint(x: shoulder, y: shoulder * (1 - tangent)),
                      control2: CGPoint(x: shoulder * tangent, y: 0))
        path.closeSubpath()
        return path
    }
}

/// A SwiftUI lifecycle callback only says that a view entered the hierarchy.
/// This AppKit-backed sentinel asks for a layer update and acknowledges the
/// resting surface after AppKit has updated its layer, rather than onAppear.
struct NotchRestingSurfaceRenderProbe: NSViewRepresentable {
    let didRender: () -> Void

    func makeNSView(context: Context) -> NotchRestingSurfaceRenderProbeView {
        let view = NotchRestingSurfaceRenderProbeView(frame: .zero)
        view.didRender = didRender
        return view
    }

    func updateNSView(_ view: NotchRestingSurfaceRenderProbeView, context: Context) {
        view.didRender = didRender
        view.needsDisplay = true
    }
}

final class NotchRestingSurfaceRenderProbeView: NSView {
    var didRender: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        super.updateLayer()
        let didRender = didRender
        // updateLayer runs before Core Animation commits the hosting tree.
        // Releasing the departure mask from a plain main-queue hop can expose
        // the previous SwiftUI page for one frame. A transaction completion
        // acknowledges the committed layer tree instead.
        CATransaction.setCompletionBlock {
            DispatchQueue.main.async { didRender?() }
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

extension NotchModule: PanelOrderItem {
    func title(_ language: AppLanguage) -> String {
        switch self {
        case .timer: return FeatureStrings.notchActivities(language).timer
        case .camera: return FeatureStrings.notchActivities(language).camera
        case .notifications: return FeatureStrings.notchNotifications(language).title
        case .downloads: return FeatureStrings.notchFiles(language).downloadsTitle
        case .calendar: return FeatureStrings.notchCalendar(language).title
        case .controls: return FeatureStrings.notch(language).controls
        case .mixer: return Strings.localized(language).mixerSection
        case .music: return FeatureStrings.radialMenu(language).mediaNowPlaying
        case .clipboard: return FeatureStrings.clipboard(language).title
        case .captures: return FeatureStrings.recentCaptures(language).title
        case .files: return FeatureStrings.notch(language).files
        case .system: return FeatureStrings.notch(language).system
        case .tools: return FeatureStrings.notch(language).tools
        case .scratchpad: return FeatureStrings.scratchpad(language).pageTitle
        case .agents: return FeatureStrings.notchAgents(language).title
        case .watch: return FeatureStrings.notchWatch(language).title
        case .splash: return FeatureStrings.notchSplash(language).title
        }
    }
}

/// A page may draw into the island's own margins and behind its header, which
/// the silhouette already bounds: the artwork's halo and hover growth fade out
/// there instead of ending at a hard edge. The header stays above the page.
private struct NotchPageClip: Shape {
    /// From the top of the page to the top of the island.
    let top: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX - NotchLayout.horizontalInset, y: rect.minY - top,
                    width: rect.width + NotchLayout.horizontalInset * 2,
                    height: rect.height + top + NotchLayout.bottomInset))
    }
}

/// The peek a hover asks for: the page the pointer is reaching for, named, with
/// the one control that opens it.
///
/// The island's own window and a copy's window draw the same peek, because a
/// copy is an island of its own on its own display. The display is named by the
/// window that draws the peek, so a copy's peek opens its sections and its page
/// on that copy's display, as every other page that window opens does. The
/// geometry is the display's own too: a copy on a display with no camera, and
/// its own menu bar, sits at that display's top and not at the island's.
struct NotchPeekSurface: View {
    @ObservedObject var service: NotchService
    /// The display whose island peeks, and the display every page this peek
    /// opens belongs to. Nil is the island's own window.
    var hostDisplayID: CGDirectDisplayID? = nil
    /// The surface this peek is drawn in: the island's own geometry, and the
    /// display whose copy peeks.
    var surfaceGeometry: NotchGeometry? = nil
    @ObservedObject private var l10n = L10n.shared
    private var text: NotchStrings { FeatureStrings.notch(l10n.language) }
    private var hostDisplay: CGDirectDisplayID { hostDisplayID ?? service.displayID ?? 0 }
    private var geometry: NotchGeometry { surfaceGeometry ?? service.geometry }

    private var navigationTitle: String {
        let destination = service.reopeningDestination
        return destination.appPanel || destination.sections
            ? text.sectionsTitle : destination.module.title(l10n.language)
    }

    /// The page's name and the way to its gallery. The menu is built for this
    /// window's display, where that answer is known, so a peek on a copy keeps
    /// its display after the pointer has travelled.
    private var navigation: some View {
        Button(action: { service.islandMenuActions(on: hostDisplay).openSections() }) {
            HStack(spacing: 9) {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                Text(navigationTitle)
                    .font(.system(size: 16, weight: .semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .frame(height: NotchLayout.navigationHeight)
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 12, lifts: false))
        .accessibilityLabel(text.switchSection)
        .accessibilityValue(navigationTitle)
        .accessibilityIdentifier("notch.navigation")
        .help(text.switchSection + "  ⌘K")
    }

    var body: some View {
        HStack {
            navigation
            Spacer(minLength: 8)
            NotchIconButton(symbol: "chevron.down", title: text.open) { service.open(on: hostDisplay) }
        }
        .padding(.horizontal, NotchLayout.horizontalInset).padding(.top, geometry.safeContentTop)
    }
}
