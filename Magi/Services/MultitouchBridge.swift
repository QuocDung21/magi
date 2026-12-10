import AppKit
import CoreFoundation
import Darwin
import Foundation
import IOKit
import IOKit.hid
import os

struct MTPoint: Sendable {
    var x: Float
    var y: Float
}

struct MTVector: Sendable {
    var position: MTPoint
    var velocity: MTPoint
}

struct MTTouch: Sendable {
    var frame: Int32
    var timestamp: Double
    var pathIndex: Int32
    var state: Int32
    var fingerID: Int32
    var handID: Int32
    var normalizedVector: MTVector
    var zTotal: Float
    var field9: Int32
    var angle: Float
    var majorAxis: Float
    var minorAxis: Float
    var absoluteVector: MTVector
    var field14: Int32
    var field15: Int32
    var zDensity: Float
}

struct TouchPointSnapshot: Identifiable, Sendable {
    var id: Int32          // pathIndex
    var fingerID: Int32
    var state: Int32
    var x: Float           // 0.0 ... 1.0 (left to right)
    var y: Float           // 0.0 ... 1.0 (bottom to top)
    var velocityX: Float
    var velocityY: Float
    var size: Float        // zTotal
    var majorAxis: Float

    var isTouching: Bool {
        // MTTouchState: 4 = makeTouch, 5 = touching
        state == 4 || state == 5
    }
}

struct ConnectedTouchDevice: Identifiable, Equatable, Sendable {
    var id: UInt64
    var name: String
    var isMagicMouse: Bool
    var isBuiltIn: Bool
    var familyID: Int32
    var batteryLevel: Int? = nil
}

typealias MTDeviceRef = UnsafeMutableRawPointer

private typealias MTContactFrameCallback = @convention(c) (
    MTDeviceRef?,
    UnsafeMutableRawPointer?,
    Int32,
    Double,
    Int32,
    UnsafeMutableRawPointer?
) -> Int32

private let multitouchCFrameCallback: MTContactFrameCallback = { device, touchesRawPtr, count, timestamp, frame, refcon in
    guard let refcon, let device else { return 0 }
    let bridge = Unmanaged<MultitouchBridge>.fromOpaque(refcon).takeUnretainedValue()
    let typedPtr = touchesRawPtr?.assumingMemoryBound(to: MTTouch.self)
    bridge.handleRawFrame(device: device, touchesPtr: typedPtr, count: Int(count), timestamp: timestamp, frame: frame)
    return 0
}

final class MultitouchBridge: @unchecked Sendable {
    typealias FrameHandler = @Sendable (_ device: ConnectedTouchDevice, _ touches: [TouchPointSnapshot], _ timestamp: Double) -> Void

    private typealias FnCreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias FnRegisterCallbackWithRefcon = @convention(c) (MTDeviceRef, MTContactFrameCallback, UnsafeMutableRawPointer?) -> Void
    private typealias FnUnregisterCallback = @convention(c) (MTDeviceRef, MTContactFrameCallback) -> Void
    private typealias FnDeviceStart = @convention(c) (MTDeviceRef, Int32) -> Void
    private typealias FnDeviceStop = @convention(c) (MTDeviceRef) -> Void
    private typealias FnDeviceIsBuiltIn = @convention(c) (MTDeviceRef) -> Bool
    private typealias FnDeviceGetFamilyID = @convention(c) (MTDeviceRef, UnsafeMutablePointer<Int32>) -> Int32
    private typealias FnDeviceGetDeviceID = @convention(c) (MTDeviceRef, UnsafeMutablePointer<UInt64>) -> Int32
    private typealias FnDeviceGetService = @convention(c) (MTDeviceRef) -> io_service_t

    private var dylibHandle: UnsafeMutableRawPointer?
    private var fnCreateList: FnCreateList?
    private var fnRegisterCallback: FnRegisterCallbackWithRefcon?
    private var fnUnregisterCallback: FnUnregisterCallback?
    private var fnDeviceStart: FnDeviceStart?
    private var fnDeviceStop: FnDeviceStop?
    private var fnDeviceIsBuiltIn: FnDeviceIsBuiltIn?
    private var fnDeviceGetFamilyID: FnDeviceGetFamilyID?
    private var fnDeviceGetDeviceID: FnDeviceGetDeviceID?
    private var fnDeviceGetService: FnDeviceGetService?

