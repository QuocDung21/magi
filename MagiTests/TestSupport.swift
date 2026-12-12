import CoreGraphics
import Darwin
import Foundation
import XCTest
import os

// MARK: - Thread-Safe Cursor Position Box for Sendable Test Closures

final class SendableCursorBox: @unchecked Sendable {
    private let lock: OSAllocatedUnfairLock<CGPoint>

    init(_ initial: CGPoint) {
        self.lock = OSAllocatedUnfairLock(initialState: initial)
    }

    var point: CGPoint {
        get { lock.withLock { $0 } }
        set { lock.withLock { $0 = newValue } }
    }
}

// MARK: - Kernel Mach VM Memory Footprint Inspector

enum MemoryInspector {
    struct Snapshot: Sendable {
        let physFootprintBytes: Int64
        let residentSizeBytes: Int64

        var physFootprintMB: Double {
            Double(physFootprintBytes) / (1024.0 * 1024.0)
        }

        var residentSizeMB: Double {
            Double(residentSizeBytes) / (1024.0 * 1024.0)
        }
    }

    static func capture() -> Snapshot {
        var vmInfo = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr: kern_return_t = withUnsafeMutablePointer(to: &vmInfo) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), intPtr, &count)
            }
        }

        guard kr == KERN_SUCCESS else {
            return Snapshot(physFootprintBytes: 0, residentSizeBytes: 0)
        }

        return Snapshot(
            physFootprintBytes: Int64(vmInfo.phys_footprint),
            residentSizeBytes: Int64(vmInfo.resident_size)
        )
    }

    static func formatMB(_ bytes: Int64) -> String {
        String(format: "%.2f MB", Double(bytes) / (1024.0 * 1024.0))
    }
}

// MARK: - Mock Action Executor (Zero Side Effects on Host macOS Desktop)

final class MockActionExecutor: GestureActionPerforming, @unchecked Sendable {
    private struct State {
        var totalCount: Int = 0
        var countsByGesture: [RecognizedGesture: Int] = [:]
    }

    private let lock = OSAllocatedUnfairLock(initialState: State())

    func perform(_ gesture: RecognizedGesture) {
        lock.withLock { state in
            state.totalCount += 1
            state.countsByGesture[gesture, default: 0] += 1
        }
    }

    var totalCount: Int {
        lock.withLock { $0.totalCount }
    }

    func count(for gesture: RecognizedGesture) -> Int {
        lock.withLock { $0.countsByGesture[gesture, default: 0] }
    }

    func reset() {
        lock.withLock { state in
            state.totalCount = 0
            state.countsByGesture.removeAll()
        }
    }
}

// MARK: - Synthetic 120Hz Magic Mouse Touch Stream Generator

enum TouchStreamFixture {
    static let magicMouseDevice = ConnectedTouchDevice(
        id: 0xABCD_0112,
        name: "Apple Magic Mouse (Test)",
        isMagicMouse: true,
        isBuiltIn: false,
        familyID: 112
    )

    static let builtInTrackpadDevice = ConnectedTouchDevice(
        id: 0x1111_0001,
        name: "Built-in Trackpad (Test)",
        isMagicMouse: false,
        isBuiltIn: true,
        familyID: 98
    )

    static func touch(
        id: Int32,
        x: Float,
        y: Float,
        state: Int32 = 5,
        size: Float = 0.65,
        vx: Float = 0,
        vy: Float = 0
    ) -> TouchPointSnapshot {
        TouchPointSnapshot(
            id: id,
            fingerID: id,
            state: state,
            x: x,
            y: y,
            velocityX: vx,
            velocityY: vy,
            size: size,
            majorAxis: 8.5
        )
    }

    /// Simulates an N-finger stationary tap at 120Hz (~8 frames = 66ms) followed by release.
    static func simulateTap(
        fingers: Int,
        on engine: GestureEngine,
        time: inout Double
    ) {
        let dt = 1.0 / 120.0
        var contacts: [TouchPointSnapshot] = []
        contacts.reserveCapacity(fingers)
        for i in 0..<fingers {
            let x = Float(0.30 + Double(i) * 0.18)
            contacts.append(touch(id: Int32(i + 1), x: x, y: 0.55))
        }

        for step in 0..<8 {
            let jitter = Float(step % 2) * 0.001
            let frameContacts = contacts.map { c in
                touch(id: c.id, x: c.x + jitter, y: c.y)
            }
            engine.simulateTouchFrame(device: magicMouseDevice, touches: frameContacts, timestamp: time)
            time += dt
        }

        // Release frame (0 touching contacts)
        engine.simulateTouchFrame(device: magicMouseDevice, touches: [], timestamp: time)
        time += 0.04
    }

