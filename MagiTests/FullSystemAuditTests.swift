import Combine
import CoreGraphics
import Foundation
import XCTest

@MainActor
final class FullSystemAuditTests: XCTestCase {
    private func makeDefaults() -> (UserDefaults, String) {
        let suiteName = "com.sasuke.MagiTests.FullAudit.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (defaults, suiteName)
    }

    // MARK: - 1. GPU / Background Redraw Audit
    func testHiddenVisualizerProducesZeroLiveTouchPublishes() async {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = GestureSettings(defaults: defaults)
        let executor = MockActionExecutor()
        let engine = GestureEngine(settings: settings, actionExecutor: executor)
        XCTAssertFalse(engine.isVisualizerVisible)

        var publishCount = 0
        var engineObjectChangeCount = 0
        let cancellable = engine.visualizerModel.$liveTouches.dropFirst().sink { _ in
            publishCount += 1
        }
        let engineCancellable = engine.objectWillChange.sink { _ in
            engineObjectChangeCount += 1
        }
        defer {
            cancellable.cancel()
            engineCancellable.cancel()
        }

        var time: Double = 1.0
        let dt = 1.0 / 120.0
        let contacts = [TouchStreamFixture.touch(id: 1, x: 0.45, y: 0.55)]
        for _ in 0..<240 {
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: contacts, timestamp: time)
            time += dt
        }

        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(publishCount, 0, "Hidden Settings visualizer must not trigger background SwiftUI/GPU redraws")
        XCTAssertTrue(engine.liveTouches.isEmpty)

