import CoreGraphics
import Foundation
import XCTest

final class MemoryLeakTests: XCTestCase {

    // MARK: - 1. GestureSettings ARC Deallocation

    @MainActor
    func testRestoreRecommendedDefaultsDisablesExperimentalTrackpadAndSideZones() {
        let (settings, suiteName) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suiteName) }

        settings.allowTrackpadForTesting = true
        settings.singleFingerSideClick = true
        settings.gesturePreviewEnabled = false
        settings.twoFingerLeftDrag = false
        settings.restoreRecommendedDefaults()

        XCTAssertFalse(settings.allowTrackpadForTesting)
        XCTAssertFalse(settings.singleFingerSideClick)
        XCTAssertTrue(settings.gesturePreviewEnabled)
        XCTAssertTrue(settings.twoFingerLeftDrag)
    }

    @MainActor
    func testGestureSettingsDeallocatesWithoutLeak() {
        weak var weakSettings: GestureSettings?
        var suiteName = ""

        autoreleasepool {
            let (settings, suite) = makeIsolatedSettings()
            suiteName = suite
            weakSettings = settings

            for i in 0..<50 {
                settings.isEnabled = (i % 2 == 0)
                settings.sensitivity = SensitivityPreset.allCases[i % SensitivityPreset.allCases.count]
                settings.isMiddleClickGroupEnabled.toggle()
                settings.isTapToClickGroupEnabled.toggle()
                settings.isSwipeGroupEnabled.toggle()
                settings.isPinchGroupEnabled.toggle()
                _ = settings.currentSnapshot()
            }
            settings.restoreRecommendedDefaults()
        }

        drainMainRunLoop(seconds: 0.02)
        cleanupIsolatedDefaults(suiteName: suiteName)

        XCTAssertNil(weakSettings, "GestureSettings bị rò rỉ bộ nhớ (retain cycle) sau khi ra khỏi scope.")
    }

    // MARK: - 2. ActionExecutor Dynamic Library Lifecycle

    func testActionExecutorDeallocatesWithoutLeak() {
        weak var weakExecutor: ActionExecutor?

        autoreleasepool {
            let executor = ActionExecutor()
            weakExecutor = executor
        }

        XCTAssertNil(weakExecutor, "ActionExecutor không giải phóng bộ nhớ sau khi thoát scope.")
    }

    // MARK: - 3. EventTapManager Closure Capture & Teardown

    @MainActor
    func testEventTapManagerLifecycleDoesNotLeak() {
        weak var weakTapManager: EventTapManager?

        autoreleasepool {
            let manager = EventTapManager()
            weakTapManager = manager

            manager.onPhysicalClickDetected = { [weak manager] in
                _ = manager?.isTapActive
            }
            manager.shouldRemapPhysicalClickToMiddle = {
                nil
            }
            manager.onPhysicalMiddleClickTriggered = { _ in }

            // Start/stop repeatedly (safe whether Accessibility is granted or not)
            for _ in 0..<10 {
                _ = manager.start()
                manager.stop()
            }
        }

        drainMainRunLoop(seconds: 0.02)
        XCTAssertNil(weakTapManager, "EventTapManager bị retain cycle hoặc chưa đóng CFMachPort/CFRunLoopSource.")
    }

    // MARK: - 4. MultitouchBridge CFRetain / CFRelease Balance

    @MainActor
    func testMultitouchBridgeRepeatedRefreshAndStopDoesNotLeak() {
        weak var weakBridge: MultitouchBridge?

        autoreleasepool {
            let bridge = MultitouchBridge()
            weakBridge = bridge

            bridge.onDevicesChanged = { _ in }
            bridge.onFrame = { _, _, _ in }

            bridge.start()
            for _ in 0..<20 {
                bridge.refreshDevices()
            }
            bridge.stop()
        }

        drainMainRunLoop(seconds: 0.05)
        XCTAssertNil(weakBridge, "MultitouchBridge bị rò rỉ bộ nhớ sau chu kỳ start -> refreshDevices -> stop.")
    }

    // MARK: - 5. GestureEngine Full Start -> Active Stream -> Stop Lifecycle

    @MainActor
    func testGestureEngineStartAndStopDeallocatesAllCollaborators() {
        weak var weakEngine: GestureEngine?
        weak var weakSettings: GestureSettings?
        weak var weakExecutor: MockActionExecutor?
        var suiteName = ""

        autoreleasepool {
            let (settings, suite) = makeIsolatedSettings()
            suiteName = suite
            let executor = MockActionExecutor()
            let engine = GestureEngine(
                settings: settings,
                actionExecutor: executor,
                cursorLocationProvider: { CGPoint(x: 400, y: 300) }
            )

            weakSettings = settings
            weakExecutor = executor
            weakEngine = engine

            engine.start()

            var timestamp: Double = 100.0
            TouchStreamFixture.simulateTap(fingers: 1, on: engine, time: &timestamp)
            TouchStreamFixture.simulateTap(fingers: 2, on: engine, time: &timestamp)
            TouchStreamFixture.simulateTap(fingers: 3, on: engine, time: &timestamp)
            TouchStreamFixture.simulateTwoFingerHorizontalSwipe(on: engine, swipeRight: true, time: &timestamp)
            TouchStreamFixture.simulateThreeFingerSwipe(on: engine, dxTotal: -0.30, dyTotal: 0.0, time: &timestamp)
            TouchStreamFixture.simulateTwoFingerPinch(on: engine, zoomIn: true, time: &timestamp)

            // Trigger device filter callback closure to test settings <-> engine closure wiring
            settings.allowTrackpadForTesting.toggle()
            settings.allowTrackpadForTesting.toggle()

            engine.stop()
        }

        // Allow pending MainActor Tasks and cancelled poll Task to drain cleanly
        drainMainRunLoop(seconds: 0.08)
        cleanupIsolatedDefaults(suiteName: suiteName)

        XCTAssertNil(weakEngine, "GestureEngine bị retain cycle — kiểm tra các closure [weak self] và Task polling.")
        XCTAssertNil(weakSettings, "GestureSettings bị giữ lại sau khi GestureEngine đã giải phóng.")
        XCTAssertNil(weakExecutor, "ActionExecutor bị giữ lại sau khi GestureEngine đã giải phóng.")
    }

    // MARK: - 6. GestureEngine Implicit Deinit Without Explicit stop()

    @MainActor
    func testGestureEngineDeallocatesEvenWithoutExplicitStopCall() {
        weak var weakEngine: GestureEngine?
        var suiteName = ""

        autoreleasepool {
            let (settings, suite) = makeIsolatedSettings()
            suiteName = suite
            let executor = MockActionExecutor()
            let engine = GestureEngine(
                settings: settings,
                actionExecutor: executor,
                cursorLocationProvider: { .zero }
            )
            weakEngine = engine

            // Start background polling task & bridges, then exit scope WITHOUT calling engine.stop()
            engine.start()
            var t: Double = 10.0
            TouchStreamFixture.simulateTap(fingers: 3, on: engine, time: &t)
        }

        drainMainRunLoop(seconds: 0.08)
        cleanupIsolatedDefaults(suiteName: suiteName)

        XCTAssertNil(
            weakEngine,
            "GestureEngine bị giữ sống bởi permissionPollTask hoặc bridge callback khi không gọi stop() thủ công."
        )
    }

    // MARK: - 7. Bounded Collections Under High-Volume & Pathological Touch IDs

    @MainActor
    func testBoundedHistoryAndFingerTrackingDictionariesNeverGrowUnbounded() {
        let (settings, suiteName) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suiteName) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { CGPoint(x: 200, y: 200) }
        )

        var t: Double = 1.0

        // 1. Trigger 1,500 gestures and verify recentGestures history never exceeds maxHistoryEntries (8)
        for i in 0..<1_500 {
            let fingers = (i % 3) + 1
            TouchStreamFixture.simulateTap(fingers: fingers, on: engine, time: &t)
        }
        drainMainRunLoop(seconds: 0.06)

        XCTAssertEqual(executor.totalCount, 1_500, "Phải nhận diện đủ 1.500 thao tác tap.")
        XCTAssertLessThanOrEqual(
            engine.recentGestures.count,
            GestureEngine.maxHistoryEntries,
            "Danh sách recentGestures vượt quá giới hạn tối đa gây tích tụ RAM."
        )

        // 2. Feed pathological continuous touch stream with 1,000 rotating pathIndex IDs without lifting
        for spoofedID in 1...1_000 {
            let noisyTouches = [
                TouchStreamFixture.touch(id: Int32(spoofedID), x: 0.45, y: 0.50),
                TouchStreamFixture.touch(id: Int32(spoofedID + 10_000), x: 0.60, y: 0.50)
            ]
            engine.simulateTouchFrame(
                device: TouchStreamFixture.magicMouseDevice,
                touches: noisyTouches,
                timestamp: t
            )
            t += (1.0 / 120.0)

            let counts = engine.trackedSlotCountsForTesting()
            XCTAssertLessThanOrEqual(
                counts.initialCount,
                GestureEngine.maxTrackedFingerSlots,
                "initialPositions dictionary tăng không giới hạn khi gặp nhiễu ID ngón tay."
            )
            XCTAssertLessThanOrEqual(
                counts.anchorCount,
                GestureEngine.maxTrackedFingerSlots,
                "anchorPositions dictionary tăng không giới hạn."
            )
        }

        // 3. Release all fingers and confirm internal tracking buffers clear back to 0
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: t)
        let afterRelease = engine.trackedSlotCountsForTesting()
        XCTAssertEqual(afterRelease.initialCount, 0)
        XCTAssertEqual(afterRelease.anchorCount, 0)
        XCTAssertEqual(afterRelease.currentContactsCount, 0)
    }
}
