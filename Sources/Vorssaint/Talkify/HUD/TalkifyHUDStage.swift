// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.
import AppKit
import Foundation

/// Who holds the shape, as the two feature controllers see it.
///
/// Talkify has one HUD: one panel, one hosting view, one place on screen.
/// Direct Dictation and Drop Transcription both want it and must never both
/// have it. Talkify's own `HUDStage.Occupant` had a fourth case, `message`:
/// a status line is its own occupant rather than a mode of dictation, and it
/// outranks both features.
///
/// It is not part of this enum on purpose. A message is the seam's own
/// surface — `showMessage` puts it up, neither feature can claim it, and
/// neither can tell it is up: from a feature's seat a message is "not mine",
/// exactly what `.none` means to every guard the controllers run
/// (`occupant == .dictation`, `occupant == .drop`, `occupant != .dictation`).
/// The arbitration inside `TalkifyHUDStageCore` tracks the message
/// separately (`CoreOccupant.message`) so the message's own retraction, its
/// 2-second dismiss, and the rule that claiming a feature cancels a pending
/// message dismiss all keep working.
@available(macOS 26.0, *)
enum TalkifyStageOccupant: Equatable {
  case none
  case dictation
  case drop
}

/// The presentation seam the two feature controllers talk to, and the one
/// thing SADOYO's notch adapter implements.
///
/// Talkify's `HUDStage` owned the `NSPanel`, the `NSHostingView`, the display
/// choice and the arbitration. Sadoyo owns its notch window, so the window is
/// not ported: this protocol is the boundary the ported controllers need, and
/// `TalkifyHUDStageCore` keeps every decision Talkify's stage made about
/// *when* things happen. The adapter's job is only to move pixels.
///
/// ## What the adapter must guarantee
///
/// Subclass `TalkifyHUDStageCore` and override the four hooks — `mount`,
/// `commitParkedFrame`, `orderWindowOut`, `applyAcceptsMouse` — and, if
/// Sadoyo knows which display the focused input is on, `screen(preferring:)`.
/// Do not override the flow methods (`claim`, `retract`, `schedule`,
/// `showMessage`, `revealDictation`, `revealDrop`); they are `final`.
///
/// 1. **mount(on:rendering:)** — render the ported shell
///    (`TalkifyDictationHUDShellView` plus the drop surfaces) for *this*
///    screen and this settings snapshot, and bring the window forward
///    (`orderFrontRegardless`). The window frame must come from the screen,
///    never from the content's intrinsic size:
///    `TalkifyHUDNotchGeometry.windowFrame(for:clearsMenuBar:)` is the
///    Talkify-derived frame, and `TalkifySettings.hudClearsMenuBar` is the
///    preference behind `clearsMenuBar`. A hosting view mounted in the window
///    needs `sizingOptions = []` or it collapses the fixed frame. The window
///    must be able to sit in the menu-bar/notch strip and above full-screen
///    apps (Talkify used `mainMenu + 3`, a non-activating panel that never
///    takes focus, `constrainFrameRect` returning the frame unchanged, and
///    `.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle`),
///    and it must not be movable. Sadoyo's notch window may already satisfy
///    all of this — it is the notch, which is the point of the seam.
/// 2. **commitParkedFrame** — force the mounted content to lay out and draw
///    one frame in its *parked* (closed) state, so the reveal has something
///    to spring from. Without it the shape appears already open: a view that
///    has never rendered has no parked frame. (Talkify: `layoutSubtreeIfNeeded`
///    + `displayIfNeeded` on the hosting view and panel.)
/// 3. **orderWindowOut** — take the window off screen. It is called
///    `TalkifyHUDStageCore.dismissDuration` (350 ms) after `retract` begins,
///    i.e. after the retract animation has been given its perceptual running
///    time (WWDC23 "Animate with springs": do not wait for settling). Only
///    then may the models be cleared — clearing earlier shows through the
///    retract.
/// 4. **applyAcceptsMouse** — flip the window between click-through and
///    mouse-taking. Only a Drop Transcription target or transcript card ever
///    turns it on; during dictation the HUD must stay click-through and must
///    never take focus from the app being dictated into. Talkify backed this
///    with `ignoresMouseEvents` and made `canBecomeKey` equal to it.
/// 5. **screen(preferring:)** — return the display the shape should open on:
///    the requested one, else the pointer's, else the main one. The default
///    implementation enumerates `NSScreen`; override it to prefer the display
///    holding Sadoyo's notch, or the focused input.
///
/// The adapter must not decide who owns the shape, when it dismisses, or what
/// the models contain: every one of those rules is in `TalkifyHUDStageCore`,
/// and the controllers assume them.
@MainActor
@available(macOS 26.0, *)
protocol TalkifyHUDStage: AnyObject {
  /// The dictation surface's model. The controller writes it; the shell view
  /// observes it.
  var dictationContent: TalkifyDictationHUDContent { get }
  /// The Drop Transcription surface's model.
  var dropContent: TalkifyDropHUDContent { get }
  /// The shared begin/end/paste sound player.
  var sounds: TalkifyHUDSounds { get }

