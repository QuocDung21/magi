import Foundation
import XCTest

final class ResourceMonitorTests: XCTestCase {

    private func makeSnapshot(
        cpu: Double = 1.5,
        physMB: Double,
        residentMB: Double? = nil,
        threads: Int = 8,
        uptime: TimeInterval
    ) -> ResourceMonitor.Snapshot {
        let physBytes = Int64(physMB * 1_048_576.0)
        let resBytes = Int64((residentMB ?? (physMB + 12.0)) * 1_048_576.0)
        return ResourceMonitor.Snapshot(
            timestamp: Date(),
            uptimeSeconds: uptime,
            cpuPercent: cpu,
            physFootprintBytes: physBytes,
            residentSizeBytes: resBytes,
            threadCount: threads
        )
    }

    // 1. One-time RAM plateau (e.g. opening Settings once) should log at most once and NEVER spam repeatedly
    func testOneTimePlateauDoesNotSpamMemoryGrowthAlerts() {
        let monitor = ResourceMonitor()
        let ctx = ResourceMonitor.DiagnosticContext(
            settingsWindowOpen: true,
            connectedDeviceCount: 1,
            isEventTapRunning: true,
            isAccessibilityGranted: true
        )

        // Baseline at t=0: 25 MB
        XCTAssertTrue(monitor.evaluateSampleForTesting(makeSnapshot(physMB: 25, uptime: 0), now: 0, context: ctx).isEmpty)

        // After settle (> 60s), RAM steps up once to 52 MB (+27 MB) and stays flat for 20 minutes
        var growthAlerts = 0
        for step in 0..<10 {
            let t = 70.0 + Double(step) * 120.0
            for sub in 0..<3 {
                let anomalies = monitor.evaluateSampleForTesting(
                    makeSnapshot(physMB: 52, uptime: t + Double(sub) * 5.0),
                    now: t + Double(sub) * 5.0,
                    context: ctx
                )
                if anomalies.contains(.memoryGrowth) {
                    growthAlerts += 1
                }
            }
        }

        XCTAssertEqual(growthAlerts, 1, "Mức RAM tăng 1 lần rồi đứng yên không được spam cảnh báo lặp lại sau mỗi cooldown.")
    }

    // 2. True progressive memory leak (+20 MB stair-steps) triggers repeated alerts with context
    func testProgressiveMemoryLeakTriggersAtEachStepWithContext() {
        let monitor = ResourceMonitor()
        let ctx = ResourceMonitor.DiagnosticContext(
            settingsWindowOpen: false,
            connectedDeviceCount: 2,
            isEventTapRunning: true,
            isAccessibilityGranted: true
        )

        // Baseline at t=0: 24 MB
        _ = monitor.evaluateSampleForTesting(makeSnapshot(physMB: 24, uptime: 0), now: 0, context: ctx)

        // Step 1 at t=100s: 48 MB (+24 MB) sustained for 3 samples
        var firstTriggered: [ResourceMonitor.Anomaly] = []
        for i in 0..<3 {
            firstTriggered.append(contentsOf: monitor.evaluateSampleForTesting(
                makeSnapshot(physMB: 48, threads: 10, uptime: 100 + Double(i) * 5),
                now: 100 + Double(i) * 5,
                context: ctx
            ))
        }
        XCTAssertEqual(firstTriggered, [.memoryGrowth])

        // Step 2 after cooldown (t=450s): 72 MB (+24 MB above previous 48 MB high-water mark) sustained 3 samples
        var secondTriggered: [ResourceMonitor.Anomaly] = []
        for i in 0..<3 {
            secondTriggered.append(contentsOf: monitor.evaluateSampleForTesting(
                makeSnapshot(physMB: 72, threads: 11, uptime: 450 + Double(i) * 5),
                now: 450 + Double(i) * 5,
                context: ctx
            ))
        }
        XCTAssertEqual(secondTriggered, [.memoryGrowth])

        let events = monitor.recentEvents()
        XCTAssertEqual(events.count, 2)
        XCTAssertTrue(events[0].summary.contains("threads 11"))
        XCTAssertTrue(events[0].summary.contains("devices 2"))
        XCTAssertTrue(events[0].summary.contains("settingsOpen no"))
    }

    // 3. Transient 1–2 sample RAM spike must NOT false-alarm as a memory leak
    func testTransientRAMSpikeDoesNotFalseAlarm() {
        let monitor = ResourceMonitor()
        _ = monitor.evaluateSampleForTesting(makeSnapshot(physMB: 25, uptime: 0), now: 0)

        // Two brief spike samples to 60 MB, then drops back to 28 MB
        let a1 = monitor.evaluateSampleForTesting(makeSnapshot(physMB: 60, uptime: 80), now: 80)
        let a2 = monitor.evaluateSampleForTesting(makeSnapshot(physMB: 60, uptime: 85), now: 85)
        let a3 = monitor.evaluateSampleForTesting(makeSnapshot(physMB: 28, uptime: 90), now: 90)

        XCTAssertTrue(a1.isEmpty)
        XCTAssertTrue(a2.isEmpty)
        XCTAssertTrue(a3.isEmpty)
        XCTAssertTrue(monitor.recentEvents().isEmpty)
    }

    // 4. Hard RAM ceiling (140 MB) and 3 consecutive High CPU samples trigger expected anomalies
    func testHardMemoryCeilingAndConsecutiveHighCPUTriggerAlerts() {
        let monitor = ResourceMonitor()
        _ = monitor.evaluateSampleForTesting(makeSnapshot(cpu: 2, physMB: 30, uptime: 0), now: 0)

        // 2 high CPU samples -> no alert yet; 3rd high CPU sample + 145 MB RAM -> both highCPU & highMemory
        XCTAssertTrue(monitor.evaluateSampleForTesting(makeSnapshot(cpu: 35, physMB: 35, uptime: 5), now: 5).isEmpty)
        XCTAssertTrue(monitor.evaluateSampleForTesting(makeSnapshot(cpu: 40, physMB: 35, uptime: 10), now: 10).isEmpty)
        let third = monitor.evaluateSampleForTesting(makeSnapshot(cpu: 42, physMB: 145, uptime: 15), now: 15)

        XCTAssertTrue(third.contains(.highCPU))
        XCTAssertTrue(third.contains(.highMemory))
    }

    // 5. Ring buffer stays strictly capped at maxStoredEvents (50) and ResourceMonitor deallocates cleanly
    func testRingBufferCapAndDeallocationWithoutLeak() {
        weak var weakMonitor: ResourceMonitor?

        autoreleasepool {
            let monitor = ResourceMonitor()
            weakMonitor = monitor

            var now: TimeInterval = 0
            for i in 0..<70 {
                now += ResourceMonitor.anomalyCooldown + 10
                _ = monitor.evaluateSampleForTesting(
                    makeSnapshot(cpu: 1, physMB: 150 + Double(i), uptime: now),
                    now: now
                )
            }

            XCTAssertEqual(monitor.recentEvents().count, ResourceMonitor.maxStoredEvents)
            let report = monitor.generateDiagnosticReport()
            XCTAssertTrue(report.contains("Magi Resource & Leak Diagnostic Report"))
            XCTAssertTrue(report.contains(AppEnvironment.current.bundleIdentifier))
        }

        XCTAssertNil(weakMonitor, "ResourceMonitor bị retain cycle sau khi ra khỏi scope.")
    }
}
