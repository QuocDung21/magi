import CoreGraphics
import Foundation
import XCTest

final class RAMPerformanceTests: XCTestCase {

    private final class WeakBox<T: AnyObject> {
        weak var value: T?
        init(_ value: T) {
            self.value = value
        }
    }

    // MARK: - 1. Per-Instance Static RAM Overhead Budget

    @MainActor
    func testEngineInstanceMemoryOverheadIsLightweight() {
        // Warm up runtime types once before measuring baseline
        autoreleasepool {
            let (warmSettings, warmSuite) = makeIsolatedSettings()
            _ = GestureEngine(settings: warmSettings, actionExecutor: MockActionExecutor())
            cleanupIsolatedDefaults(suiteName: warmSuite)
        }
        drainMainRunLoop(seconds: 0.03)

        let baseline = MemoryInspector.capture()
        var engines: [GestureEngine] = []
        var suites: [String] = []

        for _ in 0..<20 {
            let (settings, suite) = makeIsolatedSettings()
            suites.append(suite)
            let engine = GestureEngine(
                settings: settings,
                actionExecutor: MockActionExecutor(),
                cursorLocationProvider: { .zero }
            )
            engines.append(engine)
        }

        let afterAllocation = MemoryInspector.capture()
        let deltaBytes = max(0, afterAllocation.physFootprintBytes - baseline.physFootprintBytes)
        let maxBudgetBytes: Int64 = 4 * 1024 * 1024 // 4.0 MB for 20 instances (< 200 KB/instance)

        XCTAssertEqual(engines.count, 20)
        XCTAssertLessThan(
            deltaBytes,
            maxBudgetBytes,
            "20 instance GestureEngine chiếm quá nhiều RAM: \(MemoryInspector.formatMB(deltaBytes)) (ngưỡng cho phép < 4.00 MB)."
        )

        engines.removeAll()
        drainMainRunLoop(seconds: 0.03)
        for s in suites {
            cleanupIsolatedDefaults(suiteName: s)
        }
    }

    // MARK: - 2. Sustained 120Hz Stream (120,000+ Frames) RAM Stability & Throughput

