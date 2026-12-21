// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation
import IOKit

/// A consumer of raw trackpad contact frames.
///
/// `touches` is the framework's contact array for one frame and is only valid
/// inside the call: read what you need (see `MultitouchBridge.touchGeometry`)
/// and copy it out, and never keep the pointer. Frames arrive on the
/// framework's own callback thread, exactly as they did for the one listener
/// this app used to have, so a listener keeps its own lock.
protocol MultitouchContactListener: AnyObject {
    func multitouchContactFrame(fingerCount: Int, touches: UnsafeMutableRawPointer?)

    /// Sadoyo: the device-aware delivery. `device` is the MTDeviceRef's address
    /// (stable while that device stays attached) and `timestamp` the frame's
    /// monotonic seconds, exactly as the framework hands them to the relay.
    /// Features that must keep per-device recognition state (the vendored
    /// OpenGestures engine, ADR 0036) implement this one; the default
    /// forwards to the finger-count/positions path, so the existing listeners
    /// need no change.
    func multitouchContactFrame(device: Int, timestamp: Double, fingerCount: Int, touches: UnsafeMutableRawPointer?)

    /// Sadoyo: the relay dropped and rebuilt its device registrations (wake,
    /// hotplug). The device addresses change across a rebuild, so any per-device
    /// state keyed by them must be dropped. Default no-op.
    func multitouchDevicesRebuilt()
}

extension MultitouchContactListener {
    func multitouchContactFrame(device: Int, timestamp: Double, fingerCount: Int, touches: UnsafeMutableRawPointer?) {
        multitouchContactFrame(fingerCount: fingerCount, touches: touches)
    }

    func multitouchDevicesRebuilt() {}
}

/// One MultitouchSupport listener for the whole app, fanning every contact
/// frame out to whoever is listening.
///
/// MultitouchSupport is the only source of finger counts and touch positions,
/// and it is a private framework whose registration is per device. If two
/// features each registered a callback and each started and stopped the
/// devices on its own, the second one to stop would cut the first one's
/// frames off, and a framework that keeps one callback slot per device would
/// hand its frames to whoever registered last. A middle click, a four-finger
/// radial-menu tap and the finger-count double taps all read the same stream,
/// so the stream is opened once here and shared: a feature subscribes while it
/// wants frames and unsubscribes when it does not, and the devices are started
/// for the first subscriber and stopped when the last one leaves.
///
/// Trackpads come and go across sleep, wake and Bluetooth, so the relay also
/// owns the wake observer and the IOKit hotplug observers: on any of those it
/// drops the registrations and rebuilds them from the current device list.
final class MultitouchContactRelay: ObservableObject {
    static let shared = MultitouchContactRelay()

    /// A listener is registered and the devices are streaming.
    @Published private(set) var isListening = false
    /// Listening started but MultitouchSupport gave no touch device, so no
    /// contact can ever arrive. Cleared by a hotplug arrival, by the next
    /// subscribe, and by the last listener leaving.
    @Published private(set) var touchDeviceMissing = false

    /// Guards the listener list and the device registrations: subscribe and
    /// unsubscribe run on the main thread while frames are delivered on the
    /// framework's callback thread.
    private let lock = NSLock()
    private let listeners = NSHashTable<AnyObject>.weakObjects()
    /// A listener wants frames: the devices are streaming, or the relay is
    /// waiting for a trackpad to appear. The wake and hotplug rebuilds act on
    /// this, so a callback queued by a relay that stopped does not restart it.
    private var listening = false
    /// Retains the MTDeviceRefs while listening; the framework hands out
    /// CF objects owned by this array.
    private var deviceList: CFArray?
    private var observers: [Any] = []
    private var hotplugPort: IONotificationPortRef?
    private var hotplugIterators: [io_iterator_t] = []

    private init() {}

    /// Whether this macOS has the framework and the four symbols this app
    /// needs. False means finger counting stays off, never that it crashes.
    static var isAvailable: Bool { MultitouchBridge.available }

    // MARK: - Subscribing (main thread)

    /// Registers a listener and starts the devices for it. Subscribing twice
    /// is one registration.
    func subscribe(_ listener: MultitouchContactListener) {
        lock.lock()
        let already = listeners.contains(listener)
        listeners.add(listener)
        let first = !already && listeners.count == 1
        if first { listening = true }
        lock.unlock()
        guard !already else { return }
        if first {
            installObservers()
            startMultitouch()
        }
        isListening = lock.withLock { listening }
    }

    /// Drops a listener. When the last one leaves, the devices are stopped and
    /// the wake and hotplug observers go with them.
    func unsubscribe(_ listener: MultitouchContactListener) {
        lock.lock()
        listeners.remove(listener)
        let last = listeners.count == 0
        lock.unlock()
        guard last else { return }
        stopMultitouch()
        removeObservers()
        isListening = false
    }

