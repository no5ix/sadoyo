// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import SwiftUI

/// A live interaction contract for the dashboard's now-playing cards, drawn
/// from the production transport, marks, card and timeline exactly as the
/// page composes them, and pressed with real mouse events routed through a
/// window that is not key - as the island's panel is, where the first click
/// of a pointer that has just arrived belongs to a control and to nothing
/// else.
///
/// The first card is the player in effect: it carries the island's transport
/// and its seek bar. Every other card carries marks aimed at its own player.
/// The promises below are the ones a person presses: play, previous and next
/// on the first card reach the player of that card with that card's own
/// context; the marks of a secondary card reach that card's player and no
/// other; a press on the card's body opens the app once and is never
/// answered twice; and no press of a control is swallowed by the card it
/// lives on.
enum NotchNowPlayingCardTests {
    // MARK: - Doubles

    enum NotchMusicAutomation {
        struct Availability {
            enum Access { case granted, consent, denied }
            var access: Access
            var capabilities = Capabilities()
        }
        struct Capabilities { var canToggle = true }
    }

    /// The recording service the transport and the timeline talk to.
    final class NotchMusicService: ObservableObject {
        static let shared = NotchMusicService()
        typealias Command = NotchPlaybackCommand
        @Published var commandPending = false
        var canPerformAll = true
        var canSeek = true
        var requestingAutomation = false
        var automationAvailability: NotchMusicAutomation.Availability? =
            NotchMusicAutomation.Availability(access: .granted)
        var received: [(command: Command, context: NotchPlaybackContext?)] = []
        var seeks: [Double] = []
        var consentRequests = 0
        @discardableResult
        func send(_ command: Command, context: NotchPlaybackContext?) -> Bool {
            received.append((command, context))
            return true
        }
        func canPerform(_ command: Command) -> Bool { canPerformAll }
        /// The card's own way, as the transport's marks use it: the context's
        /// way first, and the player named by the card when that way is shut.
        var cardContext: NotchPlaybackContext?
        @discardableResult
        func sendFromCard(_ command: Command) -> Bool {
            received.append((command, cardContext))
            return true
        }
        func canDriveFromCard(_ command: Command) -> Bool { true }
        func lacksTrackSkipping(_ command: Command) -> Bool { false }
        func seek(to position: Double, in track: RadialNowPlayingSnapshot, context: NotchPlaybackContext?) {
            seeks.append(position)
        }
        func requestAutomationAccess() { consentRequests += 1 }
        func refreshAutomation() {}
        func reset() {
            received = []
            cardContext = nil
            seeks = []
            consentRequests = 0
            canPerformAll = true
            canSeek = true
            requestingAutomation = false
            commandPending = false
            automationAvailability = NotchMusicAutomation.Availability(access: .granted)
        }
    }

    final class L10n: ObservableObject {
        static let shared = L10n()
        @Published var language = AppLanguage.enUS
        var s: Strings { Strings.localized(language) }
    }

    enum Permissions {
        static let shared = Settings()
        final class Settings { func openAutomationSettings() {} }
    }

    enum RadialNowPlayingApplication {
        static var opens = 0
        static func open(_ track: RadialNowPlayingSnapshot) { opens += 1 }
    }
    // MARK: - The page, as the dashboard composes it

    final class Model: ObservableObject {
        let primaryPID: Int32 = 71
        let secondaryPID: Int32 = 82
        let primaryContext = NotchPlaybackContext(pid: 71, revision: UUID())
        let secondaryContext = NotchPlaybackContext(pid: 82, revision: UUID())
        lazy var primary = playback(title: "First song", pid: primaryPID, context: primaryContext)
        lazy var secondary = playback(title: "Second song", pid: secondaryPID, context: secondaryContext)
        var marks: [(command: NotchPlaybackCommand, pid: Int32)] = []
        var appOpens: [Int32] = []
        var cardOpens: [String] = []
        private func playback(title: String, pid: Int32, context: NotchPlaybackContext) -> NotchPlayback {
            NotchPlayback(track: RadialNowPlayingSnapshot(title: title, artist: "A", album: nil,
                                                          artworkData: nil, appBundleIdentifier: "test.player",
                                                          appPID: pid),
                          isPlaying: true, elapsed: 10, duration: 180, rate: 1, sampledAt: Date(),
                          canSeek: true, itemIdentifier: "item-\(pid)", commandContext: context,
                          canSendCommandsDirectly: true)
        }
    }