  /// Who holds the shape right now.
  var occupant: TalkifyStageOccupant { get }

  /// Whether the shape takes the mouse. Only a drop surface does; a
  /// dictation session is display-only.
  var acceptsMouse: Bool { get set }

  /// The live sound preferences. A Drop Transcription has no session
  /// snapshot to capture — its moments are minutes apart — so it reads the
  /// current pick each time, where dictation uses the one it started with.
  var dropSoundSettings: TalkifyDictationSoundSettings { get }

  /// Forwarded to the drop surface, which is the only part of the HUD that
  /// takes input: which half of a split target received the file, and what
  /// the pointer did to the finished card.
  var onDropReceived: ((Int) -> Void)? { get set }
  var onCardEvent: ((TalkifyHUDCardEvent) -> Void)? { get set }

  /// The display this surface should open on: the one holding the focused
  /// input where that is known, else the pointer's, else the main one.
  func screen(preferring displayID: CGDirectDisplayID?) -> TalkifyHUDScreenSnapshot?

  /// Hands the shape to `occupant` and puts it on `screen`.
  ///
  /// Taking it for dictation evicts any drop surface: the file job keeps
  /// running with the menu bar carrying it, but the user is speaking now and
  /// that outranks a card. Passing `settings` renders the shape with that
  /// session's snapshot; nil renders the live preferences.
  func claim(
    _ occupant: TalkifyStageOccupant,
    on screen: TalkifyHUDScreenSnapshot,
    rendering settings: TalkifyDictationSessionSettings?
  )

  /// Reveals the dictation surface.
  func revealDictation()
  /// Reveals a drop surface once its parked state has actually been drawn.
  func revealDrop()

  /// Gives the shape up: the window stays front while the retract plays, then
  /// orders out and the drop surface clears itself down.
  func retract()

  /// Runs `work` after `delay` unless the shape has changed hands, for the
  /// self-dismissing states: a notice, a card's deadline.
  func schedule(after delay: Duration, while occupant: TalkifyStageOccupant, _ work: @escaping () -> Void)

  /// A status or error line, in the one place the HUD says anything. It
  /// outranks both features and retracts itself.
  func showMessage(_ text: String, on displayID: CGDirectDisplayID?)

  /// Cancels a message's pending self-dismiss — used when a feature takes the
  /// shape back, and by dictation's `hide()` so a message cannot retract the
  /// shape a session is leaving.
  func cancelMessageDismiss()
}

@available(macOS 26.0, *)
extension TalkifyHUDStage {
  /// Claim with the live preferences, which is what Drop Transcription does.
  func claim(_ occupant: TalkifyStageOccupant, on screen: TalkifyHUDScreenSnapshot) {
    claim(occupant, on: screen, rendering: nil)
  }

  /// The display to open on, with no display preference.
  func screen() -> TalkifyHUDScreenSnapshot? {
    screen(preferring: nil)
  }

  /// A message on the display the pointer is on.
  func showMessage(_ text: String) {
    showMessage(text, on: nil)
  }
}

