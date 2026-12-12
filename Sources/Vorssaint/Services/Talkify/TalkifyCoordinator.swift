// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// Who decides that Talkify exists: Sadoyo, once, in one place.
///
/// The feature is a set of services that watch the keyboard, the microphone,
/// the island and a drop zone, and none of them may start on a system that
/// cannot run them, while the switch is off, or while the Dynamic Island that
/// draws them is off. That decision is made here and nowhere else:
/// `TalkifySupport` states the rule, this type applies it, and the runtime
/// — the only type that touches the macOS 26 APIs — exists exactly as long as
/// the rule holds. The settings page, the menu, the island and the app
/// delegate all ask this type instead of starting anything themselves.
@MainActor
final class TalkifyCoordinator {
    static let shared = TalkifyCoordinator()

    /// The feature's preferences, owned here so the settings page and the
    /// running services read one object. They keep Talkify's own keys, so a
    /// dictation setup carried over from Talkify is the user's setup here.
    let settings = TalkifySettings()

    /// The runtime, kept untyped on purpose: its type is macOS 26-only, and
    /// this class has to compile and run on macOS 14. Only the `#available`
    /// branches below may name it.
    private var runtimeStorage: Any?
    private var observers: [NSObjectProtocol] = []
    private var preferencesWork: DispatchWorkItem?
    /// Cleaning Mode's "do not run", kept apart from the user's switch so
    /// ending the cleaning session does not turn the feature on for someone who
    /// had it off.
    private var isCleaningSuspended = false

    private init() {}

    var isRunning: Bool { runtimeStorage != nil }

    /// Begins watching the conditions. Safe to call once at launch; the
    /// feature starts and stops itself as the switch, the island and the
    /// system move.
    func start() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        // The switch, the island's own enablement and the display layout all
        // arrive as notifications Sadoyo already posts; the state is cheap to
        // re-read, and the only reaction is to start or stop a runtime.
        observers.append(center.addObserver(forName: UserDefaults.didChangeNotification,
                                           object: nil, queue: .main) { [weak self] _ in
            self?.applyEnabledState()
            self?.notePreferencesChanged()
        })
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                           object: nil, queue: .main) { [weak self] _ in
            self?.applyEnabledState()
        })
        applyEnabledState()
    }

    /// Starts or stops the runtime to match `TalkifySupport.isReady`.
    ///
    /// Idempotent, and called on every preference write: the comparisons that
    /// matter (the switch, the island) are booleans, so a write that changes
    /// nothing starts nothing.
    func applyEnabledState() {
        let ready = TalkifySupport.isReady() && !isCleaningSuspended
        if ready == (runtimeStorage != nil) { return }
        if ready { startRuntime() } else { stopRuntime() }
    }

    /// Cleaning Mode: the keyboard is being wiped, so nothing may watch a key.
    ///
    /// The feature is stopped outright rather than paused. Its trigger is a key
    /// held down, and a cleaning wipe presses keys; a session started by a cloth
    /// would open the microphone and record the room. The preferences are the
    /// feature's real state, so the session ends the cleaning session the feature
    /// comes back to whatever the switch says.
    func suspendForCleaning() {
        isCleaningSuspended = true
        stopRuntime()
    }

    /// The cleaning session is over: the switch, the island and the system
    /// decide again, exactly as they did before.
    func resumeFromCleaning() {
        guard isCleaningSuspended else { return }
        isCleaningSuspended = false
        applyEnabledState()
    }

    /// Cleaning Mode's entry points.
    ///
    /// The cleaning manager is not main-actor isolated, and the feature's state
    /// is main-actor state, so these hop. The microphone and the key are given
    /// up a moment after the cleaning session opens, which is what the cleaning
    /// session needs; a synchronous hand-over would mean asserting the caller
    /// runs on the main thread, and this caller does not promise that.
    nonisolated func suspendForCleaningFromOutsideMainActor() {
        Task { @MainActor [weak self] in self?.suspendForCleaning() }
    }

    nonisolated func resumeFromCleaningFromOutsideMainActor() {
        Task { @MainActor [weak self] in self?.resumeFromCleaning() }
    }

    /// The uninstall path's entry point, for the same reason: the uninstaller is
    /// not main-actor isolated and this teardown must not be left running behind
    /// the file deletion. On the main thread the hop is synchronous; from
    /// anywhere else it is a queue, and the uninstaller quits the app after it.
    nonisolated func shutdownFromUninstall() {
        if Thread.isMainThread {
            MainActor.assumeIsolated { shutdown() }
        } else {
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.shutdown() }
            }
        }
    }

    /// Tells a running feature that its preferences moved.
    ///
    /// The writes are Talkify's own, in the Talkify settings page, and they
    /// are numerous: a debounce coalesces a slider dragged across its range
    /// into one re-apply. The feature's preferences are an observation model,
    /// and the model does not owe this host a publisher; the system's
    /// notification is the signal that something was written.
    func notePreferencesChanged() {
        preferencesWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.runtimeStorage != nil else { return }
            if #available(macOS 26.0, *) {
                (self.runtimeStorage as? TalkifyRuntime)?.applyStandingPreferences()
            }
        }
        preferencesWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    /// The reasons the feature is not running, for the settings page.
    var blocker: TalkifySupport.Blocker? { TalkifySupport.blocker() }

    /// The feature's own menu and settings actions. Each is a no-op unless
    /// the runtime exists, so a menu item that reaches a system that cannot
    /// run the feature does nothing rather than opening a half-built service.
    /// Start or stop a dictation session from a menu, the same path the
    /// trigger key takes.
    func toggleDictationFromMenu() {
        guard #available(macOS 26.0, *) else { return }
        (runtimeStorage as? TalkifyRuntime)?.dictation.toggleFromMenu()
    }
    /// The read-aloud key's action: speak the selection, or stop speaking.
    func toggleReadAloud() {
        guard #available(macOS 26.0, *) else { return }
        (runtimeStorage as? TalkifyRuntime)?.readAloud.toggle()
    }
    /// Ask for a media file to transcribe, the same action the drop surface
    /// performs when a file is dropped on the island.
    func pickDropFile() {
        guard #available(macOS 26.0, *) else { return }
        (runtimeStorage as? TalkifyRuntime)?.drop.pickFile()
    }
    /// The permission conversation the feature needs: microphone, speech
    /// recognition, and Accessibility for putting words into another app. Each
    /// prompt is macOS's own, asked with the reason the feature needs it.
    func preparePermissions() {
        guard #available(macOS 26.0, *) else { return }
        (runtimeStorage as? TalkifyRuntime)?.dictation.requestPermissionsAndPrepare()
    }

    /// Gives everything up: the key, the microphone, the island, the speaker.
    func shutdown() {
        stopRuntime()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
    }

    private func startRuntime() {
        guard runtimeStorage == nil else { return }
        if #available(macOS 26.0, *) {
            let runtime = TalkifyRuntime(settings: settings)
            runtimeStorage = runtime
            runtime.start()
        }
    }

    private func stopRuntime() {
        if #available(macOS 26.0, *) {
            (runtimeStorage as? TalkifyRuntime)?.stop()
        }
        runtimeStorage = nil
    }
}