    /// The first card as the dashboard's nowPlayingCard builds it, and a
    /// secondary card as its playerCard builds it: the same card shell, the
    /// same transport, the same marks, the same timeline choices. The card's
    /// hidden open button, the cover, the words, the seek bar and the marks
    /// all share a card, as in production.
    struct Page: View {
        @ObservedObject var model: Model
        private var text: RadialMenuFeatureStrings { FeatureStrings.radialMenu(L10n.shared.language) }

        var body: some View {
            VStack(spacing: 8) {
                NotchDashboardCard(open: { model.cardOpens.append("primary") }, openLabel: "Open") {
                    HStack(spacing: 8) {
                        cover(pid: model.primaryPID, name: "cover-71")
                        VStack(alignment: .leading, spacing: 0) {
                            words(pid: model.primaryPID)
                            NotchMusicTimeline(playback: model.primary, service: NotchMusicService.shared,
                                               timesBeside: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        NotchMusicTransport(playback: model.primary, compact: true)
                    }
                }
                NotchDashboardCard(open: { model.cardOpens.append("secondary") }, openLabel: "Open") {
                    HStack(spacing: 8) {
                        cover(pid: model.secondaryPID, name: "cover-82")
                        VStack(alignment: .leading, spacing: 0) {
                            words(pid: model.secondaryPID)
                            NotchMusicTimeline(playback: model.secondary, service: NotchMusicService.shared,
                                               timesBeside: true, interactive: false)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: NotchDashboardLayout.transportSpacing) {
                            mark(.previous, "backward.fill", text.mediaPrevious, model.secondaryPID)
                            mark(.toggle, "pause.fill", text.mediaPlayPause, model.secondaryPID)
                            mark(.next, "forward.fill", text.mediaNext, model.secondaryPID)
                        }
                    }
                }
            }
            .frame(width: Self.pageWidth, height: Self.pageHeight, alignment: .topLeading)
        }

        static let pageWidth: CGFloat = 424
        static let pageHeight: CGFloat = 200
        /// The card row's middle in window coordinates: the first card runs
        /// along the top of the page, the secondary one below it.
        static let firstRowMidY: CGFloat = pageHeight - NotchDashboardLayout.activityCardHeight / 2
        static let secondRowMidY: CGFloat = firstRowMidY - NotchDashboardLayout.activityCardHeight - 8
        /// Controls are measured back from the card's right edge, which is
        /// the page's width less the card's own padding.
        private static var rightEdge: CGFloat { pageWidth - NotchDashboardLayout.activityCardPadding }
        static var transportCenters: [String: CGFloat] {
            // The compact transport: three buttons of its own height, with its
            // own spacing, at the card's end.
            let mark = CGFloat(36) // NotchMusicTransport's compact height
            let gap = CGFloat(12)  // the compact transport's spacing
            let next = rightEdge - mark / 2
            let toggle = next - mark - gap
            let previous = toggle - mark - gap
            return ["previous": previous, "toggle": toggle, "next": next]
        }
        static var markCenters: [String: CGFloat] {
            let side = NotchDashboardLayout.transportMarkSide
            let gap = NotchDashboardLayout.transportSpacing
            let next = rightEdge - side / 2
            let toggle = next - side - gap
            let previous = toggle - side - gap
            return ["previous": previous, "toggle": toggle, "next": next]
        }

        private func cover(pid: Int32, name: String) -> some View {
            Button { model.appOpens.append(pid) } label: {
                Text(name).frame(width: NotchDashboardLayout.activityArtwork,
                                 height: NotchDashboardLayout.activityArtwork)
            }
            .buttonStyle(NotchButtonStyle(cornerRadius: 6, lifts: false, highlights: false))
        }
        private func words(pid: Int32) -> some View {
            Button { model.appOpens.append(pid) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text("A song").font(.system(size: 11, weight: .semibold)).lineLimit(1)
                    Text("An artist").font(.system(size: 10)).lineLimit(1)
                }
            }
            .buttonStyle(NotchButtonStyle(cornerRadius: 6, lifts: false, highlights: false))
        }
        private func mark(_ command: NotchPlaybackCommand, _ symbol: String, _ title: String,
                          _ pid: Int32) -> some View {
            NotchCircularIconButton(symbol: symbol, title: title,
                                    side: NotchDashboardLayout.transportMarkSide,
                                    action: { model.marks.append((command, pid)) })
        }
    }