        // Turning visualizer visible resumes live updates ONLY on TouchVisualizerModel (0 engine.objectWillChange re-diffs!)
        engine.isVisualizerVisible = true
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: contacts, timestamp: time)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertGreaterThanOrEqual(publishCount, 1)
        XCTAssertEqual(engineObjectChangeCount, 0, "35 FPS touch updates must not trigger root GestureEngine objectWillChange")
        XCTAssertEqual(engine.liveTouches.count, 1)

        engine.isVisualizerVisible = false
        XCTAssertTrue(engine.liveTouches.isEmpty)
    }

    // MARK: - 2. Disconnect Safety / Anti-Stuck Button Audit
    func testDisconnectMidTwoFingerLeftDragReleasesButtonAndClearsState() async {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = GestureSettings(defaults: defaults)
        let executor = MockActionExecutor()
        let cursor = SendableCursorBox(CGPoint(x: 400, y: 400))
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { cursor.point }
        )
        engine.isVisualizerVisible = true

        var time: Double = 10.0
        let dt = 1.0 / 120.0
        let twoContacts = [
            TouchStreamFixture.touch(id: 1, x: 0.40, y: 0.55, size: 0.75),
            TouchStreamFixture.touch(id: 2, x: 0.60, y: 0.55, size: 0.75)
        ]

        for _ in 0..<40 {
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: twoContacts, timestamp: time)
            time += dt
        }
        cursor.point = CGPoint(x: 410, y: 400)
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: twoContacts, timestamp: time)
        XCTAssertEqual(executor.count(for: .twoFingerLeftDragStart), 1)

        // Simulate Magic Mouse Bluetooth disconnect mid-drag
        engine.simulateDevicesChangedForTesting([])
        try? await Task.sleep(for: .milliseconds(30))

        XCTAssertEqual(executor.count(for: .twoFingerLeftDragEnd), 1, "Disconnect mid-drag must release left button")
        XCTAssertTrue(engine.liveTouches.isEmpty)
    }

    // MARK: - 3. RAM & Retain-Cycle Audit for All Subsystems
    func testNewSubsystemsDeallocateCleanlyWithoutRetainCycles() {
        var weakSettings: [WeakRef<GestureSettings>] = []
        var weakSpeedManagers: [WeakRef<MagicMouseSpeedManager>] = []
        var weakMonitors: [WeakRef<ResourceMonitor>] = []

        for _ in 0..<25 {
            autoreleasepool {
                let (defaults, suiteName) = makeDefaults()
                defer { defaults.removePersistentDomain(forName: suiteName) }

                let controller = AuditStubSpeedController(speed: 2.0)
                let hidMonitor = AuditStubMouseMonitor()
                let settings = GestureSettings(
                    defaults: defaults,
                    cursorSpeedController: controller,
                    mouseActivityMonitor: hidMonitor
                )
                settings.startCursorSpeedManagement()
                settings.setMagicMouseCursorSpeed(4.6)
                settings.setMagicMouseCursorSpeedEnabled(true)
                settings.setAction(.shortcut(CustomShortcut(keyCode: 13, modifiers: CGEventFlags.maskCommand.rawValue)), for: .swipe2FBack)
                settings.stopCursorSpeedManagement()

                let resourceMonitor = ResourceMonitor()
                resourceMonitor.start()
                _ = resourceMonitor.captureSnapshot()
                resourceMonitor.stop()

                weakSettings.append(WeakRef(settings))
                weakSpeedManagers.append(WeakRef(settings.magicMouseSpeedManager))
                weakMonitors.append(WeakRef(resourceMonitor))
            }
        }

        XCTAssertEqual(weakSettings.compactMap(\.value).count, 0, "GestureSettings leaked")
        XCTAssertEqual(weakSpeedManagers.compactMap(\.value).count, 0, "MagicMouseSpeedManager leaked")
        XCTAssertEqual(weakMonitors.compactMap(\.value).count, 0, "ResourceMonitor leaked")
    }

    // MARK: - 4. End-to-End UX Integration Matrix
    func testEndToEndUXMatrixSpeedSideClickDragScrollAndCustomMapping() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let speedController = AuditStubSpeedController(speed: 1.8)
        let mouseMonitor = AuditStubMouseMonitor()
        let settings = GestureSettings(
            defaults: defaults,
            cursorSpeedController: speedController,
            mouseActivityMonitor: mouseMonitor
        )
        settings.startCursorSpeedManagement()
        settings.setMagicMouseCursorSpeed(5.0)
        settings.setMagicMouseCursorSpeedEnabled(true)
        settings.singleFingerSideClick = true
        settings.sideClickSplit = .ergonomic56

        let cmdW = CustomShortcut(keyCode: 13, modifiers: CGEventFlags.maskCommand.rawValue)
        settings.setAction(.shortcut(cmdW), for: .tapMiddleClick)

        // Speed applied for Magic Mouse, restored for other mouse, re-applied for Magic Mouse
        XCTAssertEqual(speedController.speed, 5.0)
        mouseMonitor.onMouseActivity?(.otherMouse)
        XCTAssertEqual(speedController.speed, 1.8)
        mouseMonitor.onMouseActivity?(.magicMouse)
        XCTAssertEqual(speedController.speed, 5.0)

        let executor = AuditActionRecorder()
        let cursor = CGPoint(x: 300, y: 300)
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { cursor }
        )

        var time: Double = 100.0
        let dt = 1.0 / 120.0

        // 1. 1-finger scroll allowed; 2-finger scroll suppressed
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [TouchStreamFixture.touch(id: 1, x: 0.4, y: 0.5)], timestamp: time)
        XCTAssertFalse(engine.simulateShouldSuppressScrollWheelForTesting())
        time += dt
        engine.simulateTouchFrame(
            device: TouchStreamFixture.magicMouseDevice,
            touches: [TouchStreamFixture.touch(id: 1, x: 0.4, y: 0.5), TouchStreamFixture.touch(id: 2, x: 0.6, y: 0.5)],
            timestamp: time
        )
        XCTAssertTrue(engine.simulateShouldSuppressScrollWheelForTesting())
        time += dt
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: time)
        time += 0.25

        // 2. 3-finger tap forwards custom shortcut ⌘W
        let threeContacts = [
            TouchStreamFixture.touch(id: 1, x: 0.30, y: 0.55, size: 0.75),
            TouchStreamFixture.touch(id: 2, x: 0.50, y: 0.55, size: 0.75),
            TouchStreamFixture.touch(id: 3, x: 0.70, y: 0.55, size: 0.75)
        ]
        for _ in 0..<6 {
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: threeContacts, timestamp: time)
            time += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: time)
        XCTAssertEqual(executor.last?.0, .tapMiddleClick)
        XCTAssertEqual(executor.last?.1, .shortcut(cmdW))

        // 3. Clean shutdown restores baseline speed
        settings.stopCursorSpeedManagement()
        XCTAssertEqual(speedController.speed, 1.8)
    }

    // MARK: - 5. Round 2 Audit: Multi-Device Session Isolation
    func testInterleavedFramesFromSecondDeviceDoNotCorruptActiveSession() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = GestureSettings(defaults: defaults)
        settings.allowTrackpadForTesting = true
        let executor = MockActionExecutor()
        let engine = GestureEngine(settings: settings, actionExecutor: executor)

        let trackpad = ConnectedTouchDevice(
            id: 99,
            name: "Trackpad tích hợp",
            isMagicMouse: false,
            isBuiltIn: true,
            familyID: 108
        )

        var time: Double = 200.0
        let dt = 1.0 / 120.0
        let mouseTouch = [TouchStreamFixture.touch(id: 1, x: 0.45, y: 0.55)]

        for frame in 0..<8 {
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: mouseTouch, timestamp: time)
            // Interleave empty & spurious frames from trackpad mid-session
            if frame % 2 == 0 {
                engine.simulateTouchFrame(device: trackpad, touches: [], timestamp: time + 0.002)
            } else {
                engine.simulateTouchFrame(device: trackpad, touches: [TouchStreamFixture.touch(id: 5, x: 0.2, y: 0.2)], timestamp: time + 0.002)
            }
            time += dt
        }

        // Lift finger on Magic Mouse -> must still complete 1 clean tapLeftClick
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: time)
        XCTAssertEqual(executor.count(for: .tapLeftClick), 1)
    }

    // MARK: - 6. Round 2 Audit: Magic Mouse Speed Fallback When HID Monitor Fails
    func testMultitouchDiscoveryAppliesSpeedEvenWhenHIDMonitorCannotOpen() async {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let speedController = AuditStubSpeedController(speed: 1.5)
        let failingMonitor = AuditFailingMouseMonitor()
        let settings = GestureSettings(
            defaults: defaults,
            cursorSpeedController: speedController,
            mouseActivityMonitor: failingMonitor
        )
        settings.startCursorSpeedManagement()
        settings.setMagicMouseCursorSpeed(4.4)
        settings.setMagicMouseCursorSpeedEnabled(true)

        // Initially HID monitor failed so speed isn't applied yet
        XCTAssertEqual(speedController.speed, 1.5)

        let engine = GestureEngine(settings: settings, actionExecutor: MockActionExecutor())
        engine.simulateDevicesChangedForTesting([TouchStreamFixture.magicMouseDevice])
        try? await Task.sleep(for: .milliseconds(30))

        // MultitouchBridge fallback notifies MagicMouseSpeedManager -> speed applies immediately!
        XCTAssertEqual(speedController.speed, 4.4)

        // Disconnect clears it back to baseline
        engine.simulateDevicesChangedForTesting([])
        try? await Task.sleep(for: .milliseconds(30))
        XCTAssertEqual(speedController.speed, 1.5)
    }
}