    // MARK: - Devices

    private func startMultitouch() {
        guard deviceList == nil else { return }
        guard let list = MultitouchBridge.deviceList() else {
            touchDeviceMissing = true
            return
        }
        touchDeviceMissing = false
        deviceList = list
        for index in 0..<CFArrayGetCount(list) {
            guard let device = CFArrayGetValueAtIndex(list, index) else { continue }
            MultitouchBridge.register(UnsafeMutableRawPointer(mutating: device),
                                      multitouchContactCallback)
            MultitouchBridge.start(UnsafeMutableRawPointer(mutating: device))
        }
    }

    private func stopMultitouch() {
        lock.withLock { listening = false }
        releaseDevices()
    }

    /// Stops the devices and drops their contact registrations, and says nothing
    /// about `listening`. Only the last listener leaving stops the relay; a
    /// rebuild keeps the listeners that asked for frames.
    private func releaseDevices() {
        guard let list = deviceList else { return }
        for index in 0..<CFArrayGetCount(list) {
            guard let device = CFArrayGetValueAtIndex(list, index) else { continue }
            MultitouchBridge.stop(UnsafeMutableRawPointer(mutating: device))
            MultitouchBridge.register(UnsafeMutableRawPointer(mutating: device), nil)
        }
        deviceList = nil
        touchDeviceMissing = false
    }

    /// Trackpads come and go across sleep and Bluetooth: drop every contact
    /// registration and rebuild from the current device list. This is not a
    /// stop, so it must not clear `listening`: a wake that cleared it would
    /// leave every wake and every hotplug after it with nothing registered, and
    /// every contact listener deaf at once.
    private func restartMultitouch() {
        guard lock.withLock({ listening }) else { return }
        releaseDevices()
        // Sadoyo: the rebuild changes every device address; listeners keyed by
        // them must drop their per-device state before the new registrations.
        notifyDevicesRebuilt()
        startMultitouch()
    }

    /// Sadoyo: tell every listener the device registrations were rebuilt
    /// (wake, hotplug). Delivered on the main thread, like subscribe.
    private func notifyDevicesRebuilt() {
        let current = lock.withLock { listeners.allObjects }
        for listener in current {
            (listener as? MultitouchContactListener)?.multitouchDevicesRebuilt()
        }
    }

    private func installObservers() {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.didWakeNotification,
                                            object: nil,
                                            queue: .main) { [weak self] _ in
            self?.restartMultitouch()
        })
        installHotplugObserver()
    }

    private func removeObservers() {
        let center = NSWorkspace.shared.notificationCenter
        for observer in observers {
            center.removeObserver(observer)
        }
        observers = []
        for iterator in hotplugIterators { IOObjectRelease(iterator) }
        hotplugIterators.removeAll()
        if let hotplugPort {
            IONotificationPortDestroy(hotplugPort)
            self.hotplugPort = nil
        }
    }

    /// Rebuild on both arrivals and removals, so unplugging the last trackpad
    /// releases its contacts and shows the same warning as starting without
    /// one. If notification registration fails, the current trackpad still
    /// works.
    private func installHotplugObserver() {
        guard hotplugPort == nil else { return }
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        IONotificationPortSetDispatchQueue(port, DispatchQueue.main)
        let context = Unmanaged.passUnretained(self).toOpaque()
        var iterators: [io_iterator_t] = []
        for notification in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var iterator: io_iterator_t = 0
            let result = IOServiceAddMatchingNotification(
                port,
                notification,
                IOServiceMatching("AppleMultitouchDevice"),
                { context, iterator in
                    guard let context else { return }
                    while case let entry = IOIteratorNext(iterator), entry != 0 {
                        IOObjectRelease(entry)
                    }
                    let relay = Unmanaged<MultitouchContactRelay>.fromOpaque(context).takeUnretainedValue()
                    relay.restartMultitouch()
                },
                context,
                &iterator
            )
            guard result == KERN_SUCCESS else {
                if iterator != 0 { IOObjectRelease(iterator) }
                for registered in iterators { IOObjectRelease(registered) }
                IONotificationPortDestroy(port)
                return
            }
            // Drain the existing devices or the notification never arms.
            while case let entry = IOIteratorNext(iterator), entry != 0 {
                IOObjectRelease(entry)
            }
            iterators.append(iterator)
        }
        hotplugPort = port
        hotplugIterators = iterators
    }

    // MARK: - Frames (framework callback thread)

    fileprivate func contactFrame(device: Int, timestamp: Double, fingerCount: Int, touches: UnsafeMutableRawPointer?) {
        // The list is copied under the lock and called outside it: a listener
        // does its own work on this thread, and holding the relay's lock across
        // a whole recognizer would stall every other listener.
        let current = lock.withLock { listeners.allObjects }
        for listener in current {
            (listener as? MultitouchContactListener)?.multitouchContactFrame(device: device,
                                                                            timestamp: timestamp,
                                                                            fingerCount: fingerCount,
                                                                            touches: touches)
        }
    }
}