    // MARK: - The suite

    /// A locked GUI session parks `orderFront` in the WindowServer, and the
    /// window's real event routing is what this contract exercises, so the
    /// presses run only while the screen can show a window. A skipped
    /// contract says so plainly and never hangs a headless run.
    private static var screenIsLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    /// The route a card's mark takes, kept honest apart from any window: the
    /// context's way while it is open, and the player-scoped way of the
    /// secondary cards' marks the moment it is not - so a player the island
    /// cannot write to, with automation not allowed, leaves the first card's
    /// marks driving it by name instead of standing dead.
    private static func cardRoutes(_ suite: TestSuite) {
        suite.run("a card's mark keeps its way to its player when the context's way is shut") {
            func playback(pid: Int32?, bundle: String? = "test.player") -> NotchPlayback {
                NotchPlayback(track: RadialNowPlayingSnapshot(title: "A song", artist: "A", album: nil,
                                                              artworkData: nil, appBundleIdentifier: bundle,
                                                              appPID: pid),
                              isPlaying: true, elapsed: 10, duration: 180, rate: 1, sampledAt: Date(),
                              canSeek: true, itemIdentifier: "item", commandContext: nil,
                              canSendCommandsDirectly: false)
            }
            let source = NotchPlaybackSource(pid: 71, bundleIdentifier: "test.player", isMusicApp: true,
                                             isPlaying: true, hasTrack: true)
            let playing = playback(pid: 71)
            for command: NotchPlaybackCommand in [.toggle, .previous, .next] {
                suite.expect(NotchCardCommands.route(command, playback: playing, sources: [source],
                                                     contextOpen: true) == .context,
                             "\(command) keeps the context's way while it is open")
                suite.expect(NotchCardCommands.route(command, playback: playing, sources: [source],
                                                     contextOpen: false) == .player(source),
                             "\(command) of a player the island cannot reach takes the player-scoped way")
            }
            suite.expect(NotchCardCommands.route(.seek(10), playback: playing, sources: [source],
                                                 contextOpen: false) == .none,
                         "a seek belongs to the one player in effect and asks nothing of the card's way")
            suite.expect(NotchCardCommands.route(.toggle, playback: playing, sources: [],
                                                 contextOpen: false) == .none,
                         "a player not listed has no named way; the mark stays as it was")
            suite.expect(NotchCardCommands.route(.toggle, playback: playing,
                                                 sources: [NotchPlaybackSource(pid: 71, bundleIdentifier: "test.player",
                                                                               isMusicApp: true, isPlaying: false,
                                                                               hasTrack: false)],
                                                 contextOpen: false) == .none,
                         "a listed player holding no recording is not a way a mark drives")
            suite.expect(NotchCardCommands.route(.toggle, playback: playback(pid: 71, bundle: "other.player"),
                                                 sources: [source], contextOpen: false) == .none,
                         "the mark's player is named by pid and bundle together, never by pid alone")
            suite.expect(NotchCardCommands.route(.toggle, playback: playback(pid: nil),
                                                 sources: [source], contextOpen: false) == .none,
                         "a recording without a player has no named way")
        }
    }

