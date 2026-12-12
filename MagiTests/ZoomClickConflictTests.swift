import CoreGraphics
import Foundation
import XCTest

final class ZoomClickConflictTests: XCTestCase {
    @MainActor
    func testTwoFingerHoldStartsAndReleaseEndsLeftDrag() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }
        let executor = MockActionExecutor()
        let cursor = SendableCursorBox(CGPoint(x: 400, y: 400))
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { cursor.point }
        )
        var time: Double = 100.0
        let dt = 1.0 / 120.0
        let contacts = [
            TouchStreamFixture.touch(id: 1, x: 0.40, y: 0.55, size: 0.75),
            TouchStreamFixture.touch(id: 2, x: 0.60, y: 0.55, size: 0.75)
        ]

        // Rest 2 fingers stationary for > 0.28s (must not fire before mouse moves)
        for _ in 0..<40 {
            engine.simulateTouchFrame(
                device: TouchStreamFixture.magicMouseDevice,
                touches: contacts,
                timestamp: time
            )
            time += dt
        }
        XCTAssertEqual(executor.count(for: .twoFingerLeftDragStart), 0)

        // Move the mouse while still holding 2 stationary fingers -> starts left-button drag
        cursor.point = CGPoint(x: 408, y: 400)
        engine.simulateTouchFrame(
            device: TouchStreamFixture.magicMouseDevice,
            touches: contacts,
            timestamp: time
        )
        time += dt

        XCTAssertEqual(executor.count(for: .twoFingerLeftDragStart), 1)
        XCTAssertEqual(executor.count(for: .twoFingerLeftDragEnd), 0)

        engine.simulateTouchFrame(
            device: TouchStreamFixture.magicMouseDevice,
            touches: [],
            timestamp: time
        )

        XCTAssertEqual(executor.count(for: .twoFingerLeftDragStart), 1)
        XCTAssertEqual(executor.count(for: .twoFingerLeftDragEnd), 1)
    }

    @MainActor
    func testTwoFingerRestWithoutCursorMoveDoesNotTriggerLeftDrag() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }
        let executor = MockActionExecutor()
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { CGPoint(x: 300, y: 300) }
        )
        var time: Double = 10.0
        let dt = 1.0 / 120.0
        let contacts = [
            TouchStreamFixture.touch(id: 1, x: 0.40, y: 0.55, size: 0.75),
            TouchStreamFixture.touch(id: 2, x: 0.60, y: 0.55, size: 0.75)
        ]

        for _ in 0..<60 {
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: contacts, timestamp: time)
            time += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: time)

        XCTAssertEqual(executor.count(for: .twoFingerLeftDragStart), 0)
        XCTAssertEqual(executor.count(for: .twoFingerLeftDragEnd), 0)
    }

    @MainActor
    func testLiftingOneFingerImmediatelyEndsTwoFingerLeftDrag() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }
        let executor = MockActionExecutor()
        let cursor = SendableCursorBox(CGPoint(x: 500, y: 500))
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { cursor.point }
        )
        var time: Double = 20.0
        let dt = 1.0 / 120.0
        let twoContacts = [
            TouchStreamFixture.touch(id: 1, x: 0.40, y: 0.55, size: 0.75),
            TouchStreamFixture.touch(id: 2, x: 0.60, y: 0.55, size: 0.75)
        ]

        for _ in 0..<40 {
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: twoContacts, timestamp: time)
            time += dt
        }
        cursor.point = CGPoint(x: 510, y: 500)
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: twoContacts, timestamp: time)
        time += dt
        XCTAssertEqual(executor.count(for: .twoFingerLeftDragStart), 1)

        // Lift 1 finger (2 -> 1): drag must end immediately without waiting for empty surface
        engine.simulateTouchFrame(
            device: TouchStreamFixture.magicMouseDevice,
            touches: [twoContacts[0]],
            timestamp: time
        )
        time += dt
        XCTAssertEqual(executor.count(for: .twoFingerLeftDragEnd), 1)

        // Lift remaining finger: must not emit duplicate end or stray tap
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: time)
        XCTAssertEqual(executor.count(for: .twoFingerLeftDragEnd), 1)
        XCTAssertEqual(executor.count(for: .tapLeftClick), 0)
    }

    @MainActor
    func testDisablingOrStoppingReleasesActiveTwoFingerLeftDrag() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }
        let executor = MockActionExecutor()
        let cursor = SendableCursorBox(CGPoint(x: 200, y: 200))
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { cursor.point }
        )
        var time: Double = 30.0
        let dt = 1.0 / 120.0
        let twoContacts = [
            TouchStreamFixture.touch(id: 1, x: 0.40, y: 0.55, size: 0.75),
            TouchStreamFixture.touch(id: 2, x: 0.60, y: 0.55, size: 0.75)
        ]

        for _ in 0..<40 {
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: twoContacts, timestamp: time)
            time += dt
        }
        cursor.point = CGPoint(x: 210, y: 200)
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: twoContacts, timestamp: time)
        time += dt
        XCTAssertEqual(executor.count(for: .twoFingerLeftDragStart), 1)

        // Stop engine mid-drag -> must release left button
        engine.stop()
        XCTAssertEqual(executor.count(for: .twoFingerLeftDragEnd), 1)
    }

    @MainActor
    func testTwoFingerScrollSuppressionBlocksMagicMouseTwoFingerOnly() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }
        settings.allowTrackpadForTesting = true
        let executor = MockActionExecutor()
        let engine = GestureEngine(settings: settings, actionExecutor: executor)

        // 1 finger on Magic Mouse -> allow native 1-finger scrolling
        engine.simulateTouchFrame(
            device: TouchStreamFixture.magicMouseDevice,
            touches: [TouchStreamFixture.touch(id: 1, x: 0.50, y: 0.55)],
            timestamp: 1.0
        )
        XCTAssertFalse(engine.simulateShouldSuppressScrollWheelForTesting())

        // 2 fingers on Magic Mouse -> suppress macOS 2-finger scrolling
        engine.simulateTouchFrame(
            device: TouchStreamFixture.magicMouseDevice,
            touches: [
                TouchStreamFixture.touch(id: 1, x: 0.40, y: 0.55),
                TouchStreamFixture.touch(id: 2, x: 0.60, y: 0.55)
            ],
            timestamp: 1.05
        )
        XCTAssertTrue(engine.simulateShouldSuppressScrollWheelForTesting())

        // Disabled Magi -> never suppress scrolling
        settings.isEnabled = false
        XCTAssertFalse(engine.simulateShouldSuppressScrollWheelForTesting())
        settings.isEnabled = true

        // Lift fingers off Magic Mouse before switching to built-in trackpad
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: 1.08)

        // 2 fingers on built-in trackpad -> never block trackpad scrolling
        let builtInTrackpad = ConnectedTouchDevice(
            id: 99,
            name: "Trackpad tích hợp",
            isMagicMouse: false,
            isBuiltIn: true,
            familyID: 108
        )
        engine.simulateTouchFrame(
            device: builtInTrackpad,
            touches: [
                TouchStreamFixture.touch(id: 1, x: 0.40, y: 0.55),
                TouchStreamFixture.touch(id: 2, x: 0.60, y: 0.55)
            ],
            timestamp: 1.10
        )
        XCTAssertFalse(engine.simulateShouldSuppressScrollWheelForTesting())
    }


    @MainActor
    func testSingleFingerSideClickUsesTouchZoneForLeftAndRightClick() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }
        settings.singleFingerSideClick = true
        XCTAssertFalse(settings.singleFingerTapToClick)

        let executor = MockActionExecutor()
        let engine = GestureEngine(settings: settings, actionExecutor: executor)
        var time: Double = 5.0
        let dt = 1.0 / 120.0

        // x = 0.52 is still in the ergonomic left zone (< 0.56); x = 0.75 is right zone
        for x: Float in [0.52, 0.75] {
            for _ in 0..<8 {
                let contact = TouchStreamFixture.touch(id: 1, x: x, y: 0.55)
                engine.simulateTouchFrame(
                    device: TouchStreamFixture.magicMouseDevice,
                    touches: [contact],
                    timestamp: time
                )
                time += dt
            }
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: time)
            time += 0.04
        }

        // Tail/palm graze (y < 0.22) must be rejected
        for _ in 0..<8 {
            let tailContact = TouchStreamFixture.touch(id: 1, x: 0.75, y: 0.15)
            engine.simulateTouchFrame(
                device: TouchStreamFixture.magicMouseDevice,
                touches: [tailContact],
                timestamp: time
            )
            time += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: time)

        XCTAssertEqual(executor.count(for: .sideClickLeft), 1)
        XCTAssertEqual(executor.count(for: .sideClickRight), 1)
    }

    @MainActor
    func testSideClickSupportsRestingFingerTapWithoutStrayReleaseClick() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }
        settings.singleFingerSideClick = true

        let executor = MockActionExecutor()
        let engine = GestureEngine(settings: settings, actionExecutor: executor)
        var time: Double = 50.0
        let dt = 1.0 / 120.0

        let restingIndex = TouchStreamFixture.touch(id: 1, x: 0.30, y: 0.55)
        let tappingMiddle = TouchStreamFixture.touch(id: 2, x: 0.75, y: 0.55)

        // Rest index finger on left side
        for _ in 0..<10 {
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [restingIndex], timestamp: time)
            time += dt
        }

        // Tap middle finger on right side while index stays resting (1 -> 2 -> 1)
        for _ in 0..<6 {
            engine.simulateTouchFrame(
                device: TouchStreamFixture.magicMouseDevice,
                touches: [restingIndex, tappingMiddle],
                timestamp: time
            )
            time += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [restingIndex], timestamp: time)
        time += dt

        XCTAssertEqual(executor.count(for: .sideClickRight), 1)
        XCTAssertEqual(executor.count(for: .sideClickLeft), 0)

        // Lift resting index finger afterwards -> must NOT fire a stray left click
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: time)
        XCTAssertEqual(executor.count(for: .sideClickRight), 1)
        XCTAssertEqual(executor.count(for: .sideClickLeft), 0)
    }

    @MainActor
    func testSideClickSupportsRapidRestingDoubleTapCustomSplitAndHighSpeedJitter() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }
        settings.singleFingerSideClick = true
        settings.sideClickSplit = .wideLeft62
        settings.setMagicMouseCursorSpeed(6.0)
        settings.setMagicMouseCursorSpeedEnabled(true)

        let executor = MockActionExecutor()
        let cursor = SendableCursorBox(CGPoint(x: 400, y: 400))
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { cursor.point }
        )
        var time: Double = 60.0
        let dt = 1.0 / 120.0

        let restingMiddle = TouchStreamFixture.touch(id: 1, x: 0.78, y: 0.55)
        let tappingIndex = TouchStreamFixture.touch(id: 2, x: 0.59, y: 0.55) // left under 62/38 split

        for _ in 0..<8 {
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [restingMiddle], timestamp: time)
            time += dt
        }

        // First rapid tap with 22pt micro-jitter (allowed at 6.0 speed)
        for _ in 0..<5 {
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [restingMiddle, tappingIndex], timestamp: time)
            time += dt
        }
        cursor.point = CGPoint(x: 422, y: 400)
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [restingMiddle], timestamp: time)

        // 50ms gap then second rapid tap -> must still register double-tap!
        time += 0.05
        for _ in 0..<5 {
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [restingMiddle, tappingIndex], timestamp: time)
            time += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [restingMiddle], timestamp: time)

        XCTAssertEqual(executor.count(for: .sideClickLeft), 2)
        XCTAssertEqual(executor.count(for: .sideClickRight), 0)
    }

    @MainActor
    func testSingleFingerTapModesAreMutuallyExclusiveAndGroupStateIncludesSideClick() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }

        settings.singleFingerSideClick = true
        XCTAssertFalse(settings.singleFingerTapToClick)
        XCTAssertTrue(settings.isTapToClickGroupEnabled)

        settings.singleFingerTapToClick = true
        XCTAssertFalse(settings.singleFingerSideClick)

        settings.singleFingerSideClick = true
        settings.isTapToClickGroupEnabled = false
        XCTAssertFalse(settings.singleFingerTapToClick)
        XCTAssertFalse(settings.singleFingerSideClick)
        XCTAssertFalse(settings.twoFingerTapRightClick)
    }

    @MainActor
    func testConflictingPersistedSingleFingerModesRestoreWithSideClickOnly() {
        let suite = "com.sasuke.MagiTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { cleanupIsolatedDefaults(suiteName: suite) }
        defaults.set(true, forKey: "singleFingerTapToClick")
        defaults.set(true, forKey: "singleFingerSideClick")

        let settings = GestureSettings(defaults: defaults)

        XCTAssertFalse(settings.singleFingerTapToClick)
        XCTAssertTrue(settings.singleFingerSideClick)
        XCTAssertFalse(defaults.bool(forKey: "singleFingerTapToClick"))
    }

    // 1. Resting one finger while moving/pressing the other finger to click MUST NOT trigger Zoom
    @MainActor
    func testStationaryFingerPlusMovingClickingFingerDoesNotTriggerZoom() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { CGPoint(x: 300, y: 300) }
        )

        var t: Double = 10.0
        let dt = 1.0 / 120.0

        for step in 0..<16 {
            let progress = Float(step) / 15.0
            let indexFinger = TouchStreamFixture.touch(id: 1, x: 0.25, y: 0.60)
            let middleFinger = TouchStreamFixture.touch(id: 2, x: 0.52 + progress * 0.26, y: 0.58)
            engine.simulateTouchFrame(
                device: TouchStreamFixture.magicMouseDevice,
                touches: [indexFinger, middleFinger],
                timestamp: t
            )
            t += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: t)

        XCTAssertEqual(executor.count(for: .pinch2FZoomIn), 0, "1 ngón tì yên + 1 ngón trượt để bấm không được phép kích hoạt Zoom In.")
        XCTAssertEqual(executor.count(for: .pinch2FZoomOut), 0, "1 ngón tì yên + 1 ngón trượt để bấm không được phép kích hoạt Zoom Out.")
        XCTAssertEqual(executor.count(for: .tapRightClick), 0, "Ngón tay đã dịch chuyển xa không được kích hoạt nhầm Right Click.")
    }

    // 2. Active physical mouse click MUST completely block Pinch Zoom and Tap-to-Click
    @MainActor
    func testPhysicalButtonPressBlocksZoomAndTapToClick() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { CGPoint(x: 400, y: 400) }
        )

        var t: Double = 20.0
        engine.simulatePhysicalButtonStateForTesting(isPressed: true)

        let dt = 1.0 / 120.0
        for step in 0..<16 {
            let p = Float(step) / 15.0
            let halfSpan: Float = 0.08 + p * 0.22
            let c1 = TouchStreamFixture.touch(id: 1, x: 0.50 - halfSpan, y: 0.50)
            let c2 = TouchStreamFixture.touch(id: 2, x: 0.50 + halfSpan, y: 0.50)
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [c1, c2], timestamp: t)
            t += dt
        }
        engine.simulatePhysicalButtonStateForTesting(isPressed: false)
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: t)

        XCTAssertEqual(executor.totalCount, 0, "Khi đang nhấn nút chuột vật lý thì tuyệt đối không được bắn thêm Zoom hay Tap-to-Click.")
    }

    // 3. Finger bounce immediately after Pinch Zoom MUST NOT misfire Left Click or Right Click
    @MainActor
    func testFingerReleaseBounceAfterPinchZoomDoesNotTriggerAccidentalClick() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { CGPoint(x: 500, y: 500) }
        )

        var t: Double = 50.0
        let dt = 1.0 / 120.0

        for step in 0..<16 {
            let p = Float(step) / 15.0
            let halfSpan: Float = 0.08 + p * 0.22
            let c1 = TouchStreamFixture.touch(id: 1, x: 0.50 - halfSpan, y: 0.50)
            let c2 = TouchStreamFixture.touch(id: 2, x: 0.50 + halfSpan, y: 0.50)
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [c1, c2], timestamp: t)
            t += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: t)
        XCTAssertGreaterThanOrEqual(executor.count(for: .pinch2FZoomIn), 1)

        t += 0.06
        for _ in 0..<5 {
            let bounce = [TouchStreamFixture.touch(id: 9, x: 0.30, y: 0.55)]
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: bounce, timestamp: t)
            t += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: t)

        XCTAssertEqual(executor.count(for: .tapLeftClick), 0, "Nhấc tay nảy cảm ứng ngay sau khi Zoom không được bắn nhầm Left Click.")
        XCTAssertEqual(executor.count(for: .tapRightClick), 0, "Nhấc tay ngay sau khi Zoom không được bắn nhầm Right Click.")
    }

    // 4. Small / aborted 2-finger pinch attempt MUST NOT misfire as 2-Finger Right Click
    @MainActor
    func testSmallAbortedPinchDoesNotMisfireAsTwoFingerRightClick() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { CGPoint(x: 300, y: 300) }
        )

        var t: Double = 80.0
        let dt = 1.0 / 120.0

        for step in 0..<10 {
            let p = Float(step) / 9.0
            let delta = p * 0.036
            let c1 = TouchStreamFixture.touch(id: 1, x: 0.30 + delta, y: 0.55)
            let c2 = TouchStreamFixture.touch(id: 2, x: 0.70 - delta, y: 0.55)
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [c1, c2], timestamp: t)
            t += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: t)

        XCTAssertEqual(executor.count(for: .tapRightClick), 0, "Thao tác chụm nhẹ 2 ngón chưa tới ngưỡng Zoom không được biến thành Right Click.")
    }

    // 5. Hovering over a button with 2 resting fingers then double-clicking MUST NOT trigger Zoom or Right-Click
    @MainActor
    func testHoverWithTwoFingersThenDoubleClickDoesNotZoomOrRightClick() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { CGPoint(x: 420, y: 260) }
        )

        var t: Double = 120.0
        let dt = 1.0 / 120.0

        // Phase A: Hover over button for 0.5s (60 frames) with slow resting drift + idle hover
        for step in 0..<60 {
            let drift = min(Float(step) * 0.002, 0.07) // slowly drifted 0.07 apart, then rests still for last 25 frames
            let c1 = TouchStreamFixture.touch(id: 1, x: 0.32 - drift, y: 0.60)
            let c2 = TouchStreamFixture.touch(id: 2, x: 0.64 + drift, y: 0.58)
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [c1, c2], timestamp: t)
            t += dt
        }

        // Phase B: Physical Click #1 (4 frames pad deformation before switch closes, then click down/up)
        for step in 0..<4 {
            let deform = Float(step) * 0.015
            let c1 = TouchStreamFixture.touch(id: 1, x: 0.25 - deform, y: 0.60)
            let c2 = TouchStreamFixture.touch(id: 2, x: 0.71 + deform, y: 0.58)
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [c1, c2], timestamp: t)
            t += dt
        }
        engine.simulatePhysicalButtonStateForTesting(isPressed: true)
        t += 0.05
        engine.simulatePhysicalButtonStateForTesting(isPressed: false)

        // Phase C: 280ms between Click #1 and Click #2 (fingers bounce & re-land for Click #2)
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: t)
        t += 0.28
        for _ in 0..<8 {
            let c1 = TouchStreamFixture.touch(id: 3, x: 0.28, y: 0.60)
            let c2 = TouchStreamFixture.touch(id: 4, x: 0.70, y: 0.58)
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [c1, c2], timestamp: t)
            t += dt
        }
        engine.simulatePhysicalButtonStateForTesting(isPressed: true)
        t += 0.05
        engine.simulatePhysicalButtonStateForTesting(isPressed: false)

        // Phase D: Post-double-click finger bounce 320ms later (within 700ms lockout)
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: t)
        t += 0.32
        for _ in 0..<7 {
            let c1 = TouchStreamFixture.touch(id: 5, x: 0.30, y: 0.60)
            let c2 = TouchStreamFixture.touch(id: 6, x: 0.68, y: 0.58)
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [c1, c2], timestamp: t)
            t += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: t)

        XCTAssertTrue(engine.simulateShouldSuppressNativeSmartZoomForTesting(), "Phải chặn macOS Smart Zoom khi đang click 2 lần trên Magic Mouse.")
        XCTAssertEqual(executor.count(for: .pinch2FZoomIn), 0, "Kê chuột click 2 lần không được phép kích hoạt Zoom In.")
        XCTAssertEqual(executor.count(for: .pinch2FZoomOut), 0, "Kê chuột click 2 lần không được phép kích hoạt Zoom Out.")
        XCTAssertEqual(executor.count(for: .tapRightClick), 0, "Click 2 lần mở menu không được phép bắn thêm Chuột phải.")
    }

    // 6. Double-tapping 1 finger to open a menu where 2nd finger brushes for 2 frames MUST NOT fire Right-Click
    @MainActor
    func testDoubleTapWithBriefSecondFingerGrazeCompletesDoubleClickWithoutRightClick() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { CGPoint(x: 350, y: 220) }
        )

        var t: Double = 200.0
        let dt = 1.0 / 120.0

        // Tap #1: clean 1-finger tap (opens menu)
        TouchStreamFixture.simulateTap(fingers: 1, on: engine, time: &t)
        XCTAssertEqual(executor.count(for: .tapLeftClick), 1)

        // Tap #2 (140ms later): index finger taps for 8 frames, hovering middle finger grazes shell on frames 3..4
        t += 0.10
        for step in 0..<8 {
            var contacts = [TouchStreamFixture.touch(id: 10, x: 0.34, y: 0.58, size: 0.65)]
            if step == 3 || step == 4 {
                contacts.append(TouchStreamFixture.touch(id: 11, x: 0.66, y: 0.54, size: 0.24))
            }
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: contacts, timestamp: t)
            t += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: t)

        XCTAssertTrue(engine.simulateShouldSuppressNativeSmartZoomForTesting(), "Phải chặn macOS Smart Zoom khi dùng 1-finger double-tap.")
        XCTAssertEqual(executor.count(for: .tapRightClick), 0, "Ngón giữa quệt nhẹ khi tap lần 2 không được bắn nhầm Chuột phải.")
        XCTAssertEqual(executor.count(for: .tapLeftClick), 2, "Phải hoàn thành trọn vẹn 2 lần Left Click.")
    }
}