@MainActor
private final class AuditFailingMouseMonitor: MouseActivityMonitoring {
    var onMouseActivity: ((MouseDeviceKind) -> Void)?
    var onMagicMouseConnectionChanged: ((Bool) -> Void)?
    var onSystemDidWake: (() -> Void)?
    func start() -> Bool { false }
    func stop() {}
}

private final class WeakRef<T: AnyObject> {
    weak var value: T?
    init(_ value: T) { self.value = value }
}

@MainActor
private final class AuditStubSpeedController: CursorSpeedControlling {
    private(set) var speed: Double
    var isAvailable: Bool { true }
    init(speed: Double) { self.speed = speed }
    func currentSpeed() -> Double? { speed }
    func setSpeed(_ speed: Double) throws { self.speed = speed }
}

@MainActor
private final class AuditStubMouseMonitor: MouseActivityMonitoring {
    var onMouseActivity: ((MouseDeviceKind) -> Void)?
    var onMagicMouseConnectionChanged: ((Bool) -> Void)?
    var onSystemDidWake: (() -> Void)?
    func start() -> Bool {
        onMagicMouseConnectionChanged?(true)
        return true
    }
    func stop() {}
}

private final class AuditActionRecorder: GestureActionPerforming, @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [(RecognizedGesture, GestureAction?)] = []
    var last: (RecognizedGesture, GestureAction?)? {
        lock.lock()
        defer { lock.unlock() }
        return entries.last
    }
    func perform(_ gesture: RecognizedGesture) { perform(gesture, action: nil) }
    func perform(_ gesture: RecognizedGesture, action: GestureAction?) {
        lock.lock()
        entries.append((gesture, action))
        lock.unlock()
    }
}
