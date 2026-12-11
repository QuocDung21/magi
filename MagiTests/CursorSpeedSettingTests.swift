import Foundation
import XCTest

@MainActor
final class CursorSpeedSettingTests: XCTestCase {
    private func makeDefaults() -> (UserDefaults, String) {
        let suiteName = "com.sasuke.MagiTests.CursorSpeed.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (defaults, suiteName)
    }

    func testDisabledByDefaultDoesNotModifySystemSpeed() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = StubCursorSpeedController(speed: 1.5)
        let monitor = StubMouseActivityMonitor(initiallyConnected: true)
        let settings = GestureSettings(
            defaults: defaults,
            cursorSpeedController: controller,
            mouseActivityMonitor: monitor
        )

        settings.startCursorSpeedManagement()

        XCTAssertFalse(settings.magicMouseCursorSpeedEnabled)
        XCTAssertFalse(settings.isMagicMouseCursorSpeedApplied)
        XCTAssertEqual(controller.speed, 1.5)
        XCTAssertEqual(controller.writeCount, 0)
    }

    func testEnablingAppliesMagicMouseSpeedAboveSystemCapAndRestoresOnDisable() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = StubCursorSpeedController(speed: 1.5)
        let monitor = StubMouseActivityMonitor(initiallyConnected: true)
        let settings = GestureSettings(
            defaults: defaults,
            cursorSpeedController: controller,
            mouseActivityMonitor: monitor
        )

        settings.startCursorSpeedManagement()
        settings.setMagicMouseCursorSpeed(4.5)
        settings.setMagicMouseCursorSpeedEnabled(true)

        XCTAssertTrue(settings.isMagicMouseCursorSpeedApplied)
        XCTAssertEqual(controller.speed, 4.5)
        XCTAssertNil(settings.cursorTrackingSpeedError)

        settings.setMagicMouseCursorSpeedEnabled(false)

        XCTAssertFalse(settings.isMagicMouseCursorSpeedApplied)
        XCTAssertEqual(controller.speed, 1.5)
    }

    func testAutoSwitchesBetweenMagicMouseAndOtherMouse() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = StubCursorSpeedController(speed: 1.2)
        let monitor = StubMouseActivityMonitor(initiallyConnected: true)
        let settings = GestureSettings(
            defaults: defaults,
            cursorSpeedController: controller,
            mouseActivityMonitor: monitor
        )

        settings.startCursorSpeedManagement()
        settings.setMagicMouseCursorSpeed(4.8)
        settings.setMagicMouseCursorSpeedEnabled(true)
        XCTAssertEqual(controller.speed, 4.8)

        // Switching to another mouse restores original system speed
        monitor.emitActivity(.otherMouse)
        XCTAssertFalse(settings.isMagicMouseCursorSpeedApplied)
        XCTAssertEqual(controller.speed, 1.2)

        // Moving Magic Mouse again re-applies dedicated speed
        monitor.emitActivity(.magicMouse)
        XCTAssertTrue(settings.isMagicMouseCursorSpeedApplied)
        XCTAssertEqual(controller.speed, 4.8)
    }

    func testDisconnectRestoresBaselineAndReconnectReapplies() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = StubCursorSpeedController(speed: 2.0)
        let monitor = StubMouseActivityMonitor(initiallyConnected: true)
        let settings = GestureSettings(
            defaults: defaults,
            cursorSpeedController: controller,
            mouseActivityMonitor: monitor
        )

        settings.startCursorSpeedManagement()
        settings.setMagicMouseCursorSpeed(5.0)
        settings.setMagicMouseCursorSpeedEnabled(true)
        XCTAssertEqual(controller.speed, 5.0)

        monitor.emitConnectionChange(false)
        XCTAssertFalse(settings.isMagicMouseCursorSpeedApplied)
        XCTAssertEqual(controller.speed, 2.0)

        // Reconnect should re-apply dedicated speed
        monitor.emitConnectionChange(true)
        XCTAssertTrue(settings.isMagicMouseCursorSpeedApplied)
        XCTAssertEqual(controller.speed, 5.0)
    }

    func testSystemWakeReappliesSpeedAfterOSReset() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = StubCursorSpeedController(speed: 1.8)
        let monitor = StubMouseActivityMonitor(initiallyConnected: true)
        let settings = GestureSettings(
            defaults: defaults,
            cursorSpeedController: controller,
            mouseActivityMonitor: monitor
        )

        settings.startCursorSpeedManagement()
        settings.setMagicMouseCursorSpeed(4.2)
        settings.setMagicMouseCursorSpeedEnabled(true)
        XCTAssertEqual(controller.speed, 4.2)

        // Simulate macOS resetting HID acceleration during sleep
        controller.simulateExternalSystemSpeedChange(1.8)
        monitor.emitWake()

        XCTAssertTrue(settings.isMagicMouseCursorSpeedApplied)
        XCTAssertEqual(controller.speed, 4.2)
    }

    func testStopManagementRestoresBaselineForAppTermination() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = StubCursorSpeedController(speed: 1.4)
        let monitor = StubMouseActivityMonitor(initiallyConnected: true)
        let settings = GestureSettings(
            defaults: defaults,
            cursorSpeedController: controller,
            mouseActivityMonitor: monitor
        )

        settings.startCursorSpeedManagement()
        settings.setMagicMouseCursorSpeed(5.2)
        settings.setMagicMouseCursorSpeedEnabled(true)
        XCTAssertEqual(controller.speed, 5.2)

        settings.stopCursorSpeedManagement()

        XCTAssertFalse(settings.isMagicMouseCursorSpeedApplied)
        XCTAssertEqual(controller.speed, 1.4)
        XCTAssertTrue(monitor.didStop)
    }

    func testSliderInputIsClampedToExtendedRange() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = StubCursorSpeedController(speed: 1.5)
        let monitor = StubMouseActivityMonitor(initiallyConnected: true)
        let settings = GestureSettings(
            defaults: defaults,
            cursorSpeedController: controller,
            mouseActivityMonitor: monitor
        )

        settings.startCursorSpeedManagement()
        settings.setMagicMouseCursorSpeedEnabled(true)

        settings.setMagicMouseCursorSpeed(9.5)
        XCTAssertEqual(settings.magicMouseCursorSpeed, SystemCursorSpeedController.range.upperBound)
        XCTAssertEqual(controller.speed, SystemCursorSpeedController.range.upperBound)

        settings.setMagicMouseCursorSpeed(0.1)
        XCTAssertEqual(settings.magicMouseCursorSpeed, SystemCursorSpeedController.range.lowerBound)
        XCTAssertEqual(controller.speed, SystemCursorSpeedController.range.lowerBound)

        settings.resetMagicMouseCursorSpeed()
        XCTAssertEqual(settings.magicMouseCursorSpeed, SystemCursorSpeedController.defaultSpeed)
        XCTAssertEqual(controller.speed, SystemCursorSpeedController.defaultSpeed)
    }

    func testFailedWriteReportsErrorAndDoesNotMarkOverrideApplied() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = StubCursorSpeedController(speed: 1.4, failsWrites: true)
        let monitor = StubMouseActivityMonitor(initiallyConnected: true)
        let settings = GestureSettings(
            defaults: defaults,
            cursorSpeedController: controller,
            mouseActivityMonitor: monitor
        )

        settings.startCursorSpeedManagement()
        settings.setMagicMouseCursorSpeed(4.0)
        settings.setMagicMouseCursorSpeedEnabled(true)

        XCTAssertFalse(settings.isMagicMouseCursorSpeedApplied)
        XCTAssertEqual(controller.speed, 1.4)
        XCTAssertNotNil(settings.cursorTrackingSpeedError)
    }
}

