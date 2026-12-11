import Darwin
import Foundation
import os

final class ResourceMonitor: @unchecked Sendable {
    struct Snapshot: Sendable {
        let timestamp: Date
        let uptimeSeconds: TimeInterval
        let cpuPercent: Double
        let physFootprintBytes: Int64
        let residentSizeBytes: Int64
        let threadCount: Int

        var physFootprintMB: Double {
            Double(physFootprintBytes) / 1_048_576.0
        }

        var residentSizeMB: Double {
            Double(residentSizeBytes) / 1_048_576.0
        }
    }

    struct DiagnosticContext: Sendable {
        var settingsWindowOpen: Bool = false
        var connectedDeviceCount: Int = 0
        var isEventTapRunning: Bool = false
        var isAccessibilityGranted: Bool = false
    }

    enum Anomaly: String, Sendable {
        case highCPU = "CPU cao"
        case highMemory = "RAM cao"
        case memoryGrowth = "RAM tăng lũy tiến (nghi rò rỉ)"
    }

    struct LogEvent: Identifiable, Sendable {
        let id: UUID
        let date: Date
        let anomaly: Anomaly
        let snapshot: Snapshot
        let baselineBytes: Int64
        let deltaBytes: Int64
        let context: DiagnosticContext
        let summary: String
    }

    nonisolated static let pollInterval: TimeInterval = 5
    nonisolated static let cpuThresholdPercent: Double = 30
    nonisolated static let cpuConsecutiveSamples = 3
    nonisolated static let memoryThresholdBytes: Int64 = 140 * 1024 * 1024
    nonisolated static let memoryGrowthStepBytes: Int64 = 20 * 1024 * 1024
    nonisolated static let memoryGrowthConsecutiveSamples = 3
    nonisolated static let baselineSettleDuration: TimeInterval = 60
    nonisolated static let anomalyCooldown: TimeInterval = 300
    nonisolated static let maxStoredEvents = 50

    private let logger = Logger(
        subsystem: AppEnvironment.current.bundleIdentifier,
        category: "ResourceMonitor"
    )
    private let lock = OSAllocatedUnfairLock(initialState: State())
    private var contextProvider: (@Sendable () -> DiagnosticContext)?

    private struct State {
        var timer: DispatchSourceTimer?
        var startedAtUptime: TimeInterval?
        var consecutiveHighCPUSamples = 0
        var consecutiveMemoryGrowthSamples = 0
        var baselineMemoryBytes: Int64?
        var baselineRecordedAt: TimeInterval?
        var reportedHighWaterBytes: Int64?
        var didAbsorbFirstUIWarmup = false
        var lastAnomalyLogAt: [Anomaly: TimeInterval] = [:]
        var recentEvents: [LogEvent] = []
        var latestSnapshot: Snapshot?
    }

    init(contextProvider: (@Sendable () -> DiagnosticContext)? = nil) {
        self.contextProvider = contextProvider
    }

    deinit {
        stop()
    }

    func setContextProvider(_ provider: (@Sendable () -> DiagnosticContext)?) {
        contextProvider = provider
    }

    func start() {
        let now = ProcessInfo.processInfo.systemUptime
        let initial = captureSnapshot()

        let shouldStartTimer = lock.withLock { state -> Bool in
            if state.startedAtUptime == nil {
                state.startedAtUptime = now
            }
            if state.baselineMemoryBytes == nil {
                state.baselineMemoryBytes = initial.physFootprintBytes
                state.baselineRecordedAt = now
                state.reportedHighWaterBytes = initial.physFootprintBytes
            }
            state.latestSnapshot = initial

            guard state.timer == nil else { return false }
            let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
            timer.schedule(deadline: .now() + Self.pollInterval, repeating: Self.pollInterval)
            timer.setEventHandler { [weak self] in
                self?.sample()
            }
            state.timer = timer
            timer.resume()
            return true
        }

        if shouldStartTimer {
            logger.info(
                "Bắt đầu giám sát tài nguyên (\(AppEnvironment.current.versionSummary, privacy: .public)); RAM nền \(String(format: "%.1f", initial.physFootprintMB), privacy: .public) MB; threads \(initial.threadCount, privacy: .public)"
            )
        }
    }

