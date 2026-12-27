// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics
import Foundation
import SwiftUI

/// One part of the island's one-page dashboard.
///
/// The open island shows these parts together instead of one page at a time:
/// the levels, the month, the readings, and the things that are running. A part
/// is a section of one surface, not a destination, so a song starting does not
/// replace the dashboard any more than a slider moving does.
///
/// The order is the page's, and it is fixed: the month first, the readings
/// under it, and every running activity below them both. The month and the
/// readings keep their places when an activity starts or stops, and
/// `allCases` and `sections` say so without the page being drawn.
///
/// The page draws no headings. Each section is known by the shape it is made
/// of — the sliders, the grid of days, the tiles, the cards — and a section's
/// name is spoken, not printed: it is the accessibility label of its content.
enum NotchDashboardSection: String, CaseIterable, Identifiable {
    case quickControls
    case calendar
    case systemMonitoring
    case liveActivities

    var id: String { rawValue }

    /// The name of the section, used to label its content for the screen
    /// reader.
    func title(_ language: AppLanguage) -> String {
        let strings = FeatureStrings.notch(language)
        switch self {
        case .quickControls: return strings.quickControlsTitle
        // The calendar's name is the section page's own, so the card on the
        // page and the page it opens answer to one word.
        case .calendar: return NotchModule.calendar.title(language)
        case .systemMonitoring: return strings.systemMonitoringTitle
        case .liveActivities: return strings.liveActivitiesTitle
        }
    }
}

/// A card inside the Live Activities section.
///
/// A player is a card of its own, named by the process that plays, so two
/// players at once are two cards and neither is the other's owner. The timer
/// is the section's other kind of card and keeps its own place.
enum NotchDashboardActivity: Hashable, Identifiable {
    case player(id: Int)
    case timer
    /// A Splash session being read, whose card is the four readings.
    case splash

    var id: String {
        switch self {
        case .player(let id): return "player.\(id)"
        case .timer: return "timer"
        case .splash: return "splash"
        }
    }
}

/// The marks a timer card offers, in the row order the page draws them.
enum NotchDashboardTimerControl: Equatable {
    case reset
    case pause
    case close
}

/// What one monitoring tile stands for. Kept apart from `MetricDetailKind`,
/// which lives with the panel's detail views, so the dashboard's composition
/// can be compiled and tested without them.
enum NotchDashboardMetric: String, CaseIterable, Identifiable {
    case cpu, gpu, memory, battery, network, disk, power, fan, devices

    var id: String { rawValue }

    /// The detail a tile opens, spelled as the panel spells it. `devices`
    /// opens the connected devices detail, and Fan Control keeps its own name.
    var detailID: String { self == .devices ? "connectedDevices" : rawValue }
}

/// The dashboard's measurements, in points, shared by the page, the island's
/// size and the tests that check the size agrees with the page.
///
/// The page is the island's black surface with shapes on it: the sliders, each
/// activity in a card of its own, the monitoring tiles in four columns, the
/// sections as circles. Nothing is framed by a heading and no shape is nested
/// in a card of its own, which is what keeps a page of eight tiles and seven
/// circles from reading as one flat panel.
enum NotchDashboardLayout {
    /// A card of the page's own charcoal: the island's black under this much
    /// white, with the corners that make it one shape.
    static let cornerRadius: CGFloat = 12
    static let fillOpacity = 0.10
    /// The gap between sections, and between the cards of one section.
    static let sectionSpacing: CGFloat = 10
    static let cardSpacing: CGFloat = 8
    /// The page reads at this width at every preset, and narrows when a preset
    /// on a small display offers less.
    static let naturalContentWidth: CGFloat = 568
    /// The players one page carries, the one in effect among them.
    static let maxPlayers: Int = 4

    /// A card command must not make its own player disappear merely because
    /// automatic playback selection moves to another player. Keep the page's
    /// current primary while that process still reports a recording; once it
    /// no longer does, automatic selection takes over again.
    static func primaryPlayerID(retainedPID: Int32?, automaticPID: Int32?,
                                sources: [NotchPlaybackSource]) -> Int32? {
        guard let retainedPID, retainedPID > 0,
              sources.contains(where: { $0.pid == retainedPID && $0.hasTrack }) else {
            return automaticPID
        }
        return retainedPID
    }

