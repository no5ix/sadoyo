// Adapted from Talkify by Tornike Gomareli.
// Copyright (c) 2026 Tornike Gomareli. Licensed under the MIT License.
// See ThirdPartyNotices/Talkify-MIT-LICENSE.

import AppKit

/// Watches a single audio/video drag and temporarily leases SADOYO's existing
/// Notch surface as its target. It never installs a window or an event tap.
@MainActor
final class TalkifyDragWatcher {
    var onDrop: ((URL, Bool) -> Void)?

    private var monitor: Any?
    private var draggedURL: URL?
    private var zone: TalkifyDropZone = .outside
    private var isTargetingSecondaryLanguage = false
    private let dragPasteboard = NSPasteboard(name: .drag)
    private var readChangeCount = -1
    private var presentationSessionID: UUID?

    func start() {
        guard TalkifyRuntime.canEnable,
              TalkifySettings.shared.isEnabled,
              TalkifySettings.shared.dropTranscriptionEnabled,
              monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDragged, .leftMouseUp]
        ) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        reset()
        hideTarget()
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseUp:
            let endedIn = zone
            let url = draggedURL
            let useSecondaryLanguage = isTargetingSecondaryLanguage
            reset()
            hideTarget()
            if endedIn == .open, let url {
                onDrop?(url, useSecondaryLanguage)
            }
        case .leftMouseDragged:
            trackDrag()
        default:
            break
        }
    }

    private func trackDrag() {
        if dragPasteboard.changeCount != readChangeCount {
            readChangeCount = dragPasteboard.changeCount
            draggedURL = Self.transcribableURL(on: dragPasteboard)
        }
        guard let draggedURL else {
            if zone != .outside {
                zone = .outside
                hideTarget()
            }
            return
        }

        let point = NSEvent.mouseLocation
        guard let frame = Self.screenFrame(containing: point) else {
            zone = .outside
            hideTarget()
            return
        }
        let next = TalkifyDropZone.next(after: zone, at: point, in: frame)
        let useSecondary = TalkifyDropZone.usesSecondaryLanguage(
            at: point,
            in: frame,
            hasSecondaryLanguage: settings.secondaryLanguageIdentifier != nil
        )
        guard next != zone || useSecondary != isTargetingSecondaryLanguage else { return }
        zone = next
        isTargetingSecondaryLanguage = useSecondary
        if next == .outside {
            hideTarget()
        } else {
            showTarget(for: draggedURL, zone: next, useSecondaryLanguage: useSecondary)
        }
    }

    private var settings: TalkifySettings { .shared }

    private func showTarget(for url: URL, zone: TalkifyDropZone, useSecondaryLanguage: Bool) {
        if presentationSessionID == nil {
            let sessionID = UUID()
            guard NotchService.shared.acquireTalkifyPresentation(sessionID: sessionID) else { return }
            presentationSessionID = sessionID
        }
        guard let sessionID = presentationSessionID else { return }
        var snapshot = TalkifyHUDSnapshot(sessionID: sessionID, phase: .message)
        snapshot.message = zone == .open ? "Release to transcribe" : "Move closer to the notch"
        snapshot.caption = "\(useSecondaryLanguage ? "Second language" : "Primary language") · \(url.lastPathComponent)"
        NotchService.shared.updateTalkifyPresentation(sessionID: sessionID, snapshot: snapshot)
    }

    private func hideTarget() {
        guard let sessionID = presentationSessionID else { return }
        presentationSessionID = nil
        NotchService.shared.releaseTalkifyPresentation(sessionID: sessionID)
    }

    private func reset() {
        draggedURL = nil
        zone = .outside
        isTargetingSecondaryLanguage = false
    }

    private static func transcribableURL(on pasteboard: NSPasteboard) -> URL? {
        guard let urls = pasteboard.readObjects(forClasses: [NSURL.self]) as? [URL],
              urls.count == 1,
              let url = urls.first,
              TalkifyMediaFileTypes.isTranscribable(url: url) else {
            return nil
        }
        return url
    }

    private static func screenFrame(containing point: CGPoint) -> CGRect? {
        let probe = CGPoint(x: point.x, y: point.y - 1)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(probe) }),
              let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              NotchService.shared.hasIslandWindow(on: displayID) else {
            return nil
        }
        return screen.frame
    }
}