    func stop() {
        let existingTimer = lock.withLock { state -> DispatchSourceTimer? in
            let t = state.timer
            state.timer = nil
            return t
        }
        existingTimer?.cancel()
    }

    /// Call once when the Settings window is opened for the first time so the one-time
    /// SwiftUI + Metal backing store allocation is absorbed into the baseline rather than
    /// triggering a false-positive leak alert.
    func noteFirstSettingsWindowOpen() {
        let now = ProcessInfo.processInfo.systemUptime
        let current = captureSnapshot()
        lock.withLock { state in
            guard !state.didAbsorbFirstUIWarmup else { return }
            state.didAbsorbFirstUIWarmup = true
            let elevated = max(state.reportedHighWaterBytes ?? 0, current.physFootprintBytes)
            state.baselineMemoryBytes = elevated
            state.reportedHighWaterBytes = elevated
            state.baselineRecordedAt = now
            state.consecutiveMemoryGrowthSamples = 0
            state.latestSnapshot = current
        }
    }

    func captureSnapshot() -> Snapshot {
        let (cpuPercent, threadCount) = captureCPUAndThreadCount()
        return captureSnapshot(cpuPercent: cpuPercent, threadCount: threadCount)
    }

    func latestSnapshot() -> Snapshot {
        if let cached = lock.withLock({ $0.latestSnapshot }) {
            return cached
        }
        return captureSnapshot()
    }

    func recentEvents() -> [LogEvent] {
        lock.withLock { $0.recentEvents }
    }

    func clearRecentEvents() {
        lock.withLock { state in
            state.recentEvents.removeAll(keepingCapacity: false)
        }
    }

    func generateDiagnosticReport() -> String {
        let current = captureSnapshot()
        let context = contextProvider?() ?? DiagnosticContext()
        let (baselineBytes, events, uptime) = lock.withLock { state -> (Int64, [LogEvent], TimeInterval) in
            let base = state.baselineMemoryBytes ?? current.physFootprintBytes
            let runDuration = max(0, ProcessInfo.processInfo.systemUptime - (state.startedAtUptime ?? ProcessInfo.processInfo.systemUptime))
            return (base, state.recentEvents, runDuration)
        }

        let deltaMB = Double(current.physFootprintBytes - baselineBytes) / 1_048_576.0
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]

        var lines: [String] = [
            "=== Magi Resource & Leak Diagnostic Report ===",
            "Generated: \(formatter.string(from: Date()))",
            "App: \(AppEnvironment.current.displayName) \(AppEnvironment.current.versionSummary)",
            "Bundle ID: \(AppEnvironment.current.bundleIdentifier)",
            "Uptime: \(Self.formatDuration(uptime))",
            String(format: "RAM (phys_footprint): %.1f MB (baseline: %.1f MB, delta: %+.1f MB)", current.physFootprintMB, Double(baselineBytes) / 1_048_576.0, deltaMB),
            String(format: "RAM (resident_size): %.1f MB", current.residentSizeMB),
            String(format: "CPU: %.1f%% | Threads: %d", current.cpuPercent, current.threadCount),
            "Accessibility: \(context.isAccessibilityGranted ? "granted" : "missing") | EventTap: \(context.isEventTapRunning ? "running" : "stopped") | Devices: \(context.connectedDeviceCount) | SettingsOpen: \(context.settingsWindowOpen ? "yes" : "no")",
            "Console CLI: log show --last 1h --predicate 'subsystem == \"\(AppEnvironment.current.bundleIdentifier)\" AND category == \"ResourceMonitor\"'",
            ""
        ]