    /// A paused primary can briefly disappear from MediaRemote's source list.
    /// Keep its last known card while its process is still alive, and mark that
    /// snapshot paused. A fresh track reading always replaces the snapshot.
    static func dashboardSources(current: [NotchPlaybackSource],
                                 retainedPrimary: NotchPlaybackSource?,
                                 primaryIsRunning: Bool) -> [NotchPlaybackSource] {
        guard primaryIsRunning, let retainedPrimary else { return current }
        var result = current
        if let index = result.firstIndex(where: { $0.pid == retainedPrimary.pid }) {
            if result[index].hasTrack { return result.sorted { $0.pid < $1.pid } }
            var retained = retainedPrimary
            retained.isPlaying = false
            result[index] = retained
        } else {
            var retained = retainedPrimary
            retained.isPlaying = false
            result.append(retained)
        }
        return result.sorted { $0.pid < $1.pid }
    }

    // MARK: Quick Controls

    /// The levels sit in the island's top row, beside the camera where the
    /// camera is, as the Controls page puts them there: the first at the row's
    /// leading edge and the last at its trailing edge. The row is the island's
    /// own header, so its height is the header's and not one of the page's.
    static let quickControlsHeight: CGFloat = 28
    static let quickControlsSpacing: CGFloat = 14
    /// A level's bar is narrow: the row is a control, not a meter to read. The
    /// mark that leads it keeps the width the mute button and the sun have, and
    /// the chooser that picks the output or the display keeps the chevron's.
    static let quickControlBarWidth: CGFloat = 122
    /// A narrow row shortens the bar before it drops the chooser, which is how
    /// an output is picked and a display chosen from the top of the island.
    static let quickControlBarMinimumWidth: CGFloat = 56
    static let quickControlMarkWidth: CGFloat = 18
    static let quickControlChooserWidth: CGFloat = 16
    /// The parts of one level, with the gaps the Controls page keeps between them.
    static var quickControlNaturalWidth: CGFloat {
        quickControlMarkWidth + 6 + quickControlBarWidth + 6 + quickControlChooserWidth
    }
    static var quickControlMinimumWidth: CGFloat {
        quickControlMarkWidth + 6 + quickControlBarMinimumWidth + 6 + quickControlChooserWidth
    }

    /// A row of levels is the page's top only when the Mac has a level to show:
    /// with every level hidden the island keeps its bare top, as it did.
    static func showsLevelRow(levels: Int) -> Bool { levels > 0 }

    // MARK: Calendar