    private struct ActiveDeviceEntry: @unchecked Sendable {
        var rawDevice: MTDeviceRef
        var info: ConnectedTouchDevice
    }

    private struct BatteryDeviceSnapshot: @unchecked Sendable {
        var key: UInt
        var rawDevice: MTDeviceRef
    }

    private struct BatteryLevelUpdate: @unchecked Sendable {
        var key: UInt
        var rawDevice: MTDeviceRef
        var batteryLevel: Int?
    }

    private let lock = OSAllocatedUnfairLock(initialState: [UInt: ActiveDeviceEntry]())
    private let runningLock = OSAllocatedUnfairLock(initialState: false)
    private var hidManager: IOHIDManager?
    private var wakeObserver: NSObjectProtocol?
    private var refreshWorkItem: DispatchWorkItem?
    private var batteryRefreshTimer: DispatchSourceTimer?

    var onFrame: FrameHandler?
    var onDevicesChanged: (@Sendable ([ConnectedTouchDevice]) -> Void)?

    private(set) var isFrameworkAvailable: Bool = false

    init() {
        assert(MemoryLayout<MTTouch>.stride == 96, "MTTouch 64-bit ABI stride must be 96 bytes")
        loadMultitouchFramework()
    }

    deinit {
        stop()
        if let dylibHandle {
            dlclose(dylibHandle)
        }
    }

    private func loadMultitouchFramework() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let handle = dlopen(path, RTLD_NOW) else {
            isFrameworkAvailable = false
            return
        }
        dylibHandle = handle

        func resolve<T>(_ symbol: String, as type: T.Type) -> T? {
            guard let sym = dlsym(handle, symbol) else { return nil }
            return unsafeBitCast(sym, to: type)
        }

        fnCreateList = resolve("MTDeviceCreateList", as: FnCreateList.self)
        fnRegisterCallback = resolve("MTRegisterContactFrameCallbackWithRefcon", as: FnRegisterCallbackWithRefcon.self)
        fnUnregisterCallback = resolve("MTUnregisterContactFrameCallback", as: FnUnregisterCallback.self)
        fnDeviceStart = resolve("MTDeviceStart", as: FnDeviceStart.self)
        fnDeviceStop = resolve("MTDeviceStop", as: FnDeviceStop.self)
        fnDeviceIsBuiltIn = resolve("MTDeviceIsBuiltIn", as: FnDeviceIsBuiltIn.self)
        fnDeviceGetFamilyID = resolve("MTDeviceGetFamilyID", as: FnDeviceGetFamilyID.self)
        fnDeviceGetDeviceID = resolve("MTDeviceGetDeviceID", as: FnDeviceGetDeviceID.self)
        fnDeviceGetService = resolve("MTDeviceGetService", as: FnDeviceGetService.self)