        if events.isEmpty {
            lines.append("Anomalies recorded: 0 (No RAM/CPU anomalies detected)")
        } else {
            lines.append("Anomalies recorded (\(events.count)):")
            for event in events {
                lines.append("  [\(formatter.string(from: event.date))] \(event.summary)")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Testing Hook
    @discardableResult
    func evaluateSampleForTesting(
        _ snapshot: Snapshot,
        now: TimeInterval,
        context: DiagnosticContext = DiagnosticContext()
    ) -> [Anomaly] {
        evaluate(snapshot: snapshot, now: now, context: context)
    }

    private func sample() {
        let snapshot = captureSnapshot()
        let now = ProcessInfo.processInfo.systemUptime
        let context = contextProvider?() ?? DiagnosticContext()
        _ = evaluate(snapshot: snapshot, now: now, context: context)
    }

    @discardableResult
    private func evaluate(
        snapshot: Snapshot,
        now: TimeInterval,
        context: DiagnosticContext
    ) -> [Anomaly] {
        lock.withLock { state -> [Anomaly] in
            state.latestSnapshot = snapshot

            if state.startedAtUptime == nil {
                state.startedAtUptime = now
            }
            if state.baselineMemoryBytes == nil {
                state.baselineMemoryBytes = snapshot.physFootprintBytes
                state.baselineRecordedAt = now
                state.reportedHighWaterBytes = snapshot.physFootprintBytes
            }

            var triggered: [Anomaly] = []

            // 1. High CPU detection (consecutive samples)
            if snapshot.cpuPercent >= Self.cpuThresholdPercent {
                state.consecutiveHighCPUSamples += 1
            } else {
                state.consecutiveHighCPUSamples = 0
            }

            if state.consecutiveHighCPUSamples >= Self.cpuConsecutiveSamples {
                if logIfNeeded(.highCPU, snapshot: snapshot, now: now, context: context, state: &state) {
                    triggered.append(.highCPU)
                }
            }

            // 2. Hard RAM ceiling detection
            if snapshot.physFootprintBytes >= Self.memoryThresholdBytes {
                if logIfNeeded(.highMemory, snapshot: snapshot, now: now, context: context, state: &state) {
                    triggered.append(.highMemory)
                }
            }

            // 3. Sustained progressive memory growth (stair-step high-water mark)
            if let recordedAt = state.baselineRecordedAt,
               let highWater = state.reportedHighWaterBytes,
               now - recordedAt >= Self.baselineSettleDuration {
                if snapshot.physFootprintBytes - highWater >= Self.memoryGrowthStepBytes {
                    state.consecutiveMemoryGrowthSamples += 1
                    if state.consecutiveMemoryGrowthSamples >= Self.memoryGrowthConsecutiveSamples {
                        if logIfNeeded(.memoryGrowth, snapshot: snapshot, now: now, context: context, state: &state) {
                            triggered.append(.memoryGrowth)
                            // Advance high-water mark so one-time plateaus never spam repeatedly;
                            // only further real leaks (+20 MB again) will re-trigger.
                            state.reportedHighWaterBytes = snapshot.physFootprintBytes
                            state.consecutiveMemoryGrowthSamples = 0
                        }
                    }
                } else {
                    state.consecutiveMemoryGrowthSamples = 0
                }
            }

            return triggered
        }
    }

    @discardableResult
    private func logIfNeeded(
        _ anomaly: Anomaly,
        snapshot: Snapshot,
        now: TimeInterval,
        context: DiagnosticContext,
        state: inout State
    ) -> Bool {
        if let lastLogAt = state.lastAnomalyLogAt[anomaly],
           now - lastLogAt < Self.anomalyCooldown {
            return false
        }

        state.lastAnomalyLogAt[anomaly] = now

        let baselineBytes = state.baselineMemoryBytes ?? snapshot.physFootprintBytes
        let deltaBytes = snapshot.physFootprintBytes - baselineBytes
        let uptime = max(0, now - (state.startedAtUptime ?? now))

        let summary = String(
            format: "%@ | RAM %.1f MB (delta %+.1f MB, resident %.1f MB) | CPU %.1f%% | threads %d | devices %d | settingsOpen %@ | uptime %@",
            anomaly.rawValue,
            snapshot.physFootprintMB,
            Double(deltaBytes) / 1_048_576.0,
            snapshot.residentSizeMB,
            snapshot.cpuPercent,
            snapshot.threadCount,
            context.connectedDeviceCount,
            context.settingsWindowOpen ? "yes" : "no",
            Self.formatDuration(uptime)
        )

        let event = LogEvent(
            id: UUID(),
            date: snapshot.timestamp,
            anomaly: anomaly,
            snapshot: snapshot,
            baselineBytes: baselineBytes,
            deltaBytes: deltaBytes,
            context: context,
            summary: summary
        )

        state.recentEvents.insert(event, at: 0)
        if state.recentEvents.count > Self.maxStoredEvents {
            state.recentEvents.removeLast(state.recentEvents.count - Self.maxStoredEvents)
        }

        logger.warning("Phát hiện bất thường: \(summary, privacy: .public)")
        return true
    }

    private func captureSnapshot(cpuPercent: Double, threadCount: Int) -> Snapshot {
        var vmInfo = task_vm_info_data_t()
        var vmCount = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
        )

        let vmResult: kern_return_t = withUnsafeMutablePointer(to: &vmInfo) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(vmCount)) { integerPointer in
                task_info(
                    mach_task_self_,
                    task_flavor_t(TASK_VM_INFO),
                    integerPointer,
                    &vmCount
                )
            }
        }

