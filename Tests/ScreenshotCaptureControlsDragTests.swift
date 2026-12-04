// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The island's capture controls sit over the selection surface, and the region
/// a person wants is often under them. A press that travels is that region, so
/// the controls step aside and the surface takes the drag from the press. These
/// are the steps the island reads; no window, event or pointer is involved.
enum ScreenshotCaptureControlsDragTests {
    private static let press = CGPoint(x: 500, y: 900)

    /// Source with its runs of whitespace collapsed, so a contract over the
    /// island's own code reads the order of its statements and not its spacing.
    private static func compact(_ source: String) -> String {
        source.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    static func run(_ suite: TestSuite) {
        typealias Drag = ScreenshotSupport.CaptureControlsDrag

        // A press on the controls that travels is a region, and the region starts
        // at the press: the rectangle the person began, not the pointer's travel.
        let began = Drag.step(onDrag: CGPoint(x: 500, y: 860),
                              from: Drag.phase(onDown: press, from: .idle, overControls: true))
        suite.expect(began.phase == .forwarding(origin: press),
                     "a press that travels becomes a drag the surface owns")
        suite.expect(began.action == .begin(origin: press, to: CGPoint(x: 500, y: 860)),
                     "the region begins at the press and continues at the pointer")

        // The pointer keeps drawing, and the island hands over each move.
        let moved = Drag.step(onDrag: CGPoint(x: 300, y: 700), from: began.phase)
        suite.expect(moved.phase == .forwarding(origin: press)
                     && moved.action == .move(CGPoint(x: 300, y: 700)),
                     "the surface follows the pointer while the drag runs")

        // The release lands the region.
        let ended = Drag.step(onUp: CGPoint(x: 300, y: 700), from: moved.phase)
        suite.expect(ended.phase == .idle && ended.action == .end(CGPoint(x: 300, y: 700)),
                     "releasing ends the region on the surface")

        // A click stays a click: a press, a wobble inside the travel a click
        // allows, and a release. Nothing is forwarded and nothing is drawn.
        let wobbled = Drag.step(onDrag: CGPoint(x: press.x + 2, y: press.y - 1),
                                from: Drag.phase(onDown: press, from: .idle, overControls: true))
        suite.expect(wobbled.phase == .pressed(origin: press) && wobbled.action == .none,
                     "a pointer that wobbles on a control does not start a region")
        let released = Drag.step(onUp: CGPoint(x: press.x + 2, y: press.y - 1), from: wobbled.phase)
        suite.expect(released.phase == .idle && released.action == .none,
                     "a click on a control stays a click on that control")

        // The travel a click allows is the one the surface already calls a click,
        // so a press means the same thing on the controls as under them.
        let justPast = Drag.step(onDrag: CGPoint(x: press.x + ScreenshotSupport.clickDragThreshold,
                                                 y: press.y),
                                 from: Drag.phase(onDown: press, from: .idle, overControls: true))
        suite.expect(justPast.action == .begin(origin: press,
                                               to: CGPoint(x: press.x + ScreenshotSupport.clickDragThreshold,
                                                           y: press.y)),
                     "past the surface's own click distance the controls give the region up")
        let justInside = Drag.step(onDrag: CGPoint(x: press.x + ScreenshotSupport.clickDragThreshold - 1,
                                                   y: press.y),
                                   from: Drag.phase(onDown: press, from: .idle, overControls: true))
        suite.expect(justInside.action == .none,
                     "inside the surface's own click distance the control keeps the press")

        // A press that the controls do not catch belongs to the surface already:
        // the island reads nothing into it, and the drag below is left alone.
        let throughTheControls = Drag.phase(onDown: CGPoint(x: 100, y: 100), from: .idle,
                                            overControls: false)
        suite.expect(throughTheControls == .idle,
                     "a press through the controls is the surface's own from the start")
        let surfaceDrag = Drag.step(onDrag: CGPoint(x: 40, y: 40), from: throughTheControls)
        suite.expect(surfaceDrag.phase == .idle && surfaceDrag.action == .none,
                     "a region dragged on the surface reaches the surface untouched")

        // A second press while a forwarded drag runs does not begin a second
        // region; the gesture in hand finishes first.
        let secondPress = Drag.phase(onDown: CGPoint(x: 900, y: 100), from: began.phase,
                                     overControls: true)
        suite.expect(secondPress == .forwarding(origin: press),
                     "a forwarded drag keeps the region it began")

        // A release with nothing pressed, and a drag with nothing pressed, ask
        // the island for nothing at all.
        suite.expect(Drag.step(onUp: press, from: .idle).action == .none,
                     "a release with nothing pressed is left where it is")
        suite.expect(Drag.step(onDrag: press, from: .idle).action == .none,
                     "a drag with nothing pressed is left where it is")

        // The island's own monitors and handover: the island reads the presses of
        // its window, asks the surface to take the region, gives the events up
        // once it has, and lets go of the bridge when the controls close. The
        // source is read with its runs of whitespace collapsed, so the contract
        // is the order of the statements and not the file's indentation.
        let island = compact((try? String(
            contentsOfFile: "Sources/Vorssaint/Services/Notch/NotchService.swift",
            encoding: .utf8)) ?? "")
        suite.expect(island.contains("presses: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]"),
                     "the island watches the presses that could become a region")
        suite.expect(island.contains("overControls: event.window === panel"),
                     "only a press the island's controls catch is read as a region")
        suite.expect(island.contains("onCaptureControlsDragStart?(origin) == true"),
                     "the region is asked of the surface from the press, not the pointer")
        suite.expect(island.contains("captureControls?.onCaptureControlsDragMove?(to) return nil"),
                     "the island gives the drag to the surface and keeps it from the controls")
        suite.expect(island.contains("captureControls?.onCaptureControlsDragMove?(point) return nil"),
                     "every following move is the surface's, not the controls'")
        suite.expect(island.contains("captureControls?.onCaptureControlsDragEnd?(point) return nil"),
                     "the island hands the release to the surface as well")
        suite.expect(island.contains("guard captureControls?.onCaptureControlsDragStart?(origin) == true else { captureControlsDragPhase = .idle return event }"),
                     "a region with no surface to take it stays the controls' own press")
        suite.expect(island.contains("guard captureControls != nil else { captureControlsDragPhase = .idle return event }"),
                     "a closed island reads nothing into a press")
        for callback in ["onCaptureControlsDragStart", "onCaptureControlsDragMove",
                         "onCaptureControlsDragEnd"] {
            suite.expect(island.contains("captureControls?.\(callback) = nil"),
                         "closing the controls stops handing \(callback) to a surface that is gone")
        }

        // The surface answers with one drag state machine, the same the pointer
        // drives: a press that began on the island starts it at the press.
        let surface = compact((try? String(
            contentsOfFile: "Sources/Vorssaint/Services/QuickTools/ScreenshotSelectionController.swift",
            encoding: .utf8)) ?? "")
        suite.expect(surface.contains("panel.overlayView.beginDrag(at: point)"),
                     "the surface begins the handed-over region at the press")
        suite.expect(surface.contains("panel.overlayView.drag(to: point, modifiers: NSEvent.modifierFlags)"),
                     "the handed-over region follows the pointer with the surface's own rules")
        suite.expect(surface.contains("override func mouseDown(with event: NSEvent) { beginDrag(at:"),
                     "the pointer's drag and the island's drag share one begin")
        suite.expect(surface.contains("func mouseDragged(with event: NSEvent) { drag(to:"),
                     "the pointer's drag and the island's drag share one continue")
        suite.expect(surface.contains("func mouseUp(with event: NSEvent) { endDrag(at:"),
                     "the pointer's drag and the island's drag share one end")
        suite.expect(surface.contains("panel(containing: location)"),
                     "the handed-over region belongs to the display the press is on")
        suite.expect(surface.contains("let panel = panel(containing: location),"),
                     "a handed-over region does not fall back to an arbitrary display")
        suite.expect(surface.contains("?? panel.overlayView.lastDraggedPoint)"),
                     "a handed-over region released off that display ends where the drag last reached")
    }
}
