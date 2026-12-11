import CoreGraphics
import Foundation
import XCTest

final class GeneratedPerformanceScenarioTests: XCTestCase {
    private let iterationCount = 3
    private let maxScenarioMemoryGrowth: Int64 = 5 * 1024 * 1024 / 2
    private let minimumFramesPerSecond = 30_000.0

    @MainActor
    func testGeneratedTapAndClickModeScenario() {
        let (settings, suiteName) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suiteName) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(settings: settings, actionExecutor: executor)
        var timestamp: Double = 10

        profileScenario(name: "one/two/three-finger taps and click modes", framesPerIteration: 1_080) {
            var frames = 0
            for cycle in 0..<120 {
                let fingers = (cycle % 3) + 1
                if fingers == 1 {
                    if cycle.isMultiple(of: 6) {
                        settings.singleFingerSideClick = true
                    } else {
                        settings.singleFingerTapToClick = true
                    }
                }
                TouchStreamFixture.simulateTap(fingers: fingers, on: engine, time: &timestamp)
                frames += 9
            }
            return frames
        }

        XCTAssertGreaterThan(executor.count(for: .tapLeftClick), 0)
        XCTAssertGreaterThan(executor.count(for: .tapRightClick), 0)
        XCTAssertGreaterThan(executor.count(for: .tapMiddleClick), 0)
    }

    @MainActor
    func testGeneratedTwoFingerSwipeAndPinchScenario() {
        let (settings, suiteName) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suiteName) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(settings: settings, actionExecutor: executor)
        var timestamp: Double = 20

        profileScenario(name: "two-finger swipe and zoom", framesPerIteration: 3_300) {
            var frames = 0
            for cycle in 0..<100 {
                let forward = cycle.isMultiple(of: 2)
                TouchStreamFixture.simulateTwoFingerHorizontalSwipe(
                    on: engine,
                    swipeRight: forward,
                    time: &timestamp
                )
                TouchStreamFixture.simulateTwoFingerPinch(
                    on: engine,
                    zoomIn: forward,
                    time: &timestamp
                )
                frames += 33
            }
            return frames
        }

        XCTAssertGreaterThan(executor.count(for: .swipe2FBack), 0)
        XCTAssertGreaterThan(executor.count(for: .swipe2FForward), 0)
        XCTAssertGreaterThan(executor.count(for: .pinch2FZoomIn), 0)
        XCTAssertGreaterThan(executor.count(for: .pinch2FZoomOut), 0)
    }

    @MainActor
    func testGeneratedThreeFingerNavigationAndPinchScenario() {
        let (settings, suiteName) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suiteName) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(settings: settings, actionExecutor: executor)
        var timestamp: Double = 30

        profileScenario(name: "three-finger swipes and desktop pinches", framesPerIteration: 2_720) {
            var frames = 0
            for cycle in 0..<80 {
                switch cycle % 4 {
                case 0:
                    TouchStreamFixture.simulateThreeFingerSwipe(
                        on: engine,
                        dxTotal: -0.32,
                        dyTotal: 0,
                        time: &timestamp
                    )
                case 1:
                    TouchStreamFixture.simulateThreeFingerSwipe(
                        on: engine,
                        dxTotal: 0.32,
                        dyTotal: 0,
                        time: &timestamp
                    )
                case 2:
                    TouchStreamFixture.simulateThreeFingerSwipe(
                        on: engine,
                        dxTotal: 0,
                        dyTotal: 0.30,
                        time: &timestamp
                    )
                default:
                    TouchStreamFixture.simulateThreeFingerSwipe(
                        on: engine,
                        dxTotal: 0,
                        dyTotal: -0.30,
                        time: &timestamp
                    )
                }
                simulateThreeFingerPinch(
                    on: engine,
                    expanding: cycle.isMultiple(of: 2),
                    time: &timestamp
                )
                frames += 34
            }
            return frames
        }

        XCTAssertGreaterThan(executor.count(for: .swipe3FSpaceLeft), 0)
        XCTAssertGreaterThan(executor.count(for: .swipe3FSpaceRight), 0)
        XCTAssertGreaterThan(executor.count(for: .swipe3FMissionControl), 0)
        XCTAssertGreaterThan(executor.count(for: .swipe3FAppExpose), 0)
        XCTAssertGreaterThan(executor.count(for: .pinch3FLaunchpad), 0)
        XCTAssertGreaterThan(executor.count(for: .pinch3FShowDesktop), 0)
    }

    @MainActor
    func testGeneratedSettingsToggleScenario() {
        let (settings, suiteName) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suiteName) }

        profileScenario(
            name: "settings changes and snapshot synchronization",
            framesPerIteration: nil,
            operationsPerIteration: 800,
            minimumOperationsPerSecond: 3_000
        ) {
            for _ in 0..<10 {
                autoreleasepool {
                    for _ in 0..<20 {
                        settings.isMiddleClickGroupEnabled.toggle()
                        settings.isTapToClickGroupEnabled.toggle()
                        settings.isSwipeGroupEnabled.toggle()
                        settings.isPinchGroupEnabled.toggle()
                        _ = settings.currentSnapshot()
                    }
                }
            }
            return 0
        }
    }

    @MainActor
    private func profileScenario(
        name: String,
        framesPerIteration: Int?,
        operationsPerIteration: Int? = nil,
        minimumOperationsPerSecond: Double? = nil,
        workload: () -> Int
    ) {
        _ = autoreleasepool(invoking: workload)
        drainMainRunLoop(seconds: 0.03)
        let memoryBefore = MemoryInspector.capture()
        for _ in 0..<3 {
            _ = autoreleasepool(invoking: workload)
        }
        drainMainRunLoop(seconds: 0.03)
        let memoryAfter = MemoryInspector.capture()
        let growthBytes = max(0, memoryAfter.physFootprintBytes - memoryBefore.physFootprintBytes)

        XCTAssertLessThan(
            growthBytes,
            maxScenarioMemoryGrowth,
            "\(name): memory grew by \(MemoryInspector.formatMB(growthBytes)) across stress batches."
        )

        let options = XCTMeasureOptions()
        options.iterationCount = iterationCount
        var measuredFrames = 0
        var workloadInvocations = 0
        var workloadDuration = 0.0

        measure(
            metrics: [XCTMemoryMetric(), XCTCPUMetric(), XCTClockMetric()],
            options: options
        ) {
            let start = CFAbsoluteTimeGetCurrent()
            measuredFrames += autoreleasepool(invoking: workload)
            workloadInvocations += 1
            workloadDuration += CFAbsoluteTimeGetCurrent() - start
        }

        if let framesPerIteration {
            XCTAssertEqual(measuredFrames, framesPerIteration * workloadInvocations)
            let framesPerSecond = Double(measuredFrames) / max(workloadDuration, 0.0001)
            XCTAssertGreaterThan(
                framesPerSecond,
                minimumFramesPerSecond,
                "\(name): processed only \(Int(framesPerSecond)) frames/sec."
            )
        }

        if let operationsPerIteration, let minimumOperationsPerSecond {
            let operationsPerSecond =
                Double(operationsPerIteration * workloadInvocations) / max(workloadDuration, 0.0001)
            XCTAssertGreaterThan(
                operationsPerSecond,
                minimumOperationsPerSecond,
                "\(name): processed only \(Int(operationsPerSecond)) setting operations/sec."
            )
        }
    }

    private func simulateThreeFingerPinch(
        on engine: GestureEngine,
        expanding: Bool,
        time: inout Double
    ) {
        let dt = 1.0 / 120.0
        let rootThreeOverTwo = Float(3).squareRoot() / 2

        for step in 0..<18 {
            let progress = Float(step) / 17
            let radius = expanding ? 0.12 + progress * 0.30 : 0.42 - progress * 0.30
            let contacts = [
                TouchStreamFixture.touch(id: 1, x: 0.5 + radius, y: 0.5),
                TouchStreamFixture.touch(
                    id: 2,
                    x: 0.5 - radius * 0.5,
                    y: 0.5 + radius * rootThreeOverTwo
                ),
                TouchStreamFixture.touch(
                    id: 3,
                    x: 0.5 - radius * 0.5,
                    y: 0.5 - radius * rootThreeOverTwo
                )
            ]
            engine.simulateTouchFrame(
                device: TouchStreamFixture.magicMouseDevice,
                touches: contacts,
                timestamp: time
            )
            time += dt
        }

        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: time)
        time += 0.45
    }
}