    /// The month's grid at its shortest rows, the Calendar page's own grid, and
    /// the day's appointments read beside it. Six weeks and the names of the
    /// weekdays is what the grid needs; keeping it at that leaves the island
    /// room for the players, the readings and the sections below it.
    static let calendarGridHeight: CGFloat = NotchDashboardLayout.calendarMonthMinimumHeight
    /// Six weeks of days above the names of the weekdays: the shortest grid the
    /// Calendar page draws itself, so the card's grid is the page's grid and not
    /// a squashed copy of it.
    static let calendarMonthMinimumHeight: CGFloat = 110
    /// A week of days, not the page's whole width: the appointments of the day
    /// take the rest of the card.
    static let calendarGridWidth: CGFloat = 176
    static let calendarColumnSpacing: CGFloat = 14
    static let calendarHeaderHeight: CGFloat = 16
    static let calendarHeaderGap: CGFloat = 4
    /// The mark before the month's name, at the size the Calendar page's header
    /// wears a mark, so the card's month and the page's month lead alike.
    static let calendarMarkSize: CGFloat = 10.5
    /// The section's mark is the card's way to the Calendar page, so it is a
    /// button's own box: as tall as the header's row and as wide as the card's
    /// other marks, so the click that opens the page can be aimed at and is
    /// never the click that picks a day.
    static var calendarMarkSide: CGFloat { calendarOpenMarkSide }
    /// Room kept at both edges of the month's name for the marks that ride the
    /// header's trailing edge: three of them, at the mark's own width and one
    /// gap. The name is centred, so the room is kept on both sides, and the
    /// month never sits under the marks.
    static var calendarHeaderTitleInset: CGFloat { calendarOpenMarkSide * 3 + 2 * 2 }
    /// The mark that opens Calendar itself, in the card's corner: a button's
    /// own box, so the click that opens the app is not the click that picks a
    /// day, and the mark is big enough to be aimed at.
    static let calendarOpenMarkSide: CGFloat = 18
    /// The card's edge to its content, the same on every side: the month's grid
    /// and the day's appointments sit the same distance from the card's outline.
    static let calendarCardPadding: CGFloat = 8
    /// The card's two columns, at the width the card is drawn at: the calendar's
    /// half, the appointments' half, and where the divider stands.
    ///
    /// The two halves are equal by construction and the divider is one point at
    /// their join, so the divider's leading edge is `(cardWidth - 1) / 2` at
    /// every width - the card's own centre. Nothing the month's name, the
    /// navigation marks, or a day's appointments say can move it, because the
    /// panes are measured from the card and not from what is put in them.
    static func calendarColumns(cardWidth: CGFloat) -> (left: CGFloat, right: CGFloat, divider: CGFloat) {
        let ground = max(0, cardWidth - calendarCardPadding * 2 - 1 - calendarColumnSpacing * 2)
        let half = ground / 2
        // The divider is one point wide, so its centre is half a point past the
        // ground it sits on: the card's centre to the point.
        return (half, half, calendarCardPadding + half + calendarColumnSpacing + 0.5)
    }
    /// The card is as tall as what it holds: the edge, the month's name, the
    /// grid, and the edge again. Nothing is left empty at the bottom, and
    /// nothing of the grid is cut off at the last week.
    static var calendarCardHeight: CGFloat {
        calendarCardPadding * 2 + calendarHeaderHeight + calendarHeaderGap + calendarGridHeight
    }

    // MARK: Live Activities

    /// The player in effect carries its cover, its title, its position and its
    /// transport, so its card is the tall one.
    static let activityCardHeight: CGFloat = 75
    static let activityArtwork: CGFloat = 44
    /// Every player's card carries its own cover, its own title and artist, its
    /// own position and its own transport, so every card is as tall as the first
    /// - only its type is smaller. Two players are two cards of one height, and
    /// the page asks the island for the height they all need.
    static let playerCardHeight: CGFloat = activityCardHeight
    /// The card's edge to its content, on every side alike. The timer's card is
    /// as tall as its clock, so its top edge is as far from its words as its
    /// leading edge is, and a card of one line is not padded at the top.
    static let activityCardPadding: CGFloat = 10
    /// A card that carries one line of its own, with the edge on every side.
    ///
    /// The timer's card is as tall as the tallest mark in its row, and the row
    /// is a clock and three round marks of `timerControlSide`: measured to that,
    /// and not to the artwork of a player's card, so the page asks for the height
    /// the card draws. A tile measured taller than it draws leaves the page
    /// four points of empty ground that settle after the card has gone, which is
    /// a collapse the person sees as a second one.
    static var timerCardHeight: CGFloat { activityCardPadding * 2 + timerControlSide }
    /// How a card of this section comes and goes.
    ///
    /// One movement, and one movement only. The cards and the page's height are
    /// animated by the spring the window's sides are drawn with - the shrinking
    /// spring when a card leaves, the growing spring when one arrives - so the
    /// card going and the page taking its ground are one event on the screen and
    /// not a card leaving followed by a collapse.
    static let cardTransitionOffset: CGFloat = -6

    /// How far a departing card is carried: nowhere.
    ///
    /// The mark a person clicks to end a card sits in that card's corner, and a
    /// card carried off the page carries its corner mark with it a moment before
    /// the card is gone. A departing card is faded where it stands, and the
    /// ground it occupied is taken by the section's height spring, so the mark
    /// stays exactly in the place it was clicked in and the card, the section
    /// and the page's height are one movement.
    static let cardRemovalOffset: CGFloat = 0

    /// The motion of the section, asked of the page's own springs: the height
    /// the page is shrinking to moves at the island's shrinking-height spring,
    /// and a page growing at its growing-height spring, without a swing of its
    /// own - a swing is the second movement the page must not have.
    static func cardMotion(grew: Bool) -> Animation {
        grew ? .spring(duration: NotchMotion.growingHeight.duration, bounce: 0)
            : .spring(duration: NotchMotion.shrinkingHeight.duration, bounce: 0)
    }