        let physFootprint = vmResult == KERN_SUCCESS
            ? Int64(vmInfo.phys_footprint)
            : 0
        let residentSize = vmResult == KERN_SUCCESS
            ? Int64(vmInfo.resident_size)
            : 0

        return Snapshot(
            timestamp: Date(),
            uptimeSeconds: ProcessInfo.processInfo.systemUptime,
            cpuPercent: cpuPercent,
            physFootprintBytes: physFootprint,
            residentSizeBytes: residentSize,
            threadCount: threadCount
        )
    }

    private func captureCPUAndThreadCount() -> (cpuPercent: Double, threadCount: Int) {
        var threadList: thread_act_array_t?
        var threadCount = mach_msg_type_number_t()
        guard task_threads(mach_task_self_, &threadList, &threadCount) == KERN_SUCCESS,
              let threadList else {
            return (0, 0)
        }

        defer {
            vm_deallocate(
                mach_task_self_,
                vm_address_t(UInt(bitPattern: threadList)),
                vm_size_t(Int(threadCount) * MemoryLayout<thread_t>.size)
            )
        }

        var totalCPU: Double = 0

        for index in 0..<Int(threadCount) {
            var basicInfo = thread_basic_info()
            var basicInfoCount = mach_msg_type_number_t(
                MemoryLayout<thread_basic_info>.size / MemoryLayout<natural_t>.size
            )

            let result: kern_return_t = withUnsafeMutablePointer(to: &basicInfo) { pointer in
                pointer.withMemoryRebound(to: integer_t.self, capacity: Int(basicInfoCount)) { integerPointer in
                    thread_info(
                        threadList[index],
                        thread_flavor_t(THREAD_BASIC_INFO),
                        integerPointer,
                        &basicInfoCount
                    )
                }
            }

            if result == KERN_SUCCESS {
                totalCPU += Double(basicInfo.cpu_usage) / Double(TH_USAGE_SCALE) * 100
            }
            mach_port_deallocate(mach_task_self_, threadList[index])
        }

        return (totalCPU, Int(threadCount))
    }

    private static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%dh%02dm%02ds", hours, minutes, secs)
        }
        return String(format: "%dm%02ds", minutes, secs)
    }
}