        isFrameworkAvailable = (
            fnCreateList != nil &&
            fnRegisterCallback != nil &&
            fnUnregisterCallback != nil &&
            fnDeviceStart != nil &&
            fnDeviceStop != nil
        )
    }

    @MainActor
    func start() {
        guard isFrameworkAvailable else { return }
        runningLock.withLock { $0 = true }
        refreshDevices()
        setupHotplugMonitoring()
        startBatteryRefreshTimer()
    }

    func stop() {
        runningLock.withLock { $0 = false }
        refreshWorkItem?.cancel()
        refreshWorkItem = nil
        batteryRefreshTimer?.setEventHandler {}
        batteryRefreshTimer?.cancel()
        batteryRefreshTimer = nil

        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }

        if let hidManager {
            IOHIDManagerRegisterDeviceMatchingCallback(hidManager, nil, nil)
            IOHIDManagerRegisterDeviceRemovalCallback(hidManager, nil, nil)
            IOHIDManagerUnscheduleFromRunLoop(hidManager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerClose(hidManager, IOOptionBits(kIOHIDOptionsTypeNone))
            self.hidManager = nil
        }

        unregisterAllDevices()
    }

    func refreshDevices() {
        guard isFrameworkAvailable,
              let fnCreateList,
              let fnRegisterCallback,
              let fnDeviceStart
        else { return }

        unregisterAllDevices()

        guard let unmanagedArray = fnCreateList() else {
            onDevicesChanged?([])
            return
        }
        let cfArray = unmanagedArray.takeRetainedValue()
        let count = CFArrayGetCount(cfArray)

        var newEntries: [UInt: ActiveDeviceEntry] = [:]
        var discoveredInfos: [ConnectedTouchDevice] = []
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        for index in 0..<count {
            guard let rawPtr = CFArrayGetValueAtIndex(cfArray, index) else { continue }
            let device = UnsafeMutableRawPointer(mutating: rawPtr)
            let info = inspectDevice(device, fallbackIndex: index)

            // Retain CFTypeRef while registered
            _ = Unmanaged<AnyObject>.fromOpaque(rawPtr).retain()

            fnRegisterCallback(device, multitouchCFrameCallback, selfPtr)
            fnDeviceStart(device, 0)

            let key = UInt(bitPattern: device)
            newEntries[key] = ActiveDeviceEntry(rawDevice: device, info: info)
            discoveredInfos.append(info)
        }

        let finalEntries = newEntries
        lock.withLock { state in
            state = finalEntries
        }

        onDevicesChanged?(discoveredInfos)
    }

    private func unregisterAllDevices() {
        let oldEntries = lock.withLock { state -> [UInt: ActiveDeviceEntry] in
            let copy = state
            state.removeAll()
            return copy
        }

        for (_, entry) in oldEntries {
            fnUnregisterCallback?(entry.rawDevice, multitouchCFrameCallback)
            fnDeviceStop?(entry.rawDevice)
            Unmanaged<AnyObject>.fromOpaque(entry.rawDevice).release()
        }
    }

    fileprivate func handleRawFrame(
        device: MTDeviceRef,
        touchesPtr: UnsafeMutablePointer<MTTouch>?,
        count: Int,
        timestamp: Double,
        frame: Int32
    ) {
        let key = UInt(bitPattern: device)
        let deviceInfo = lock.withLock { state in
            state[key]?.info
        }
        guard let deviceInfo else { return }

        var snapshots: [TouchPointSnapshot] = []
        if let touchesPtr, count > 0 {
            snapshots.reserveCapacity(count)
            let buffer = UnsafeBufferPointer(start: touchesPtr, count: count)
            for touch in buffer {
                let x = touch.normalizedVector.position.x
                let y = touch.normalizedVector.position.y
                guard x.isFinite, y.isFinite else { continue }
                snapshots.append(
                    TouchPointSnapshot(
                        id: touch.pathIndex,
                        fingerID: touch.fingerID,
                        state: touch.state,
                        x: min(max(x, 0), 1),
                        y: min(max(y, 0), 1),
                        velocityX: touch.normalizedVector.velocity.x,
                        velocityY: touch.normalizedVector.velocity.y,
                        size: touch.zTotal,
                        majorAxis: touch.majorAxis
                    )
                )
            }
        }

        onFrame?(deviceInfo, snapshots, timestamp)
    }

    private func inspectDevice(_ device: MTDeviceRef, fallbackIndex: Int) -> ConnectedTouchDevice {
        let isBuiltIn = fnDeviceIsBuiltIn?(device) ?? false

        var familyID: Int32 = 0
        _ = fnDeviceGetFamilyID?(device, &familyID)

        var deviceID: UInt64 = 0
        if fnDeviceGetDeviceID?(device, &deviceID) != 0 || deviceID == 0 {
            deviceID = UInt64(bitPattern: Int64(Int(bitPattern: device))) ^ UInt64(fallbackIndex)
        }

        var productName: String?
        var hasMouseHIDUsage = false
        var batteryLevel: Int?

        if let service = fnDeviceGetService?(device), service != IO_OBJECT_NULL {
            let searchOptions = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
            batteryLevel = BatteryService.batteryPercent(for: service)
            if let prodCF = IORegistryEntrySearchCFProperty(
                service,
                kIOServicePlane,
                "Product" as CFString,
                kCFAllocatorDefault,
                searchOptions
            ) {
                productName = prodCF as? String
            }

            if let pairsCF = IORegistryEntrySearchCFProperty(
                service,
                kIOServicePlane,
                "DeviceUsagePairs" as CFString,
                kCFAllocatorDefault,
                searchOptions
            ) as? [[String: Any]] {
                for pair in pairsCF {
                    let page = (pair["DeviceUsagePage"] as? NSNumber)?.intValue ?? 0
                    let usage = (pair["DeviceUsage"] as? NSNumber)?.intValue ?? 0
                    // Generic Desktop (0x01) + Mouse (0x02) or Pointer (0x01)
                    if page == 1 && (usage == 2 || usage == 1) {
                        hasMouseHIDUsage = true
                    }
                }
            }
        }

        // Family IDs 112 and 113 correspond to Apple Magic Mouse generations (1, 2, USB-C)
        let isMagicMouseFamily = (familyID == 112 || familyID == 113)
        let nameMatchesMouse = (productName?.localizedCaseInsensitiveContains("Mouse") == true)
        let isMagicMouse = !isBuiltIn && (isMagicMouseFamily || nameMatchesMouse || (hasMouseHIDUsage && familyID < 128 && familyID != 0))

        let resolvedName: String
        if let productName, !productName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            resolvedName = productName
        } else if isMagicMouse {
            resolvedName = "Apple Magic Mouse"
        } else if isBuiltIn {
            resolvedName = "Trackpad tích hợp"
        } else {
            resolvedName = "Magic Trackpad"
        }

        return ConnectedTouchDevice(
            id: deviceID,
            name: resolvedName,
            isMagicMouse: isMagicMouse,
            isBuiltIn: isBuiltIn,
            familyID: familyID,
            batteryLevel: isMagicMouse ? batteryLevel : nil
        )
    }

    private func startBatteryRefreshTimer() {
        guard batteryRefreshTimer == nil else { return }

        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + 60, repeating: 60)
        timer.setEventHandler { [weak self] in
            self?.refreshBatteryLevels()
        }
        batteryRefreshTimer = timer
        timer.resume()
    }

    private func refreshBatteryLevels() {
        guard let fnDeviceGetService else { return }

        let candidates = lock.withLock { state -> [BatteryDeviceSnapshot] in
            state.compactMap { key, entry -> BatteryDeviceSnapshot? in
                guard entry.info.isMagicMouse else { return nil }
                _ = Unmanaged<AnyObject>.fromOpaque(entry.rawDevice).retain()
                return BatteryDeviceSnapshot(key: key, rawDevice: entry.rawDevice)
            }
        }
        defer {
            for candidate in candidates {
                Unmanaged<AnyObject>.fromOpaque(candidate.rawDevice).release()
            }
        }

        let levels = candidates.map { candidate in
            BatteryLevelUpdate(
                key: candidate.key,
                rawDevice: candidate.rawDevice,
                batteryLevel: BatteryService.batteryPercent(for: fnDeviceGetService(candidate.rawDevice))
            )
        }

        let (devices, didChange) = lock.withLock { state -> ([ConnectedTouchDevice], Bool) in
            var didChange = false
            for level in levels {
                guard var entry = state[level.key], entry.rawDevice == level.rawDevice,
                      entry.info.batteryLevel != level.batteryLevel
                else {
                    continue
                }
                entry.info.batteryLevel = level.batteryLevel
                state[level.key] = entry
                didChange = true
            }
            return (state.values.map(\.info), didChange)
        }

        if didChange {
            onDevicesChanged?(devices)
        }
    }

    @MainActor
    private func setupHotplugMonitoring() {
        if wakeObserver == nil {
            wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.scheduleDeviceRefresh(delays: [0.8, 2.5])
            }
        }

        guard hidManager == nil else { return }
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [
            kIOHIDDeviceUsagePageKey as String: kHIDPage_GenericDesktop,
            kIOHIDDeviceUsageKey as String: kHIDUsage_GD_Mouse
        ]
        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOHIDDeviceCallback = { context, _, _, _ in
            guard let context else { return }
            let bridge = Unmanaged<MultitouchBridge>.fromOpaque(context).takeUnretainedValue()
            bridge.scheduleDeviceRefresh(delays: [0.6, 1.8])
        }

        IOHIDManagerRegisterDeviceMatchingCallback(manager, callback, selfPtr)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, callback, selfPtr)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        hidManager = manager
    }

    private func scheduleDeviceRefresh(delays: [TimeInterval]) {
        guard runningLock.withLock({ $0 }) else { return }
        refreshWorkItem?.cancel()
        guard let first = delays.first else { return }
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.runningLock.withLock({ $0 }) else { return }
            self.refreshDevices()
            if delays.count > 1 {
                let remaining = Array(delays.dropFirst())
                self.scheduleDeviceRefresh(delays: remaining)
            }
        }
        refreshWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + first, execute: item)
    }
}