    /// The transition of one activity card, which is not the same movement
    /// going and coming.
    ///
    /// A card arriving is carried the short way into its place, because the page
    /// is growing at the same moment and a card that appears with the page's edge
    /// reads as one event. A card leaving is faded in the place it stands in.
    ///
    /// With motion reduced, both ways are the fade, and nothing is carried.
    static func cardTransition(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity
            : .asymmetric(insertion: .offset(y: cardTransitionOffset).combined(with: .opacity),
                          removal: .offset(y: cardRemovalOffset).combined(with: .opacity))
    }
    /// The timer card's two controls are one control: the same box, the same
    /// circle, the same place in the row. The pause is filled with the timer's
    /// colour because it holds the session; the close is quiet and lights that
    /// same circle when the pointer is on it. The circle is the button: its
    /// plate, its highlight and its hit area are all of it, as on the player's
    /// transport, so the close of a card is the pause's equal in every way.
    static let timerControlSide: CGFloat = 28
    static var timerControlCorner: CGFloat { timerControlSide / 2 }
    static let timerControlGap: CGFloat = 8

    /// The marks a timer card offers, in their row order: reset first, then the
    /// mark that holds the clock, then the close that ends the session. A
    /// countdown can be started again; a Pomodoro cycle and a stopwatch keep the
    /// two marks they have always had, because a Pomodoro's phases are started
    /// by the user and a stopwatch has no length to restore.
    static func timerCardControls(countdown: Bool) -> [NotchDashboardTimerControl] {
        countdown ? [.reset, .pause, .close] : [.pause, .close]
    }
    /// A player card's transport: three marks of the size the primary card's
    /// compact transport uses, in the same circle, so a player's row and the
    /// player above it read as the same control.
    static let transportMarkSide: CGFloat = 22
    static var transportCorner: CGFloat { transportMarkSide / 2 }
    /// The three marks sit in a row of their own, at one gap, on every card.
    static let transportSpacing: CGFloat = 6
    /// The mark of the app that plays, and the shape it is a button of: the
    /// artwork of the player in effect and the icon of the others are both a
    /// way to that app.
    static let appMarkSide: CGFloat = 26
    static let appMarkCorner: CGFloat = 6

    // MARK: System Monitoring

    /// A card's own height is its mark, its figures, and the line of what it
    /// has measured. The tile is measured to the drawing, and not a point
    /// taller: the page's height is computed from this number and the page
    /// draws cards of this number, so a card that measured one height and drew
    /// another would leave the page settling after it arrived.
    static let metricColumns: Int = 3
    static let metricTileHeight: CGFloat = 68
    static let metricSpacing: CGFloat = 8
    /// The tile's edge to its reading, the same on every side.
    static let metricTilePadding: CGFloat = 8
    /// The line a tile's measurements draw, under its figures.
    static let metricChartHeight: CGFloat = 20
    /// The dashboard's grid is always the six cards, and so is always two rows
    /// of three. A reading the machine does not have is drawn as missing in the
    /// card that stands for it; the grid does not thin and re-form with the
    /// weather, which is what the page's fixed height is measured for.
    static var dashboardTileCount: Int { NotchDashboardCards.metrics.count }
    static var dashboardRows: Int { metricRows(tiles: dashboardTileCount, columns: metricColumns) }

    /// The gap between the page's sections is the page's own; the cards inside
    /// a section sit closer, so a section reads as one group.
    static func stackHeight(_ cards: Int, cardHeight: CGFloat, spacing: CGFloat) -> CGFloat {
        guard cards > 0 else { return 0 }
        return CGFloat(cards) * cardHeight + CGFloat(cards - 1) * spacing
    }

    /// Rows of a grid of `tileHeight` cells with `spacing` between the rows.
    static func gridHeight(rows: Int, tileHeight: CGFloat, spacing: CGFloat) -> CGFloat {
        stackHeight(rows, cardHeight: tileHeight, spacing: spacing)
    }

    /// The metrics grid at its columns: three tiles in a row, two rows for the
    /// six readings the page shows.
    static func metricsHeight(tiles: Int, columns: Int = metricColumns) -> CGFloat {
        gridHeight(rows: metricRows(tiles: tiles, columns: columns),
                   tileHeight: metricTileHeight, spacing: metricSpacing)
    }