/// The arbitration and timing Talkify's `HUDStage` performed, with the window
/// removed.
///
/// Everything the two controllers depend on lives here, in Layer A, so it is
/// covered by Layer A's rules and tests and the Sadoyo adapter cannot get it
/// wrong: who may preempt whom, that claiming a feature cancels a pending
/// message dismiss, that dictation evicts a drop surface, that a retract
/// clears its models only after the animation has run, that
/// `schedule(after:while:)` re-arms a single shared timer and fires only
/// while the shape is still held by the occupant it was armed for, that a
/// reveal commits one parked frame first, and that a drop reveal waits a
/// display cycle.
///
/// The four hooks are the adapter's; the flow methods are `final`.
@MainActor
@available(macOS 26.0, *)
class TalkifyHUDStageCore: TalkifyHUDStage {
  /// How long the retract animation needs before the window can order out.
  /// A perceptual duration rather than the spring's settling time, per
  /// WWDC23 "Animate with springs": don't wait for settling.
  /// Internal so a test can wait out the retract rather than guess at it.
  static let dismissDuration = Duration.milliseconds(350)
  /// How long a status message holds before retracting itself.
  static let messageDuration = Duration.seconds(2)
  /// How long a drop reveal waits for SwiftUI to draw the parked state.
  ///
  /// The drop shape is inserted into the view tree at the same moment it is
  /// asked to open, and a view that has never rendered has no parked frame to
  /// spring from — both states collapse into one render and it appears
  /// already open. Forcing layout is not enough and there is no callback for
  /// "SwiftUI has drawn", so the flip waits one display cycle.
  static let dropRevealDelay = Duration.milliseconds(20)

  let dictationContent = TalkifyDictationHUDContent()
  let dropContent = TalkifyDropHUDContent()
  let sounds = TalkifyHUDSounds()

  /// The preferences the seam reads live: the drop surface's sound pick, and
  /// the settings snapshot for a claim that captured none. The adapter also
  /// reads it for `hudClearsMenuBar` when it places the window.
  let settings: TalkifySettings

  var onDropReceived: ((Int) -> Void)?
  var onCardEvent: ((TalkifyHUDCardEvent) -> Void)?

  /// The occupant as the arbitration sees it, including the message the
  /// protocol hides. `.message` outranks both features.
  enum CoreOccupant: Equatable {
    case none
    case dictation
    case message
    case drop
  }

  private(set) var coreOccupant = CoreOccupant.none

  /// The occupant the features see: a message is "not mine", i.e. `.none`.
  var occupant: TalkifyStageOccupant {
    switch coreOccupant {
    case .none, .message: .none
    case .dictation: .dictation
    case .drop: .drop
    }
  }

  /// Mirrors the window so the getter answers between the setter and the
  /// adapter applying it; the adapter sees every change through
  /// `applyAcceptsMouse`.
  var acceptsMouse = false {
    didSet {
      guard acceptsMouse != oldValue else { return }
      applyAcceptsMouse(acceptsMouse)
    }
  }

  var dropSoundSettings: TalkifyDictationSoundSettings {
    settings.sessionSettings.sounds
  }

  /// What the mounted shape is rendering. The adapter reads it only through
  /// `mount(on:rendering:)`.
  private(set) var renderedSettings: TalkifyDictationSessionSettings

  /// The one timer the retract's order-out and every self-dismissing state
  /// share, exactly as Talkify's stage had one: arming a notice cancels a
  /// pending order-out, and a retract cancels a pending notice.
  private var orderOutTask: Task<Void, Never>?
  private var messageDismissTask: Task<Void, Never>?

  init(settings: TalkifySettings) {
    self.settings = settings
    renderedSettings = settings.sessionSettings
  }

  // MARK: - Adapter hooks

  /// Put the shape on `screen` rendering `settings`, and bring the window
  /// forward. The adapter must override this.
  func mount(on screen: TalkifyHUDScreenSnapshot, rendering settings: TalkifyDictationSessionSettings) {
    TalkifyLog.hud.warning("TalkifyHUDStageCore.mount not overridden: the HUD has no window")
  }

