// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

import CoreFoundation
import Foundation

enum MainRunLoopActivityTrace {
    struct Record: Sendable {
        let sleeping: Bool
        let from: CFOptionFlags
        let to: CFOptionFlags
        let startNs: UInt64
        let endNs: UInt64
        let mode: String
    }

    static let minimumNanoseconds: UInt64 = 1_000_000

    static let shared = SessionTraceRecorder<Record>(
        sectionTitle: "Main Run Loop Activity",
        capacity: 16_384
    ) { record in
        "scope=main-run-loop t_ns=\(record.endNs) kind=\(record.sleeping ? "sleep" : "busy")"
            + " from=\(name(record.from)) to=\(name(record.to))"
            + " start_ns=\(record.startNs) end_ns=\(record.endNs)"
            + " total_us=\(String(format: "%.1f", Double(record.endNs &- record.startNs) / 1_000))"
            + " mode=\(record.mode)"
    }

    @MainActor private static var observers: [CFRunLoopObserver] = []

    @MainActor static func beginCapture() {
        guard observers.isEmpty, let mainRunLoop = CFRunLoopGetMain() else { return }
        let state = ActivityState(runLoop: mainRunLoop)
        // Sadoyo toolchain note: the local SDK imports this C entry point with
        // plain CFOptionFlags, so the recorder stores the raw activity flags.
        let early: CFRunLoopActivity = [.entry, .beforeTimers, .beforeSources, .afterWaiting]
        let late: CFRunLoopActivity = [.beforeWaiting, .exit]
        observers = [(early.rawValue, CFIndex.min), (late.rawValue, CFIndex.max)].compactMap { activities, order in
            CFRunLoopObserverCreateWithHandler(nil, activities, true, order) { _, activity in
                state.note(activity)
            }
        }
        let modes = (CFRunLoopCopyAllModes(mainRunLoop) as? [String] ?? []).map { CFRunLoopMode($0 as CFString) }
        for observer in observers {
            CFRunLoopAddObserver(mainRunLoop, observer, .commonModes)
            for mode in modes {
                CFRunLoopAddObserver(mainRunLoop, observer, mode)
            }
        }
    }

    @MainActor static func endCapture() {
        observers.forEach(CFRunLoopObserverInvalidate)
        observers = []
    }

    private static func name(_ activity: CFOptionFlags) -> String {
        // Raw values of the public kCFRunLoop* activity flags.
        switch activity {
        case 1 << 0: "entry"
        case 1 << 1: "before-timers"
        case 1 << 2: "before-sources"
        case 1 << 5: "before-waiting"
        case 1 << 6: "after-waiting"
        case 1 << 7: "exit"
        default: "other"
        }
    }

    private final class ActivityState {
        private let runLoop: CFRunLoop
        private var lastActivity: CFOptionFlags?
        private var lastNs: UInt64 = 0

        init(runLoop: CFRunLoop) {
            self.runLoop = runLoop
        }

        func note(_ activity: CFOptionFlags) {
            let now = DispatchTime.now().uptimeNanoseconds
            if let lastActivity, now &- lastNs >= MainRunLoopActivityTrace.minimumNanoseconds {
                MainRunLoopActivityTrace.shared.record(
                    .init(
                        sleeping: lastActivity == (1 << 5) && activity == (1 << 6),
                        from: lastActivity,
                        to: activity,
                        startNs: lastNs,
                        endNs: now,
                        mode: CFRunLoopCopyCurrentMode(runLoop).map { $0.rawValue as String } ?? "none"
                    )
                )
            }
            lastActivity = activity
            lastNs = now
        }
    }
}