    static func metricRows(tiles: Int, columns: Int = metricColumns) -> Int {
        guard tiles > 0 else { return 0 }
        let capacity = max(1, columns)
        return (tiles + capacity - 1) / capacity
    }

    /// The tiles split into rows, read left to right. The last row keeps its
    /// tiles at the width of the others and leaves the rest of the row empty,
    /// so an odd number of readings does not stretch a tile across the grid.
    static func metricRowRanges(tiles: Int, columns: Int = metricColumns) -> [Range<Int>] {
        guard tiles > 0 else { return [] }
        let capacity = max(1, columns)
        return (0..<metricRows(tiles: tiles, columns: capacity)).map { row in
            let start = row * capacity
            return start..<min(start + capacity, tiles)
        }
    }

    /// The activity cards, in order, with the gap between them: the player in
    /// effect at its full height, the other players at one row, the timer at its
    /// clock. This is the height the page asks the island for, so the sections
    /// below - the readings and the way to the sections - are on the page and
    /// not under a scroll.
    static func liveActivitiesHeight(_ activities: [NotchDashboardActivity],
                                     primaryPlayerID: Int? = nil) -> CGFloat {
        activities.reduce(0) { total, activity in
            total + activityHeight(activity, primaryPlayerID: primaryPlayerID)
        } + cardSpacing * CGFloat(max(0, activities.count - 1))
    }

    static func activityHeight(_ activity: NotchDashboardActivity, primaryPlayerID: Int? = nil) -> CGFloat {
        switch activity {
        case .player(let id): return id == primaryPlayerID ? activityCardHeight : playerCardHeight
        case .timer: return timerCardHeight
        // The page's card of a reading is the compact one: the header, the four
        // readings and the memory, and no thirty days of bars. A glance at what
        // is running now is not a chart of the month, and the page is measured
        // to the card it draws.
        case .splash: return NotchSplashLayout.cardHeight(compact: true)
        }
    }

    /// The players the page shows, in the order their cards are drawn: the one
    /// in effect leads, and the others follow in the adapter's own order, by
    /// process. Nothing about a card's control is in this order, and a card is
    /// never listed twice: using a control on the card below the first sends
    /// that player a command, and the cards stay where they were.
    ///
    /// The player in effect keeps its card while it is paused, as long as it
    /// names a recording: the card is the page's own transport for that player,
    /// and a pause tapped on it must leave the control that resumes, not flash
    /// the card off the page. Every other player is on the page only while
    /// media is being heard from it, so an app left paused in the background is
    /// not a card, and a player that names no recording - stopped, silent, or
    /// playing with nothing to play - has nothing to draw and is left out.
    /// With more than one playing, the order is fixed: the one in effect, then
    /// the rest as the adapter named them, which is the same answer every time
    /// the same players are reported.
    static func playerIDs(sources: [NotchPlaybackSource], inEffectPID: Int?,
                          limit: Int = NotchDashboardLayout.maxPlayers) -> [Int] {
        var ids: [Int] = []
        if let inEffectPID, inEffectPID > 0,
           sources.contains(where: { Int($0.pid) == inEffectPID && $0.hasTrack }) {
            ids.append(inEffectPID)
        }
        for source in sources where source.isActivelyPlaying {
            let pid = Int(source.pid)
            guard pid > 0, !ids.contains(pid) else { continue }
            ids.append(pid)
            if ids.count >= limit { break }
        }
        return ids
    }

    /// Whether a card's transport can reach the player of that card. A command
    /// for a player that is not the one in effect is scoped to the recording that
    /// player reports; a player that reports no recording of its own cannot be
    /// sent one, because the command would land on the player the system is
    /// playing. Such a card therefore shows no marks that would do nothing: it
    /// keeps its cover, its words, its position, and its way to the app.
    static func commandsReach(player: NotchPlaybackSource) -> Bool {
        player.hasTrack && player.itemIdentifier != nil
    }