    @MainActor
    func testSustained120HzMultitouchStream120kFramesZeroRAMGrowth() {
        let (settings, suiteName) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suiteName) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { CGPoint(x: 512, y: 384) }
        )

        var simTime: Double = 10.0

        // Warm-up phase (3,000 frames) to stabilize allocator page caches
        autoreleasepool {
            for i in 0..<250 {
                TouchStreamFixture.simulateTap(fingers: (i % 3) + 1, on: engine, time: &simTime)
            }
        }
        drainMainRunLoop(seconds: 0.04)
        executor.reset()

        let baselineMem = MemoryInspector.capture()
        let wallStart = CFAbsoluteTimeGetCurrent()

        var totalSimulatedFrames = 0
        let batchCount = 40
        let cyclesPerBatch = 50 // 40 * 50 = 2,000 full multi-gesture cycles (~124,000 frames total!)

        for _ in 0..<batchCount {
            autoreleasepool {
                for cycle in 0..<cyclesPerBatch {
                    // 1. 1F / 2F / 3F Tap (9 frames)
                    TouchStreamFixture.simulateTap(fingers: (cycle % 3) + 1, on: engine, time: &simTime)
                    totalSimulatedFrames += 9

                    // 2. 2-Finger Back/Forward Swipe (16 frames)
                    TouchStreamFixture.simulateTwoFingerHorizontalSwipe(
                        on: engine,
                        swipeRight: (cycle % 2 == 0),
                        time: &simTime
                    )
                    totalSimulatedFrames += 16

                    // 3. 3-Finger Space or Mission Control Swipe (15 frames)
                    if cycle % 2 == 0 {
                        TouchStreamFixture.simulateThreeFingerSwipe(
                            on: engine,
                            dxTotal: -0.32,
                            dyTotal: 0.0,
                            time: &simTime
                        )
                    } else {
                        TouchStreamFixture.simulateThreeFingerSwipe(
                            on: engine,
                            dxTotal: 0.0,
                            dyTotal: 0.30,
                            time: &simTime
                        )
                    }
                    totalSimulatedFrames += 15

                    // 4. 2-Finger Pinch Zoom (17 frames)
                    TouchStreamFixture.simulateTwoFingerPinch(
                        on: engine,
                        zoomIn: (cycle % 2 == 0),
                        time: &simTime
                    )
                    totalSimulatedFrames += 17

                    // 5. Trailing idle/empty frames (5 frames — verifies empty-frame Task throttling!)
                    for _ in 0..<5 {
                        engine.simulateTouchFrame(
                            device: TouchStreamFixture.magicMouseDevice,
                            touches: [],
                            timestamp: simTime
                        )
                        simTime += (1.0 / 120.0)
                    }
                    totalSimulatedFrames += 5
                }
            }
            // Yield briefly so queued @MainActor UI updates execute and release just like real app runtime
            drainMainRunLoop(seconds: 0.002)
        }

        let elapsedSeconds = max(CFAbsoluteTimeGetCurrent() - wallStart, 0.0001)
        drainMainRunLoop(seconds: 0.05)

        let postStressMem = MemoryInspector.capture()
        let netGrowthBytes = max(0, postStressMem.physFootprintBytes - baselineMem.physFootprintBytes)
        let framesPerSecond = Double(totalSimulatedFrames) / elapsedSeconds

        // Over 120,000 frames processed
        XCTAssertGreaterThanOrEqual(totalSimulatedFrames, 120_000)
        // Confirm real gesture recognition executed across all categories
        XCTAssertGreaterThan(executor.totalCount, 6_000)
        XCTAssertGreaterThan(executor.count(for: .tapLeftClick), 500)
        XCTAssertGreaterThan(executor.count(for: .tapRightClick), 500)
        XCTAssertGreaterThan(executor.count(for: .tapMiddleClick), 500)
        XCTAssertGreaterThan(executor.count(for: .swipe2FBack), 500)
        XCTAssertGreaterThan(executor.count(for: .swipe3FSpaceRight), 500)
        XCTAssertGreaterThan(executor.count(for: .swipe3FMissionControl), 500)
        XCTAssertGreaterThan(executor.count(for: .pinch2FZoomIn), 500)

        // Strict RAM growth ceiling (< 2.5 MB across 124,000 frames proves zero creeping memory leak)
        let maxAllowedGrowthBytes: Int64 = 5 * 1024 * 1024 / 2 // 2.5 MB
        XCTAssertLessThan(
            netGrowthBytes,
            maxAllowedGrowthBytes,
            "Rò rỉ hoặc phình RAM sau \(totalSimulatedFrames) frames: tăng \(MemoryInspector.formatMB(netGrowthBytes)) (baseline: \(MemoryInspector.formatMB(baselineMem.physFootprintBytes)), sau test: \(MemoryInspector.formatMB(postStressMem.physFootprintBytes)))."
        )

        // Throughput must easily exceed 30,000 frames/sec (250x real-time 120Hz headroom)
        XCTAssertGreaterThan(
            framesPerSecond,
            30_000,
            "Hiệu năng xử lý frame quá chậm: \(Int(framesPerSecond)) frames/s."
        )
    }

    // MARK: - 3. 100x Engine Creation / Active Stream / Teardown Churn

    @MainActor
    func testLifecycleChurn100EnginesZeroLeaksAndBoundedRAM() {
        var weakEngines: [WeakBox<GestureEngine>] = []
        weakEngines.reserveCapacity(100)
        // Reuse the app's single preferences suite so suite-cache churn is not charged to each engine.
        let suiteName = "com.sasuke.MagiTests.churn-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { cleanupIsolatedDefaults(suiteName: suiteName) }

        // Warm up 2 cycles before capturing baseline footprint
        for _ in 0..<2 {
            autoreleasepool {
                let s = GestureSettings(defaults: defaults)
                s.singleFingerCenterClick = true
                let eng = GestureEngine(settings: s, actionExecutor: MockActionExecutor(), cursorLocationProvider: { .zero })
                eng.start()
                eng.stop()
            }
        }
        drainMainRunLoop(seconds: 0.04)
        let baselineMem = MemoryInspector.capture()

        for iteration in 0..<100 {
            autoreleasepool {
                let settings = GestureSettings(defaults: defaults)
                settings.singleFingerCenterClick = true
                let executor = MockActionExecutor()
                let engine = GestureEngine(
                    settings: settings,
                    actionExecutor: executor,
                    cursorLocationProvider: { .zero }
                )
                weakEngines.append(WeakBox(engine))

                engine.start()
                var t: Double = 1.0
                for k in 0..<15 {
                    TouchStreamFixture.simulateTap(fingers: (k % 3) + 1, on: engine, time: &t)
                }
                engine.stop()
            }
            if iteration % 10 == 9 {
                drainMainRunLoop(seconds: 0.005)
            }
        }

        drainMainRunLoop(seconds: 0.08)

        let survivingEngines = weakEngines.filter { $0.value != nil }.count
        let finalMem = MemoryInspector.capture()
        let netGrowthBytes = max(0, finalMem.physFootprintBytes - baselineMem.physFootprintBytes)

        XCTAssertEqual(
            survivingEngines,
            0,
            "Phát hiện \(survivingEngines)/100 instance GestureEngine không được giải phóng sau vòng đời churn."
        )

        let maxChurnGrowthBytes: Int64 = 4 * 1024 * 1024 // 4.0 MB ceiling across 100 full lifecycles including IOHIDManager open/close
        XCTAssertLessThan(
            netGrowthBytes,
            maxChurnGrowthBytes,
            "RAM tăng bất thường sau 100 chu kỳ khởi tạo/hủy GestureEngine: \(MemoryInspector.formatMB(netGrowthBytes))."
        )
    }

    // MARK: - 4. Physical Click Remap Hot-Path (50,000 Evaluations)

    @MainActor
    func testPhysicalClickRemap50kEvaluationsZeroRAMCreep() {
        let (settings, suiteName) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suiteName) }

        let engine = GestureEngine(
            settings: settings,
            actionExecutor: MockActionExecutor(),
            cursorLocationProvider: { .zero }
        )

        let baselineMem = MemoryInspector.capture()
        var threeFingerHits = 0
        var centerFingerHits = 0
        var normalPassthroughs = 0

        autoreleasepool {
            // Mode A: 3 fingers resting -> 20,000 physical click checks
            let threeContacts = [
                TouchStreamFixture.touch(id: 1, x: 0.25, y: 0.55),
                TouchStreamFixture.touch(id: 2, x: 0.50, y: 0.60),
                TouchStreamFixture.touch(id: 3, x: 0.75, y: 0.55)
            ]
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: threeContacts, timestamp: 1.0)
            for _ in 0..<20_000 {
                if engine.simulatePhysicalClickRemap() == .clickThreeFingerMiddle {
                    threeFingerHits += 1
                }
            }

            // Mode B: 1 finger in center zone (x = 0.50, y = 0.55) -> 15,000 physical click checks
            let centerContact = [TouchStreamFixture.touch(id: 1, x: 0.50, y: 0.55)]
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: centerContact, timestamp: 2.0)
            for _ in 0..<15_000 {
                if engine.simulatePhysicalClickRemap() == .clickCenterMiddle {
                    centerFingerHits += 1
                }
            }

            // Mode C: 1 finger on left zone (x = 0.20) -> 15,000 physical click checks (must pass through nil)
            let leftContact = [TouchStreamFixture.touch(id: 1, x: 0.20, y: 0.55)]
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: leftContact, timestamp: 3.0)
            for _ in 0..<15_000 {
                if engine.simulatePhysicalClickRemap() == nil {
                    normalPassthroughs += 1
                }
            }
        }

        drainMainRunLoop(seconds: 0.03)
        let afterMem = MemoryInspector.capture()
        let deltaBytes = max(0, afterMem.physFootprintBytes - baselineMem.physFootprintBytes)

        XCTAssertEqual(threeFingerHits, 20_000)
        XCTAssertEqual(centerFingerHits, 15_000)
        XCTAssertEqual(normalPassthroughs, 15_000)
        XCTAssertLessThan(
            deltaBytes,
            Int64(1_536 * 1024), // < 1.5 MB
            "Hot-path evaluatePhysicalClickRemap làm tăng RAM \(MemoryInspector.formatMB(deltaBytes)) sau 50.000 lần gọi."
        )
    }

    // MARK: - 5. Xcode Native XCTMemoryMetric / XCTCPUMetric / XCTClockMetric Benchmark

    @MainActor
    func testXCTMemoryAndCPUAndClockMetricsBenchmark() {
        let (settings, suiteName) = makeIsolatedSettings()
        defer { cleanupIsolatedDefaults(suiteName: suiteName) }

        let executor = MockActionExecutor()
        let engine = GestureEngine(
            settings: settings,
            actionExecutor: executor,
            cursorLocationProvider: { CGPoint(x: 300, y: 300) }
        )

        let options = XCTMeasureOptions()
        options.iterationCount = 5

        var simTime: Double = 1.0
        measure(
            metrics: [XCTMemoryMetric(), XCTCPUMetric(), XCTClockMetric()],
            options: options
        ) {
            autoreleasepool {
                // ~20,400 frames per measured iteration
                for i in 0..<400 {
                    TouchStreamFixture.simulateTap(fingers: (i % 3) + 1, on: engine, time: &simTime)
                    TouchStreamFixture.simulateTwoFingerHorizontalSwipe(on: engine, swipeRight: i.isMultiple(of: 2), time: &simTime)
                    TouchStreamFixture.simulateThreeFingerSwipe(on: engine, dxTotal: -0.30, dyTotal: 0, time: &simTime)
                    TouchStreamFixture.simulateTwoFingerPinch(on: engine, zoomIn: i.isMultiple(of: 2), time: &simTime)
                }
            }
        }
    }
}