  /// Force one drawn frame in the parked state so a reveal has something to
  /// animate from. The adapter must override this.
  func commitParkedFrame() {
    TalkifyLog.hud.warning("TalkifyHUDStageCore.commitParkedFrame not overridden")
  }

  /// Take the window off screen, at the end of a retract.
  func orderWindowOut() {
    TalkifyLog.hud.warning("TalkifyHUDStageCore.orderWindowOut not overridden")
  }

  /// Flip the window between click-through and mouse-taking.
  func applyAcceptsMouse(_ acceptsMouse: Bool) {
    TalkifyLog.hud.warning("TalkifyHUDStageCore.applyAcceptsMouse not overridden")
  }

  /// The display the shape should open on. The adapter overrides this when it
  /// knows better than the pointer — the display holding its notch, or the
  /// one holding the focused input.
  func screen(preferring displayID: CGDirectDisplayID?) -> TalkifyHUDScreenSnapshot? {
    TalkifyHUDPlacement.selectDisplay(
      from: Self.currentScreens(),
      targetDisplayID: displayID,
      pointerLocation: NSEvent.mouseLocation
    )
  }

  /// Every display, as pure geometry.
  static func currentScreens() -> [TalkifyHUDScreenSnapshot] {
    NSScreen.screens.compactMap { screen -> TalkifyHUDScreenSnapshot? in
      guard let id = screen.cgDirectDisplayID else { return nil }
      return TalkifyHUDScreenSnapshot(
        id: id,
        frame: screen.frame,
        safeAreaTop: screen.safeAreaInsets.top,
        auxiliaryTopLeftArea: screen.auxiliaryTopLeftArea,
        auxiliaryTopRightArea: screen.auxiliaryTopRightArea,
        menuBarHeight: screen.frame.maxY - screen.visibleFrame.maxY
      )
    }
  }

  // MARK: - Arbitration

  /// Hands the shape to `occupant` and puts it on `screen`.
  ///
  /// Taking it for dictation evicts any drop surface: the file job keeps
  /// running with the menu bar carrying it, but the user is speaking now and
  /// that outranks a card. A message evicts a drop surface too. Claiming
  /// either feature cancels a message's pending self-dismiss, so a message
  /// cannot yank the shape away from a session or a card mid-flight.
  final func claim(
    _ occupant: TalkifyStageOccupant,
    on screen: TalkifyHUDScreenSnapshot,
    rendering settings: TalkifyDictationSessionSettings?
  ) {
    claimCore(
      Self.coreOccupant(for: occupant),
      on: screen,
      rendering: settings
    )
  }

  /// Gives the shape up. The window stays front while the retract plays, then
  /// orders out and the drop surface clears itself down.
  final func retract() {
    guard coreOccupant != .none else { return }
    acceptsMouse = false
    coreOccupant = .none
    dictationContent.isRevealed = false
    dropContent.isRevealed = false

    orderOutTask?.cancel()
    orderOutTask = Task { [weak self] in
      try? await Task.sleep(for: Self.dismissDuration)
      guard !Task.isCancelled, let self, coreOccupant == .none else { return }
      orderWindowOut()
      // Only once it is off screen: clearing any of these earlier would show
      // through the retract.
      dictationContent.isDismissing = false
      dictationContent.text = ""
      dictationContent.volatileText = ""
      // The shaping caption outlived the shape: it is what decides whether
      // the label is mounted, and the label animates every frame while it is.
      dictationContent.shapingName = nil
      dictationContent.shapingChoiceLabel = nil
      dropContent.mode = .none
      dropContent.heldIcon = nil
      dropContent.transcript = nil
    }
  }

  /// Runs `work` after `delay` unless the shape has changed hands, for the
  /// self-dismissing states: a notice, a card's deadline.
  final func schedule(
    after delay: Duration,
    while occupant: TalkifyStageOccupant,
    _ work: @escaping () -> Void
  ) {
    orderOutTask?.cancel()
    orderOutTask = Task { [weak self] in
      try? await Task.sleep(for: delay)
      guard !Task.isCancelled, let self, coreOccupant == Self.coreOccupant(for: occupant) else { return }
      work()
    }
  }