    /// The progress bar of a card stays lit and live while the service is
    /// busy with a command. A command sent the slow way holds the service
    /// pending for its whole trip; a bar that dims for that trip reads as
    /// the bar flickering on every press of play, of a skip, and of the
    /// bar's own released thumb, which is the report this answers.
    private static func barStaysLive(_ suite: TestSuite) {
        suite.run("a card's progress bar keeps its look while a command is pending") {
            guard ProcessInfo.processInfo.environment["PI_LIVE_CARD_TESTS"] == "1" else {
                suite.expect(true, "skipped: the windowed presses run on a live desktop (PI_LIVE_CARD_TESTS=1)")
                return
            }
            guard !screenIsLocked else {
                suite.expect(true, "skipped: the screen is locked, so a window cannot order front")
                return
            }
            NotchMusicService.shared.reset()
            NotchMusicService.shared.canSeek = true
            let model = Model()
            var window: NSWindow? = nil
            var slider: NSSlider? = nil
            func findSlider(_ view: NSView) -> NSSlider? {
                if let slider = view as? NSSlider { return slider }
                for child in view.subviews {
                    if let slider = findSlider(child) { return slider }
                }
                return nil
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                let host = NSHostingView(rootView: AnyView(Page(model: model)))
                host.sizingOptions = []
                let page = NSWindow(contentRect: NSRect(x: -10000, y: -10000,
                                                     width: Page.pageWidth, height: Page.pageHeight),
                                    styleMask: [.borderless], backing: .buffered, defer: false)
                page.isReleasedWhenClosed = false
                page.contentView = host
                page.orderFront(nil)
                window = page
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    slider = findSlider(host)
                    suite.expect(slider != nil, "the first card's bar is a real slider")
                    NotchMusicService.shared.commandPending = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        suite.expect(slider?.isEnabled ?? false,
                                     "the bar stays live while the service is busy with a command")
                        NotchMusicService.shared.commandPending = false
                        NSApp.stop(nil)
                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { NSApp.stop(nil) }
            // The island panel is an accessory surface; the presses run
            // under the same application policy the probe proved.
            let previousPolicy = NSApp.activationPolicy()
            NSApp.setActivationPolicy(.accessory)
            NSApp.run()
            NSApp.setActivationPolicy(previousPolicy)
            window?.contentView = nil
        }
    }

    static func run(_ suite: TestSuite) {
        barStaysLive(suite)
        cardRoutes(suite)
        suite.run("a pointer's press drives the first card, the secondary card, and the card body apart") {
            guard ProcessInfo.processInfo.environment["PI_LIVE_CARD_TESTS"] == "1" else {
                suite.expect(true, "skipped: the windowed presses run on a live desktop (PI_LIVE_CARD_TESTS=1)")
                return
            }
            guard !screenIsLocked else {
                suite.expect(true, "skipped: the screen is locked, so a window cannot order front for presses")
                return
            }
            NotchMusicService.shared.reset()
            RadialNowPlayingApplication.opens = 0
            let model = Model()
            NotchMusicService.shared.cardContext = model.primaryContext
            var selfWindow: NSWindow? = nil

            // The presses, in order, routed through the window exactly as a
            // pointer's click reaches the island: the window is not key, and
            // each press must reach its own control.
            let first = Page.firstRowMidY
            let second = Page.secondRowMidY
            let transport = Page.transportCenters
            let marks = Page.markCenters
            let presses: [(String, NSPoint)] = [
                ("first toggle", NSPoint(x: transport["toggle"] ?? 0, y: first)),
                ("first previous", NSPoint(x: transport["previous"] ?? 0, y: first)),
                ("first next", NSPoint(x: transport["next"] ?? 0, y: first)),
                ("second toggle", NSPoint(x: marks["toggle"] ?? 0, y: second)),
                ("second previous", NSPoint(x: marks["previous"] ?? 0, y: second)),
                ("second next", NSPoint(x: marks["next"] ?? 0, y: second)),
                // The ground between the words and the transport: the card's
                // own hidden button, and nothing else.
                ("body", NSPoint(x: (transport["previous"] ?? 0) - 24, y: first)),
                // The cover: the app, once.
                ("cover", NSPoint(x: NotchDashboardLayout.activityCardPadding + NotchDashboardLayout.activityArtwork / 2,
                                  y: first)),
            ]
            var pressIndex = 0
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                // Built inside the running loop, as any app's window is.
                let host = NSHostingView(rootView: AnyView(Page(model: model)))
                host.sizingOptions = []
                let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000,
                                                      width: Page.pageWidth, height: Page.pageHeight),
                                      styleMask: [.borderless], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentView = host
                window.orderFront(nil)
                selfWindow = window
                func pressNext() {
                    guard pressIndex < presses.count else {
                        NSApp.stop(nil)
                        return
                    }
                    let point = presses[pressIndex].1
                    pressIndex += 1
                    let stamp = ProcessInfo.processInfo.systemUptime
                    if let down = NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [],
                                                     timestamp: stamp, windowNumber: window.windowNumber,
                                                     context: nil, eventNumber: 1, clickCount: 1, pressure: 1),
                       let up = NSEvent.mouseEvent(with: .leftMouseUp, location: point, modifierFlags: [],
                                                   timestamp: stamp + 0.02, windowNumber: window.windowNumber,
                                                   context: nil, eventNumber: 1, clickCount: 1, pressure: 0) {
                        window.sendEvent(down)
                        window.sendEvent(up)
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: pressNext)
                }
                pressNext()
            }
            // A watchdog, so a window that cannot show ends the loop rather
            // than outliving the run.
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) { NSApp.stop(nil) }
            // The island panel is an accessory surface; the presses run
            // under the same application policy the probe proved.
            let previousPolicy = NSApp.activationPolicy()
            NSApp.setActivationPolicy(.accessory)
            NSApp.run()
            NSApp.setActivationPolicy(previousPolicy)
            selfWindow?.contentView = nil

