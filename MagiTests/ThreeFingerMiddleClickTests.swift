import CoreGraphics
import Foundation
import XCTest

final class ThreeFingerMiddleClickTests: XCTestCase {

    // 1. Realistic human staggered 3-finger tap (1 -> 2 -> 3 -> 2 -> 1 -> 0) with light rim ring finger & pad roll
    @MainActor
    func testRealisticStaggeredThreeFingerTapWithLightRingFingerFiresMiddleClick() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { CGPoint(x: 400, y: 300) }
        )

        var t: Double = 10.0
        let dt = 1.0 / 120.0

        // Middle finger touches crest first (3 frames = 25ms)
        for _ in 0..<3 {
            let middle = TouchStreamFixture.touch(id: 2, x: 0.48, y: 0.62, state: 4, size: 0.85)
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [middle], timestamp: t)
            t += dt
        }

        // Index finger joins (7 frames = 58ms -> 83ms total before ring finger arrives!)
        for _ in 0..<7 {
            let index = TouchStreamFixture.touch(id: 1, x: 0.22, y: 0.58, state: 5, size: 0.72)
            let middle = TouchStreamFixture.touch(id: 2, x: 0.48, y: 0.62, state: 5, size: 0.90)
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [index, middle], timestamp: t)
            t += dt
        }

        // Shorter ring finger touches right curved rim lightly (size = 0.08 < minTouchSize 0.16, state = 3)
        // with natural pad roll (0.056 > 0.042 single-finger limit) for 5 frames
        for step in 0..<5 {
            let roll = Float(step) * 0.014 // up to 0.056 roll on steep right rim
            let index = TouchStreamFixture.touch(id: 1, x: 0.22, y: 0.58, state: 5, size: 0.75)
            let middle = TouchStreamFixture.touch(id: 2, x: 0.48, y: 0.62, state: 5, size: 0.92)
            let ringRim = TouchStreamFixture.touch(id: 3, x: 0.84 + roll, y: 0.48, state: 3, size: 0.08)
            engine.simulateTouchFrame(
                device: TouchStreamFixture.magicMouseDevice,
                touches: [index, middle, ringRim],
                timestamp: t
            )
            t += dt
        }

        // Index finger lifts first leaving Middle + Ring (different 2-finger pair with wider spread!) for 6 frames
        for _ in 0..<6 {
            let middle = TouchStreamFixture.touch(id: 2, x: 0.49, y: 0.62, state: 5, size: 0.80)
            let ring = TouchStreamFixture.touch(id: 3, x: 0.89, y: 0.48, state: 4, size: 0.20)
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [middle, ring], timestamp: t)
            t += dt
        }

        // Middle finger lingers 6 more frames (~230ms+ total duration > 220ms 1F limit), then lifts
        for _ in 0..<6 {
            let middle = TouchStreamFixture.touch(id: 2, x: 0.49, y: 0.62, state: 5, size: 0.50)
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [middle], timestamp: t)
            t += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: t)

        XCTAssertEqual(executor.count(for: .tapMiddleClick), 1, "Chạm 3 ngón lệch nhịp tự nhiên trên Magic Mouse phải kích hoạt Middle Click.")
        XCTAssertEqual(executor.count(for: .tapRightClick), 0)
        XCTAssertEqual(executor.count(for: .pinch3FShowDesktop), 0)
    }

    // 2. Physical 3-finger click with light ring-finger rim contact & momentary rim flicker before switch closes
    @MainActor
    func testPhysicalThreeFingerClickWithRimRingFingerRemapsToMiddleClick() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { CGPoint(x: 400, y: 300) }
        )

        var t: Double = 40.0
        let dt = 1.0 / 120.0

        // 3 fingers placed (ring finger light on right rim: size = 0.07, state = 3)
        for step in 0..<5 {
            let expand = Float(step) * 0.012
            let contacts = [
                TouchStreamFixture.touch(id: 1, x: 0.20 - expand, y: 0.58, state: 5, size: 0.80),
                TouchStreamFixture.touch(id: 2, x: 0.50, y: 0.64, state: 5, size: 0.95),
                TouchStreamFixture.touch(id: 3, x: 0.86 + expand, y: 0.50, state: 3, size: 0.07)
            ]
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: contacts, timestamp: t)
            t += dt
        }

        // Right as physical switch depresses, ring finger rim contact momentarily flickers for 1 frame
        let twoFirm = [
            TouchStreamFixture.touch(id: 1, x: 0.16, y: 0.58, state: 5, size: 0.90),
            TouchStreamFixture.touch(id: 2, x: 0.50, y: 0.64, state: 5, size: 1.05)
        ]
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: twoFirm, timestamp: t)

        let remapped = engine.simulatePhysicalClickRemap()
        XCTAssertEqual(remapped, .clickThreeFingerMiddle, "Bấm vật lý 3 ngón phải remap chính xác sang Middle Click kể cả khi ngón áp út chạm nhẹ mép phải.")
        XCTAssertEqual(executor.count(for: .pinch3FShowDesktop), 0, "Nhấn 3 ngón để click không được kích hoạt nhầm Hiện Desktop.")
    }

    // 3. Three-finger evidence remains valid briefly when the light third finger drops
    // out before the physical switch closes.
    @MainActor
    func testPhysicalThreeFingerClickRemembersStaggeredThreeFingerTouch() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }

        let engine = GestureEngine(
            settings: settings,
            actionExecutor: MockActionExecutor(),
            cursorLocationProvider: { CGPoint(x: 400, y: 300) }
        )

        var t: Double = 50.0
        for _ in 0..<5 {
            let contacts = [
                TouchStreamFixture.touch(id: 1, x: 0.20, y: 0.58, state: 5, size: 0.80),
                TouchStreamFixture.touch(id: 2, x: 0.50, y: 0.64, state: 5, size: 0.95),
                TouchStreamFixture.touch(id: 3, x: 0.86, y: 0.50, state: 5, size: 0.72)
            ]
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: contacts, timestamp: t)
            t += 1.0 / 120.0
        }

        let twoFingerContacts = [
            TouchStreamFixture.touch(id: 1, x: 0.20, y: 0.58, state: 5, size: 0.80),
            TouchStreamFixture.touch(id: 2, x: 0.50, y: 0.64, state: 5, size: 0.95)
        ]
        engine.simulateTouchFrame(
            device: TouchStreamFixture.magicMouseDevice,
            touches: twoFingerContacts,
            timestamp: t
        )

        Thread.sleep(forTimeInterval: 0.15)
        XCTAssertEqual(engine.simulatePhysicalClickRemap(), .clickThreeFingerMiddle)
    }

    // 4. A recent 3-finger contact remains eligible for physical middle-click remapping
    // for 350ms, covering late physical-switch CGEvent delivery.
    @MainActor
    func testPhysicalThreeFingerClickRemapsWithinFrameDelayWindow() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }

        let engine = GestureEngine(
            settings: settings,
            actionExecutor: MockActionExecutor(),
            cursorLocationProvider: { CGPoint(x: 400, y: 300) }
        )

        let t: Double = 60.0
        let threeFingerContacts = [
            TouchStreamFixture.touch(id: 1, x: 0.20, y: 0.58, state: 5, size: 0.80),
            TouchStreamFixture.touch(id: 2, x: 0.50, y: 0.64, state: 5, size: 0.95),
            TouchStreamFixture.touch(id: 3, x: 0.86, y: 0.50, state: 5, size: 0.72)
        ]
        engine.simulateTouchFrame(
            device: TouchStreamFixture.magicMouseDevice,
            touches: threeFingerContacts,
            timestamp: t
        )

        engine.simulateTouchFrame(
            device: TouchStreamFixture.magicMouseDevice,
            touches: [],
            timestamp: t + 0.01
        )

        Thread.sleep(forTimeInterval: 0.30)
        XCTAssertEqual(engine.simulatePhysicalClickRemap(), .clickThreeFingerMiddle)
    }

    // 5. A following single-finger click must not inherit stale three-finger evidence.
    @MainActor
    func testPhysicalThreeFingerRemapDoesNotLeakIntoSingleFingerClicks() {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }

        let engine = GestureEngine(settings: settings, actionExecutor: MockActionExecutor())
        let threeFingerContacts = [
            TouchStreamFixture.touch(id: 1, x: 0.25, y: 0.55),
            TouchStreamFixture.touch(id: 2, x: 0.50, y: 0.60),
            TouchStreamFixture.touch(id: 3, x: 0.75, y: 0.55)
        ]
        engine.simulateTouchFrame(
            device: TouchStreamFixture.magicMouseDevice,
            touches: threeFingerContacts,
            timestamp: 70.0
        )

        let centerContact = [TouchStreamFixture.touch(id: 1, x: 0.50, y: 0.55)]
        engine.simulateTouchFrame(
            device: TouchStreamFixture.magicMouseDevice,
            touches: centerContact,
            timestamp: 70.01
        )
        XCTAssertEqual(engine.simulatePhysicalClickRemap(), .clickCenterMiddle)

        let leftContact = [TouchStreamFixture.touch(id: 1, x: 0.20, y: 0.55)]
        engine.simulateTouchFrame(
            device: TouchStreamFixture.magicMouseDevice,
            touches: leftContact,
            timestamp: 70.02
        )
        XCTAssertNil(engine.simulatePhysicalClickRemap())
    }

    // 6. 3-finger tap shortly (220ms) after a normal 1-finger physical click still works immediately
    @MainActor
    func testThreeFingerTapShortlyAfterPhysicalSingleClickWorks() throws {
        let (settings, suite) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suite) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { CGPoint(x: 320, y: 240) }
        )

        engine.simulatePhysicalButtonStateForTesting(isPressed: true)
        engine.simulatePhysicalButtonStateForTesting(isPressed: false)

        // Wait 210ms (> 180ms 3-finger lockout, while 1F/2F bounce lockout 700ms is still active)
        Thread.sleep(forTimeInterval: 0.21)

        var t: Double = 100.0
        TouchStreamFixture.simulateTap(fingers: 3, on: engine, time: &t)

        XCTAssertEqual(executor.count(for: .tapMiddleClick), 1, "Chạm 3 ngón ngay sau khi click thường 210ms vẫn phải nhận Middle Click nhạy bén.")
    }
}