  /// A status or error line, in the one place the HUD says anything.
  final func showMessage(_ text: String, on displayID: CGDirectDisplayID?) {
    guard let screen = screen(preferring: displayID) else { return }
    claimCore(.message, on: screen, rendering: nil)
    // retract() pins these for the animation, and claim() cancels that
    // order-out. A message is a new occupant and must not inherit them.
    dictationContent.isDismissing = false
    dictationContent.shapingName = nil
    dictationContent.shapingChoiceLabel = nil
    dictationContent.showsVoiceVisual = false
    dictationContent.text = text
    dictationContent.volatileText = ""
    revealDictation()

    messageDismissTask?.cancel()
    messageDismissTask = Task { [weak self] in
      try? await Task.sleep(for: Self.messageDuration)
      guard !Task.isCancelled, let self, coreOccupant == .message else { return }
      retract()
    }
  }

  final func cancelMessageDismiss() {
    messageDismissTask?.cancel()
    messageDismissTask = nil
  }

  /// Reveals the dictation surface. It is always mounted — the root shows it
  /// whenever no drop state is up — so its reveal animates against a frame
  /// that already exists.
  final func revealDictation() {
    guard !dictationContent.isRevealed else { return }
    commitParkedFrame()
    Task { @MainActor [dictationContent] in
      dictationContent.isRevealed = true
    }
  }

  /// Reveals a drop surface once its parked state has actually been drawn
  /// (see `dropRevealDelay`).
  final func revealDrop() {
    guard !dropContent.isRevealed else { return }
    commitParkedFrame()
    Task { @MainActor [dropContent] in
      try? await Task.sleep(for: Self.dropRevealDelay)
      dropContent.isRevealed = true
    }
  }

  // MARK: - Details

  /// The claim, in the four-case occupant the arbitration uses.
  private func claimCore(
    _ occupant: CoreOccupant,
    on screen: TalkifyHUDScreenSnapshot,
    rendering settings: TalkifyDictationSessionSettings?
  ) {
    orderOutTask?.cancel()
    if occupant != .message { cancelMessageDismiss() }
    if occupant != .drop { evictDrop() }
    coreOccupant = occupant
    renderedSettings = settings ?? self.settings.sessionSettings
    mount(on: screen, rendering: renderedSettings)
  }

  private func evictDrop() {
    acceptsMouse = false
    dropContent.mode = .none
  }

  static func coreOccupant(for occupant: TalkifyStageOccupant) -> CoreOccupant {
    switch occupant {
    case .none: .none
    case .dictation: .dictation
    case .drop: .drop
    }
  }
}

/// Pure display selection, kept from Talkify's `HUDPlacement` (which lives in
/// the un-ported window layer) because `screen(preferring:)` above needs it.
///
/// UI-free so tests can drive it with plain display bounds, a pointer
/// location, and an optional target display ID.
@available(macOS 26.0, *)
enum TalkifyHUDPlacement {
  /// Selection order: display of the focused target if known, else the
  /// display containing the pointer, else the main display. The first element
  /// of `displays` is the main display, matching `NSScreen.screens`.
  static func selectDisplay(
    from displays: [TalkifyHUDScreenSnapshot],
    targetDisplayID: CGDirectDisplayID?,
    pointerLocation: CGPoint
  ) -> TalkifyHUDScreenSnapshot? {
    if let targetDisplayID,
     let target = displays.first(where: { $0.id == targetDisplayID }) {
      return target
    }
    if let pointer = displays.first(where: { contains($0.frame, pointerLocation) }) {
      return pointer
    }
    return displays.first
  }

  /// Unlike `CGRect.contains`, treats the top and right edges as inside:
  /// `NSEvent.mouseLocation` reports exactly `maxY` when the cursor rests at
  /// the top edge of a screen.
  private static func contains(_ frame: CGRect, _ point: CGPoint) -> Bool {
    point.x >= frame.minX && point.x <= frame.maxX
      && point.y >= frame.minY && point.y <= frame.maxY
  }
}