            let service = NotchMusicService.shared
            func sent(_ count: Int) -> (command: NotchPlaybackCommand, context: NotchPlaybackContext?)? {
                count <= service.received.count ? service.received[count - 1] : nil
            }
            suite.expect(sent(1)?.command == .toggle && sent(1)?.context?.pid == model.primaryPID,
                         "a press on the first card's play/pause sends toggle with that card's context")
            suite.expect(sent(2)?.command == .previous && sent(2)?.context?.pid == model.primaryPID,
                         "a press on the first card's previous sends previous to that player")
            suite.expect(sent(3)?.command == .next && sent(3)?.context?.pid == model.primaryPID,
                         "a press on the first card's next sends next to that player")
            suite.expect(service.received.count == 3,
                         "no press of a secondary control reached the player in effect")
            suite.expect(model.marks.count == 3
                             && model.marks[0].command == .toggle && model.marks[1].command == .previous
                             && model.marks[2].command == .next
                             && model.marks.allSatisfy { $0.pid == model.secondaryPID },
                         "the secondary card's three marks drove its own player, in order")
            suite.expect(model.cardOpens == ["primary"] && model.appOpens.isEmpty,
                         "a press on the first card's ground opens its app once and asks nothing of the players")
            suite.expect(model.appOpens == [model.primaryPID] && model.cardOpens == ["primary"],
                         "a press on the first card's cover opens the app once, answered by one control")
        }
    }
}