    /// Simulates a 2-finger horizontal swipe (15 frames at 120Hz).
    static func simulateTwoFingerHorizontalSwipe(
        on engine: GestureEngine,
        swipeRight: Bool,
        time: inout Double
    ) {
        let dt = 1.0 / 120.0
        let sign: Float = swipeRight ? 1.0 : -1.0
        for step in 0..<15 {
            let progress = Float(step) / 14.0
            let offset = sign * progress * 0.34
            let c1 = touch(id: 1, x: min(max(0.35 + offset, 0.02), 0.98), y: 0.55, vx: sign * 1.5)
            let c2 = touch(id: 2, x: min(max(0.55 + offset, 0.02), 0.98), y: 0.55, vx: sign * 1.5)
            engine.simulateTouchFrame(device: magicMouseDevice, touches: [c1, c2], timestamp: time)
            time += dt
        }
        engine.simulateTouchFrame(device: magicMouseDevice, touches: [], timestamp: time)
        time += 0.45
    }

    /// Simulates a 3-finger horizontal Space switch or vertical Mission Control swipe (14 frames at 120Hz).
    static func simulateThreeFingerSwipe(
        on engine: GestureEngine,
        dxTotal: Float,
        dyTotal: Float,
        time: inout Double
    ) {
        let dt = 1.0 / 120.0
        for step in 0..<14 {
            let p = Float(step) / 13.0
            let dx = dxTotal * p
            let dy = dyTotal * p
            let contacts = [
                touch(id: 1, x: min(max(0.28 + dx, 0.02), 0.98), y: min(max(0.45 + dy, 0.02), 0.98)),
                touch(id: 2, x: min(max(0.50 + dx, 0.02), 0.98), y: min(max(0.52 + dy, 0.02), 0.98)),
                touch(id: 3, x: min(max(0.72 + dx, 0.02), 0.98), y: min(max(0.45 + dy, 0.02), 0.98))
            ]
            engine.simulateTouchFrame(device: magicMouseDevice, touches: contacts, timestamp: time)
            time += dt
        }
        engine.simulateTouchFrame(device: magicMouseDevice, touches: [], timestamp: time)
        time += 0.45
    }

    /// Simulates a 2-finger pinch/spread zoom gesture (16 frames at 120Hz).
    static func simulateTwoFingerPinch(
        on engine: GestureEngine,
        zoomIn: Bool,
        time: inout Double
    ) {
        let dt = 1.0 / 120.0
        for step in 0..<16 {
            let p = Float(step) / 15.0
            let halfSpan: Float = zoomIn ? (0.08 + p * 0.22) : (0.30 - p * 0.22)
            let c1 = touch(id: 1, x: 0.50 - halfSpan, y: 0.50 - halfSpan * 0.3)
            let c2 = touch(id: 2, x: 0.50 + halfSpan, y: 0.50 + halfSpan * 0.3)
            engine.simulateTouchFrame(device: magicMouseDevice, touches: [c1, c2], timestamp: time)
            time += dt
        }
        engine.simulateTouchFrame(device: magicMouseDevice, touches: [], timestamp: time)
        time += 0.45
    }
}

// MARK: - RunLoop & Leak Assertion Utilities

extension XCTestCase {
    @MainActor
    func drainMainRunLoop(seconds: TimeInterval = 0.05) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    @MainActor
    func makeIsolatedSettings(suiteSuffix: String = UUID().uuidString) -> (GestureSettings, String) {
        let suiteName = "com.sasuke.MagiTests.\(suiteSuffix)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let settings = GestureSettings(defaults: defaults)
        settings.singleFingerCenterClick = true
        return (settings, suiteName)
    }

    func cleanupIsolatedDefaults(suiteName: String) {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
    }
}