    /// The first card is the adapter's selected player, so use the validated
    /// playback context for its transport. A retained paused card can outlive
    /// that context; in that case its controls use the per-player route instead.
    static func primaryCommandContext(playerPID: Int32, activePlayback: NotchPlayback?) -> NotchPlaybackContext? {
        guard playerPID > 0, let activePlayback,
              activePlayback.track.appPID == playerPID,
              let context = activePlayback.commandContext, context.pid == playerPID else { return nil }
        return context
    }

    /// The page a reading's detail opens over, which is the reading's own page
    /// whatever surface it was opened from. A reading's menu bar indicator and
    /// the same reading's card on the System page are one route, and the panel
    /// is never between a reading and its page.
    static func showsMetricDetail(metricSelected: Bool, appPanel: Bool) -> Bool { metricSelected }

    /// The whole dashboard: every section it shows, its content height, the
    /// gaps between them. The island sizes itself to this, so the page never
    /// scrolls for content that fits the display.
    /// The page's own sections, in the order it draws them, at their heights.
    /// The levels are not among them: they are the island's top row, which the
    /// island's own geometry measures, so the page is as tall as the month, the
    /// readings and the cards it holds, and no more. The month and the readings
    /// are measured first and stand first: an activity's card is appended below
    /// them, and moves nothing.
    static func sectionHeights(activities: [NotchDashboardActivity], calendar: Bool,
                               metrics: Int, width: CGFloat,
                               primaryPlayerID: Int? = nil) -> [CGFloat] {
        var heights: [CGFloat] = []
        if calendar { heights.append(calendarCardHeight) }
        heights.append(metricsHeight(tiles: metrics, columns: metricColumns))
        let live = liveActivitiesHeight(activities, primaryPlayerID: primaryPlayerID)
        if live > 0 { heights.append(live) }
        return heights
    }

    /// The tallest page the island draws on a display of the given height: the
    /// display less the island's chrome - the screen's own limit, the row of
    /// levels at its top, and the page's edges. The page is measured against
    /// this, so the readings and the way to the sections are on the page by
    /// default and not under a scroll a person has to find.
    static func maxPageHeight(screenHeight: CGFloat) -> CGFloat {
        screenHeight - 48 - quickControlsHeight - 20
    }

    static func contentHeight(activities: [NotchDashboardActivity], calendar: Bool, metrics: Int,
                              width: CGFloat, primaryPlayerID: Int? = nil) -> CGFloat {
        let sections = sectionHeights(activities: activities, calendar: calendar, metrics: metrics,
                                      width: width, primaryPlayerID: primaryPlayerID)
        guard !sections.isEmpty else { return 0 }
        return sections.reduce(0, +) + sectionSpacing * CGFloat(sections.count - 1)
    }

    /// What one level takes in the row: its mark, its bar and its chooser. The
    /// row's side is what the island's geometry gives it beside the camera, so
    /// the bar takes what is left after the mark and the chooser, down to the
    /// width it narrows to before the chooser goes.
    static func quickControlWidth(width: CGFloat) -> CGFloat {
        min(quickControlNaturalWidth, max(quickControlMinimumWidth, width))
    }
}

/// Where a menu bar indicator's click leads, and why.
///
/// A metric in the menu bar is a reading, so its indicator leads to that
/// reading's detail. The island is the first surface for it. Where the island
/// cannot take the click, the app's panel opens the same detail, as a page of
/// its own, and never merely the section the reading sits in: one click on a
/// reading always lands on that reading.
enum NotchMenuBarRoute: Equatable {
    /// The island opens, at the metric's detail.
    case islandDetail
    /// The app's panel opens, at the metric's detail.
    case panelDetail
    /// Nothing opens: the metric is off, so its indicator has no reading.
    case nothing

    /// The name the menu bar writes to the log.
    var logName: String {
        switch self {
        case .islandDetail: return "island-detail"
        case .panelDetail: return "panel-detail"
        case .nothing: return "none"
        }
    }
}

/// The dashboard's composition and the routes that reach it. Every decision
/// here answers a question the island asks before it draws: which sections it
/// shows, which players and timers are in them, and what a click on a tile, a
/// menu bar indicator, or the way back leads to.
enum NotchDashboardSupport {

