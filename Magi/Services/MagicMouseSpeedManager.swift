import AppKit
import CoreFoundation
import Foundation
import IOKit
import IOKit.hid
import os

enum MouseDeviceKind: Equatable, Sendable {
    case magicMouse
    case otherMouse
}

@MainActor
protocol MouseActivityMonitoring: AnyObject {
    var onMouseActivity: ((MouseDeviceKind) -> Void)? { get set }
    var onMagicMouseConnectionChanged: ((Bool) -> Void)? { get set }
    var onSystemDidWake: (() -> Void)? { get set }

    func start() -> Bool
    func stop()
}

@MainActor
final class HIDMouseActivityMonitor: MouseActivityMonitoring {
    nonisolated private static let appleVendorIDs: Set<Int> = [0x004C, 0x05AC]
    nonisolated private static let knownMagicMouseProductIDs: Set<Int> = [
        0x030D, // Magic Mouse 1
        0x0269, // Magic Mouse 2
        0x0323  // Magic Mouse (USB-C)
    ]

    var onMouseActivity: ((MouseDeviceKind) -> Void)?
    var onMagicMouseConnectionChanged: ((Bool) -> Void)?
    var onSystemDidWake: (() -> Void)?

    private var hidManager: IOHIDManager?
    private var wakeObserver: NSObjectProtocol?
    private var wakeReapplyWorkItems: [DispatchWorkItem] = []
    private var lastReportedKind: MouseDeviceKind?
    private var isStarted: Bool = false

    deinit {
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        if let hidManager {
            IOHIDManagerUnscheduleFromRunLoop(hidManager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerClose(hidManager, IOOptionBits(kIOHIDOptionsTypeNone))
        }
    }

    func start() -> Bool {
        if isStarted {
            refreshConnectedMagicMouseState()
            return true
        }

        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [
            kIOHIDDeviceUsagePageKey as String: kHIDPage_GenericDesktop,
            kIOHIDDeviceUsageKey as String: kHIDUsage_GD_Mouse
        ]
        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let matchingCallback: IOHIDDeviceCallback = { context, _, _, _ in
            guard let context else { return }
            let monitor = Unmanaged<HIDMouseActivityMonitor>.fromOpaque(context).takeUnretainedValue()
            monitor.handleDeviceListChanged()
        }

        let removalCallback: IOHIDDeviceCallback = { context, _, _, _ in
            guard let context else { return }
            let monitor = Unmanaged<HIDMouseActivityMonitor>.fromOpaque(context).takeUnretainedValue()
            monitor.handleDeviceListChanged()
        }

        let inputCallback: IOHIDValueCallback = { context, _, sender, value in
            guard let context, let sender else { return }
            let element = IOHIDValueGetElement(value)
            let usagePage = IOHIDElementGetUsagePage(element)
            let usage = IOHIDElementGetUsage(element)
            // Only react to pointer movement (GenericDesktop X/Y) or mouse buttons
            let isPointerMove = (usagePage == kHIDPage_GenericDesktop && (usage == kHIDUsage_GD_X || usage == kHIDUsage_GD_Y))
            let isButton = (usagePage == kHIDPage_Button)
            guard isPointerMove || isButton else { return }

            let device = Unmanaged<IOHIDDevice>.fromOpaque(sender).takeUnretainedValue()
            let monitor = Unmanaged<HIDMouseActivityMonitor>.fromOpaque(context).takeUnretainedValue()
            monitor.handleMouseInput(from: device)
        }

        IOHIDManagerRegisterDeviceMatchingCallback(manager, matchingCallback, selfPtr)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, removalCallback, selfPtr)
        IOHIDManagerRegisterInputValueCallback(manager, inputCallback, selfPtr)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)

        let openResult = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        guard openResult == kIOReturnSuccess else {
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            return false
        }