/// The raw contact callback: (device, touches, count, timestamp, frame). One
/// callback is registered per device and the relay fans the frame out.
private func multitouchContactCallback(_ device: UnsafeMutableRawPointer?,
                                       _ touches: UnsafeMutableRawPointer?,
                                       _ count: Int32,
                                       _ timestamp: Double,
                                       _ frame: Int32) -> Int32 {
    MultitouchContactRelay.shared.contactFrame(device: Int(bitPattern: device),
                                               timestamp: timestamp,
                                               fingerCount: Int(count),
                                               touches: touches)
    return 0
}

/// dlopen/dlsym bridge to MultitouchSupport. Everything is optional: a macOS
/// build without the framework or its symbols makes `available` false and every
/// finger-counting feature stays off instead of crashing.
enum MultitouchBridge {
    typealias ContactCallback = @convention(c) (
        UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32
    ) -> Int32
    private typealias CreateListFn = @convention(c) () -> Unmanaged<CFArray>?
    private typealias RegisterFn = @convention(c) (UnsafeMutableRawPointer, ContactCallback?) -> Void
    private typealias StartFn = @convention(c) (UnsafeMutableRawPointer, Int32) -> Void
    private typealias StopFn = @convention(c) (UnsafeMutableRawPointer) -> Void

    private static let handle: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport",
        RTLD_NOW
    )

    private static let createListFn: CreateListFn? = symbol("MTDeviceCreateList")
    private static let registerFn: RegisterFn? = symbol("MTRegisterContactFrameCallback")
    private static let startFn: StartFn? = symbol("MTDeviceStart")
    private static let stopFn: StopFn? = symbol("MTDeviceStop")

    static var available: Bool {
        createListFn != nil && registerFn != nil && startFn != nil && stopFn != nil
    }

    static func deviceList() -> CFArray? {
        guard let createListFn else { return nil }
        let list = createListFn()?.takeRetainedValue()
        guard let list, CFArrayGetCount(list) > 0 else { return nil }
        return list
    }

    static func register(_ device: UnsafeMutableRawPointer, _ callback: ContactCallback?) {
        registerFn?(device, callback)
    }

    static func start(_ device: UnsafeMutableRawPointer) {
        startFn?(device, 0)
    }

    static func stop(_ device: UnsafeMutableRawPointer) {
        stopFn?(device)
    }

    /// The canonical touch record layout every multitouch utility relies on
    /// (96-byte stride; normalized position floats at offsets 32/36),
    /// unchanged for over a decade. Only those two floats are read, and any
    /// value outside the pad's normalized range means the layout moved: the
    /// frame reports no position and tap detection stands down for the touch
    /// instead of misfiring.
    private static let touchStride = 96
    private static let touchPositionXOffset = 32
    private static let touchPositionYOffset = 36

    /// Centroid plus spread (mean distance of the touches from the centroid):
    /// the spread is what separates a still tap from a pinch, whose centroid
    /// barely moves.
    static func touchGeometry(touches: UnsafeMutableRawPointer?,
                              count: Int) -> (center: (x: Float, y: Float), spread: Float)? {
        guard let touches, count > 0 else { return nil }
        var sumX: Float = 0
        var sumY: Float = 0
        for index in 0..<count {
            let base = touches.advanced(by: index * touchStride)
            let x = base.loadUnaligned(fromByteOffset: touchPositionXOffset, as: Float.self)
            let y = base.loadUnaligned(fromByteOffset: touchPositionYOffset, as: Float.self)
            guard x.isFinite, y.isFinite,
                  x >= -0.2, x <= 1.2, y >= -0.2, y <= 1.2 else { return nil }
            sumX += x
            sumY += y
        }
        let centerX = sumX / Float(count)
        let centerY = sumY / Float(count)
        var spread: Float = 0
        for index in 0..<count {
            let base = touches.advanced(by: index * touchStride)
            let x = base.loadUnaligned(fromByteOffset: touchPositionXOffset, as: Float.self)
            let y = base.loadUnaligned(fromByteOffset: touchPositionYOffset, as: Float.self)
            let dx = x - centerX
            let dy = y - centerY
            spread += (dx * dx + dy * dy).squareRoot()
        }
        spread /= Float(count)
        return ((centerX, centerY), spread)
    }

    private static func symbol<T>(_ name: String) -> T? {
        guard let handle, let raw = dlsym(handle, name) else { return nil }
        return unsafeBitCast(raw, to: T.self)
    }
}