    /// Where one click on a player card's control goes: to the player the click
    /// was aimed at, by process and bundle, and to no other. The command does
    /// not ask which player the page follows, so the card above stays the card
    /// above. A player the page no longer reports, a card with no process, and a
    /// control that has no per-player form are all refused.
    enum PlayerCommand: Equatable {
        case send(pid: Int32, bundleIdentifier: String, action: NotchPlayerAction)
        case refuse
    }

    static func playerCommand(sourcePID: Int, bundleIdentifier: String, action: NotchPlayerAction?,
                              inEffectPID: Int, reported: Bool) -> PlayerCommand {
        guard reported, sourcePID > 0, let action,
              NotchPlaybackCommand.validIdentifier(bundleIdentifier) else { return .refuse }
        return .send(pid: Int32(sourcePID), bundleIdentifier: bundleIdentifier, action: action)
    }

    /// How a card's mark opens the app that plays: the rule lives with the
    /// media session's identity, in `MediaApplicationIdentity`, because the
    /// same question is asked by the radial card, the player's page and every
    /// card of the dashboard. Only an application bundle is opened - a helper
    /// service named by a session is refused - and a process number is
    /// believed only when the process answers to the app the player names.
    static func openApplication(pid: Int, bundleIdentifier: String) {
        MediaApplicationOpener.open(pid: pid, bundleIdentifier: bundleIdentifier)
    }

    /// The application a player's card speaks for: the running app, its
    /// bundle, and the name and icon drawn from them. A card that names a
    /// WebKit service as the player names the app that plays instead.
    static func playerApplication(pid: Int?, bundleIdentifier: String?) -> MediaApplication? {
        guard let resolved = MediaApplicationOpener.application(pid: pid, bundleIdentifier: bundleIdentifier)
        else { return nil }
        return MediaApplication(url: resolved.url,
                                running: resolved.running,
                                name: resolved.running?.localizedName.flatMap { $0.isEmpty ? nil : $0 }
                                    ?? MediaApplication.bundleName(of: resolved.url),
                                icon: resolved.running?.icon ?? NSWorkspace.shared.icon(forFile: resolved.url.path))
    }

    /// The activity cards, in order: every player that is playing, in the
    /// order they were found, then the timer.
    ///
    /// The players are not capped and do not replace one another, and the
    /// timer is decided apart from them: a song ending leaves the timer's card
    /// where it was, and a timer ending leaves every player's card where it
    /// was. Two players at once are two cards.
    /// The page's activities: the players the system reports, in order, then the
    /// timer, then a Splash session being read - the candidates the page draws,
    /// and not the order it draws them in.
    ///
    /// The order on the page is the order the activities became active, kept by
    /// `NotchActivityInsertion`. This list is the source of that record and the
    /// tie-break for activities that begin in the same breath, which is one
    /// deterministic order: the players by the order the adapter reports them,
    /// then the timer, then the reading.
    static func activities(players: [Int], timer: Bool, splash: Bool = false) -> [NotchDashboardActivity] {
        var visible = players.map { NotchDashboardActivity.player(id: $0) }
        if timer { visible.append(.timer) }
        // The reading is listed last of the candidates, and a candidate is not
        // a place: whichever of them became active first is drawn first.
        if splash { visible.append(.splash) }
        return visible
    }

    /// The sections in the order the page draws them, and the order is fixed:
    /// the levels, the month, the grid, and the things that are running. The
    /// month and the grid are the page's fixed sections, so the activity
    /// section is only there when something runs - an idle island is three
    /// sections and not an empty card - and nothing an activity does moves the
    /// two sections above it.
    static func sections(activities: [NotchDashboardActivity], calendar: Bool) -> [NotchDashboardSection] {
        var sections: [NotchDashboardSection] = [.quickControls]
        if calendar { sections.append(.calendar) }
        sections.append(.systemMonitoring)
        if !activities.isEmpty { sections.append(.liveActivities) }
        return sections
    }

    /// The calendar card belongs to a page that is wide enough to set a week of
    /// days and the day's appointments side by side. Narrower than that the
    /// page keeps its other sections, as it does when the section is off.
    static func showsCalendar(section: Bool, width: CGFloat) -> Bool {
        section && width >= NotchDashboardLayout.calendarGridWidth
            + NotchDashboardLayout.calendarColumnSpacing + 150
    }