@MainActor
private final class StubCursorSpeedController: CursorSpeedControlling {
    private(set) var speed: Double
    private(set) var writeCount: Int = 0
    private let failsWrites: Bool

    var isAvailable: Bool { !failsWrites }

    init(speed: Double, failsWrites: Bool = false) {
        self.speed = speed
        self.failsWrites = failsWrites
    }

    func currentSpeed() -> Double? {
        speed
    }

    func setSpeed(_ speed: Double) throws {
        if failsWrites {
            throw CursorSpeedPreferenceError.writeFailed
        }
        self.speed = speed
        writeCount += 1
    }

    func simulateExternalSystemSpeedChange(_ speed: Double) {
        self.speed = speed
    }
}

@MainActor
private final class StubMouseActivityMonitor: MouseActivityMonitoring {
    var onMouseActivity: ((MouseDeviceKind) -> Void)?
    var onMagicMouseConnectionChanged: ((Bool) -> Void)?
    var onSystemDidWake: (() -> Void)?

    private let initiallyConnected: Bool
    private(set) var didStart: Bool = false
    private(set) var didStop: Bool = false

    init(initiallyConnected: Bool) {
        self.initiallyConnected = initiallyConnected
    }

    func start() -> Bool {
        didStart = true
        onMagicMouseConnectionChanged?(initiallyConnected)
        return true
    }

    func stop() {
        didStop = true
    }

    func emitActivity(_ kind: MouseDeviceKind) {
        onMouseActivity?(kind)
    }

    func emitConnectionChange(_ connected: Bool) {
        onMagicMouseConnectionChanged?(connected)
    }

    func emitWake() {
        onSystemDidWake?()
    }
}