        hidManager = manager
        isStarted = true

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleWakeNotifications()
            }
        }

        refreshConnectedMagicMouseState()
        return true
    }

    func stop() {
        isStarted = false
        lastReportedKind = nil
        cancelPendingWakeNotifications()

        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }

        if let hidManager {
            IOHIDManagerUnscheduleFromRunLoop(hidManager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerClose(hidManager, IOOptionBits(kIOHIDOptionsTypeNone))
            self.hidManager = nil
        }
    }

    private func handleDeviceListChanged() {
        lastReportedKind = nil
        refreshConnectedMagicMouseState()
    }

    private func handleMouseInput(from device: IOHIDDevice) {
        let kind: MouseDeviceKind = Self.isMagicMouse(device) ? .magicMouse : .otherMouse
        guard kind != lastReportedKind else { return }
        lastReportedKind = kind
        onMouseActivity?(kind)
    }

    private func refreshConnectedMagicMouseState() {
        guard let hidManager,
              let devices = IOHIDManagerCopyDevices(hidManager) as? Set<IOHIDDevice>
        else {
            onMagicMouseConnectionChanged?(false)
            return
        }

        let hasMagicMouse = devices.contains { Self.isMagicMouse($0) }
        onMagicMouseConnectionChanged?(hasMagicMouse)
    }

    private func scheduleWakeNotifications() {
        cancelPendingWakeNotifications()
        for delay in [0.5, 1.8] {
            let item = DispatchWorkItem { [weak self] in
                guard let self, self.isStarted else { return }
                self.refreshConnectedMagicMouseState()
                self.onSystemDidWake?()
            }
            wakeReapplyWorkItems.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    private func cancelPendingWakeNotifications() {
        for item in wakeReapplyWorkItems {
            item.cancel()
        }
        wakeReapplyWorkItems.removeAll()
    }

    nonisolated static func isMagicMouse(_ device: IOHIDDevice) -> Bool {
        let builtIn = (IOHIDDeviceGetProperty(device, kIOHIDBuiltInKey as CFString) as? NSNumber)?.boolValue ?? false
        if builtIn {
            return false
        }

        let vendorID = (IOHIDDeviceGetProperty(device, kIOHIDVendorIDKey as CFString) as? NSNumber)?.intValue ?? 0
        guard appleVendorIDs.contains(vendorID) else {
            return false
        }

        let productID = (IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? NSNumber)?.intValue ?? 0
        if knownMagicMouseProductIDs.contains(productID) {
            return true
        }

        let product = (IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String) ?? ""
        if product.localizedCaseInsensitiveContains("Trackpad") {
            return false
        }
        return product.localizedCaseInsensitiveContains("Magic Mouse")
    }
}

@MainActor
final class MagicMouseSpeedManager {
    private static let baselineDefaultsKey = "magicMouseBaselineSystemSpeed"

    private let controller: any CursorSpeedControlling
    private let monitor: any MouseActivityMonitoring
    private let defaults: UserDefaults

    private(set) var isEnabled: Bool = false
    private(set) var targetSpeed: Double = SystemCursorSpeedController.defaultSpeed
    private(set) var isMagicMouseConnected: Bool = false
    private(set) var activeMouseKind: MouseDeviceKind?
    private(set) var isOverrideApplied: Bool = false
    private(set) var baselineSystemSpeed: Double?
    private(set) var lastError: String?

    var onStateChanged: (() -> Void)?

    init(
        controller: any CursorSpeedControlling,
        monitor: (any MouseActivityMonitoring)? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.controller = controller
        self.monitor = monitor ?? HIDMouseActivityMonitor()
        self.defaults = defaults

        if defaults.object(forKey: Self.baselineDefaultsKey) != nil {
            let storedBaseline = defaults.double(forKey: Self.baselineDefaultsKey)
            if storedBaseline.isFinite, storedBaseline >= 0 {
                self.baselineSystemSpeed = storedBaseline
            }
        }

        self.monitor.onMouseActivity = { [weak self] kind in
            self?.handleMouseActivity(kind)
        }
        self.monitor.onMagicMouseConnectionChanged = { [weak self] connected in
            self?.handleMagicMouseConnectionChanged(connected)
        }
        self.monitor.onSystemDidWake = { [weak self] in
            self?.handleSystemDidWake()
        }
    }

    func start(isEnabled: Bool, targetSpeed: Double) {
        self.isEnabled = isEnabled
        self.targetSpeed = clampSpeed(targetSpeed)
        _ = monitor.start()
        reconcile(forceApply: isEnabled)
    }

    func stop() {
        monitor.stop()
        restoreBaselineIfNeeded()
        activeMouseKind = nil
        notifyStateChanged()
    }

    func update(isEnabled: Bool, targetSpeed: Double) {
        let clamped = clampSpeed(targetSpeed)
        let speedChanged = abs(self.targetSpeed - clamped) > 0.0001
        self.isEnabled = isEnabled
        self.targetSpeed = clamped

        if !isEnabled {
            restoreBaselineIfNeeded()
            notifyStateChanged()
            return
        }

        reconcile(forceApply: speedChanged)
    }

    func handleMouseActivity(_ kind: MouseDeviceKind) {
        let previous = activeMouseKind
        activeMouseKind = kind
        if kind == .magicMouse && !isMagicMouseConnected {
            isMagicMouseConnected = true
        }
        guard previous != kind else { return }
        reconcile(forceApply: false)
    }

    func handleMagicMouseConnectionChanged(_ connected: Bool) {
        let previous = isMagicMouseConnected
        isMagicMouseConnected = connected
        if !connected, activeMouseKind == .magicMouse {
            activeMouseKind = nil
        }
        // Re-apply when Magic Mouse reconnects because macOS may reset HID acceleration
        reconcile(forceApply: connected && !previous)
    }

    func handleSystemDidWake() {
        reconcile(forceApply: true)
    }

    private var shouldApplyOverride: Bool {
        isEnabled && isMagicMouseConnected && activeMouseKind != .otherMouse
    }

    private func reconcile(forceApply: Bool) {
        if shouldApplyOverride {
            applyOverrideIfNeeded(force: forceApply)
        } else {
            restoreBaselineIfNeeded()
        }
        notifyStateChanged()
    }

    private func applyOverrideIfNeeded(force: Bool) {
        guard force || !isOverrideApplied else { return }

        if !isOverrideApplied, baselineSystemSpeed == nil {
            let captured = controller.currentSpeed() ?? SystemCursorSpeedController.defaultSpeed
            baselineSystemSpeed = captured
            defaults.set(captured, forKey: Self.baselineDefaultsKey)
        }

        do {
            try controller.setSpeed(targetSpeed)
            isOverrideApplied = true
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func restoreBaselineIfNeeded() {
        guard isOverrideApplied || defaults.object(forKey: Self.baselineDefaultsKey) != nil else {
            return
        }

        if let baseline = baselineSystemSpeed {
            do {
                try controller.setSpeed(baseline)
                lastError = nil
            } catch {
                lastError = error.localizedDescription
                return
            }
        }

        isOverrideApplied = false
        baselineSystemSpeed = nil
        defaults.removeObject(forKey: Self.baselineDefaultsKey)
    }

    private func clampSpeed(_ speed: Double) -> Double {
        let safe = speed.isFinite ? speed : SystemCursorSpeedController.defaultSpeed
        return min(max(safe, SystemCursorSpeedController.range.lowerBound), SystemCursorSpeedController.range.upperBound)
    }

    private func notifyStateChanged() {
        onStateChanged?()
    }
}