    /// The tiles in the grid, in reading order, with only the ones the Mac can
    /// report. A metric that is unavailable is left out; the grid never shows
    /// a tile whose detail would open on nothing.
    static func tiles(available: (NotchDashboardMetric) -> Bool) -> [NotchDashboardMetric] {
        NotchDashboardMetric.allCases.filter(available)
    }

    /// Whether the open island is the dashboard: nothing of its own is in
    /// front, and it was not opened at a section, a detail, the app panel,
    /// the gallery or the Command Bar.
    static func showsDashboard(dashboard: Bool, expanded: Bool, metric: Bool, appPanel: Bool,
                               sections: Bool, commandBar: Bool, modules: Bool) -> Bool {
        dashboard && expanded && !metric && !appPanel && !sections && !commandBar && modules
    }

    /// The island's kept-open mark, the mark in the row's upper-right corner
    /// that says the island is being kept open and lets it go in one click.
    ///
    /// The dashboard is the page the island rests on and its row belongs to
    /// the page's own controls, so the island's mark stays out of it: keeping
    /// the island open is asked for from the island's menu, and letting go is
    /// asked there too, beside the action that asked it. Every other page — a
    /// section, a reading's detail, the app panel, the gallery, the Command
    /// Bar — keeps the mark where the island is kept open, and keeping the
    /// island open is untouched by any of this: the page it shows, and the row
    /// the page put in it, stay as they were.
    static func showsKeptOpenMark(pinned: Bool, dashboard: Bool) -> Bool {
        pinned && !dashboard
    }

    /// Opening the island with nothing asked for — the pointer resting on it,
    /// a click, the toggle — shows the dashboard. A section, a detail, the
    /// panel, the gallery and the Command Bar each name where they go, and the
    /// island goes there.
    static func opensDashboard(module: Bool, metric: Bool, appPanel: Bool, sections: Bool) -> Bool {
        !module && !metric && !appPanel && !sections
    }

    /// Where the indicator's click goes: the island's detail when the island
    /// can take it and has a System page to put the reading on; the app's
    /// panel, at the same detail, when it cannot; nowhere when the metric
    /// itself is off, which is how the menu bar item already behaves.
    static func menuBarRoute(islandRuns: Bool, systemPage: Bool, metricAvailable: Bool) -> NotchMenuBarRoute {
        guard metricAvailable else { return .nothing }
        return islandRuns && systemPage ? .islandDetail : .panelDetail
    }

    /// Why a click did not reach the island, in the words the menu bar writes
    /// to the log: every condition that failed, by the name the island gives
    /// it. A click that the island takes has no reason, and `nil` says so.
    static func menuBarRouteReason(_ conditions: [(name: String, passed: Bool)]) -> String? {
        let failed = conditions.filter { !$0.passed }.map { $0.name }
        return failed.isEmpty ? nil : failed.joined(separator: ",")
    }

    /// With the island's panel the surface on screen, the metric's detail is
    /// the panel's page: the panel reads the focus and shows the reading, and
    /// the island's own detail page would only sit behind it.
    static func metricShowsInAppPanel(appPanelOpen: Bool) -> Bool { appPanelOpen }

    /// Where the way back from a detail leads: always the dashboard, which is
    /// what the grid sits on.
    static func returnsToDashboard(fromDetail: Bool) -> Bool { fromDetail }

    /// The way back from a page the person reached through the page's own marks,
    /// and from the gallery the marks open, is the dashboard under them. The app
    /// panel is a surface of its own with its own way out, and the dashboard
    /// needs no way back to itself. The sections page is never the destination
    /// a page leads back to, because it is the page the person just left.
    static func returnsToDashboard(sectionPage: Bool, appPanel: Bool, dashboard: Bool) -> Bool {
        sectionPage && !appPanel && !dashboard
    }

    /// `count` items in rows of at most `columns`, read left to right. The
    /// rows are filled from the left and the last row keeps its items at the
    /// width of the others, which is how the Explore circles and the tiles
    /// both lay out.
    static func rows(count: Int, columns: Int) -> [Range<Int>] {
        let capacity = max(1, columns)
        guard count > 0 else { return [] }
        return (0...((count - 1) / capacity)).map { row in
            let start = row * capacity
            return start..<min(start + capacity, count)
        }
    }
}
