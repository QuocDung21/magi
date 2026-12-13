import AppKit
import Combine
import CoreGraphics
import Foundation
import os

struct GestureLogEntry: Identifiable, Sendable {
    let id = UUID()
    let gesture: RecognizedGesture
    let deviceName: String
    let date: Date
}

@MainActor
final class TouchVisualizerModel: ObservableObject {
    @Published var liveTouches: [TouchPointSnapshot] = []
    @Published var activeDeviceName: String?
}

@MainActor
final class GestureEngine: ObservableObject {
    nonisolated static let maxHistoryEntries = 8
    nonisolated static let maxTrackedFingerSlots = 16
    // Covers full macOS double-click interval (500ms) + finger release settle time
    nonisolated static let postPhysicalClickLockoutSeconds: TimeInterval = 0.70
    nonisolated static let postPhysicalClickThreeFingerLockoutSeconds: TimeInterval = 0.18
    nonisolated static let postGestureTapLockoutSeconds: Double = 0.42

    let settings: GestureSettings
    /// Isolated ObservableObject for 35 FPS touch frames so SettingsView never re-diffs on every touch frame.
    let visualizerModel = TouchVisualizerModel()

    @Published var isAccessibilityGranted: Bool = false
    @Published var isEventTapRunning: Bool = false
    @Published var isMultitouchAvailable: Bool = false
    @Published var connectedDevices: [ConnectedTouchDevice] = []
    @Published var lastRecognizedGesture: GestureLogEntry?
    @Published var recentGestures: [GestureLogEntry] = []

    var liveTouches: [TouchPointSnapshot] {
        get { visualizerModel.liveTouches }
        set { visualizerModel.liveTouches = newValue }
    }

    var activeDeviceName: String? {
        get { visualizerModel.activeDeviceName }
        set { visualizerModel.activeDeviceName = newValue }
    }

    var connectedMagicMice: [ConnectedTouchDevice] {
        connectedDevices.filter(\.isMagicMouse)
    }

    var magicMouseBatteryLevel: Int? {
        connectedMagicMice.first?.batteryLevel
    }

    var hasActiveTargetDevice: Bool {
        if !connectedMagicMice.isEmpty { return true }
        if settings.allowTrackpadForTesting && !connectedDevices.isEmpty { return true }
        return false
    }

    /// Only publish 35 FPS live touch frames to SwiftUI when the Settings visualizer is visible.
    /// Keeps background GPU/MainActor redraws at 0% during normal use.
    var isVisualizerVisible: Bool {
        get { stateLock.withLock { $0.isVisualizerVisible } }
        set {
            stateLock.withLock { $0.isVisualizerVisible = newValue }
            if !newValue && !liveTouches.isEmpty {
                liveTouches = []
            }
        }
    }

    private let multitouchBridge = MultitouchBridge()
    private let eventTapManager = EventTapManager()
    let clickSoundService = ClickSoundService()
    private let actionExecutor: any GestureActionPerforming
    private let cursorLocationProvider: @Sendable () -> CGPoint

    // Ergonomic L/R touch-zone thresholds for Magic Mouse
    nonisolated static let sideClickRightThresholdX: Float = 0.56
    nonisolated static let sideClickMinValidY: Float = 0.22

    private struct RecognizerState: Sendable {
        var currentContacts: [TouchPointSnapshot] = []
        var lastFrameWallTime: TimeInterval = 0
        var activeDeviceIsEligible: Bool = false
        var activeDeviceName: String = "Magic Mouse"

        // Persistent guards surviving session resets
        var isPhysicalButtonPressed: Bool = false
        var lastPhysicalClickWallTime: TimeInterval = -10
        var lastThreeFingerWallTime: TimeInterval = -10
        var tapSuppressUntil: Double = 0
        var lastSingleFingerTapTime: Double = -10

        // Touch session (0 -> N -> 0) scoped to a single device ID
        var inSession: Bool = false
        var activeSessionDeviceID: UInt64?
        var sessionStartTime: Double = 0
        var sessionStartCursor: CGPoint = .zero
        var peakFingerCount: Int = 0
        var totalSessionFrames: Int = 0
        var twoFingerFrames: Int = 0
        var threeFingerFrames: Int = 0
        var firstTwoFingerTime: Double?
        var lastTwoFingerTime: Double?
        var minSecondFingerSize: Float = 1.0
        var firstThreeFingerTime: Double?
        var lastThreeFingerTime: Double?

        var initialPositions: [Int32: (x: Float, y: Float)] = [:]
        var previousFramePositions: [Int32: (x: Float, y: Float)] = [:]
        var maxFingerDisplacement: Float = 0
        var initialTwoFingerPairIDs: (Int32, Int32)?
        var initialTwoFingerSpread: Float?
        var maxSpreadDeltaInSession: Float = 0
        var gestureConsumed: Bool = false
        var didTriggerSteppedPinch: Bool = false

        // Isolated custom gesture recording & post-session path buffer
        var isRecordingCustomGesture: Bool = false
        var recordingPeakFingerCount: Int = 0
        var recordingPoints: [NormalizedTouchPoint] = []
        var customPathFingerCount: Int = 0
        var customPathPoints: [NormalizedTouchPoint] = []
        var hadPhysicalClick: Bool = false
        var cooldownUntil: Double = 0

        // Multi-finger anchor & idle-hover tracking
        var anchorFingerCount: Int = 0
        var anchorTimestamp: Double = 0
        var anchorCursor: CGPoint = .zero
        var anchorCentroid: (x: Float, y: Float) = (0, 0)
        var anchorSpread: Float = 0
        var anchorPositions: [Int32: (x: Float, y: Float)] = [:]
        var idleTwoFingerFrames: Int = 0
        var consecutivePinchFrames: Int = 0
        var lastTwoFingerSpread: Float = 0
        var pinchDirectionSign: Int = 0
        var twoFingerLeftDragActive: Bool = false
        var twoFingerHoldStartTime: Double?
        var twoFingerHoldAnchorCursor: CGPoint?
        var activeDeviceIsMagicMouse: Bool = false
        var lastMultiFingerMagicMouseWallTime: TimeInterval = 0

        // Resting-finger side-click tap tracking (1 -> 2 -> 1)
        var restingTapCandidateID: Int32?
        var restingTapBaseID: Int32?
        var restingTapStartTime: Double = 0
        var restingTapStartPos: (x: Float, y: Float) = (0, 0)
        var restingTapBaseStartPos: (x: Float, y: Float) = (0, 0)
        var restingTapMaxDisp: Float = 0
        var restingTapStartCursor: CGPoint = .zero
        var didTriggerRestingTap: Bool = false

        // UI throttling & single-flight MainActor flush coalescing
        var isVisualizerVisible: Bool = false
        var connectedDeviceCount: Int = 0
        var isEventTapRunning: Bool = false
        var lastUIPushWallTime: TimeInterval = 0
        var lastPublishedWasEmpty: Bool = true
        var isUIFlushScheduled: Bool = false
        var pendingTouchesForUI: [TouchPointSnapshot]?
        var pendingDeviceNameForUI: String?
        var pendingGestureLogs: [GestureLogEntry] = []
    }

    private let stateLock = OSAllocatedUnfairLock(initialState: RecognizerState())
    private let recordingCallbacksLock = OSAllocatedUnfairLock<CustomGestureRecordingCallbacks>(initialState: CustomGestureRecordingCallbacks())

    private struct CustomGestureRecordingCallbacks: Sendable {
        var onLivePath: (@Sendable (_ fingerCount: Int, _ points: [NormalizedTouchPoint]) -> Void)?
        var onCompleted: (@Sendable (_ fingerCount: Int, _ points: [NormalizedTouchPoint]) -> Void)?
    }

    func startCustomGestureRecording(
        onLivePath: @escaping @Sendable (_ fingerCount: Int, _ points: [NormalizedTouchPoint]) -> Void,
        onCompleted: @escaping @Sendable (_ fingerCount: Int, _ points: [NormalizedTouchPoint]) -> Void
    ) {
        recordingCallbacksLock.withLock {
            $0.onLivePath = onLivePath
            $0.onCompleted = onCompleted
        }
        stateLock.withLock {
            $0.isRecordingCustomGesture = true
            $0.recordingPeakFingerCount = 0
            $0.recordingPoints.removeAll(keepingCapacity: true)
        }
    }

    func stopCustomGestureRecording() {
        recordingCallbacksLock.withLock {
            $0.onLivePath = nil
            $0.onCompleted = nil
        }
        stateLock.withLock {
            $0.isRecordingCustomGesture = false
            $0.recordingPeakFingerCount = 0
            $0.recordingPoints.removeAll(keepingCapacity: true)
        }
    }
    private var permissionPollTask: Task<Void, Never>?

    init(
        settings: GestureSettings,
        actionExecutor: any GestureActionPerforming = ActionExecutor(),
        cursorLocationProvider: @escaping @Sendable () -> CGPoint = { CGEvent(source: nil)?.location ?? .zero }
    ) {
        self.settings = settings
        self.actionExecutor = actionExecutor
        self.cursorLocationProvider = cursorLocationProvider
        self.isMultitouchAvailable = multitouchBridge.isFrameworkAvailable
        self.isAccessibilityGranted = EventTapManager.isAccessibilityTrusted()

        wireCallbacks()
    }

    deinit {
        permissionPollTask?.cancel()
        clickSoundService.stop()
        multitouchBridge.stop()
        eventTapManager.stop()
    }

    func start() {
        refreshPermissionsAndEventTap()
        multitouchBridge.start()
        clickSoundService.start()

        permissionPollTask?.cancel()
        permissionPollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                let interval: Double = (self?.isAccessibilityGranted == true && self?.isEventTapRunning == true) ? 5.0 : 1.5
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { break }
                self?.refreshPermissionsAndEventTap()
            }
        }
    }

    func stop() {
        permissionPollTask?.cancel()
        permissionPollTask = nil
        let shouldReleaseLeftDrag = stateLock.withLock { state -> Bool in
            guard state.twoFingerLeftDragActive else { return false }
            state.twoFingerLeftDragActive = false
            state.twoFingerHoldStartTime = nil
            state.twoFingerHoldAnchorCursor = nil
            return true
        }
        eventTapManager.endTwoFingerLeftDrag()
        if shouldReleaseLeftDrag {
            actionExecutor.perform(.twoFingerLeftDragEnd)
        }
        multitouchBridge.stop()
        eventTapManager.stop()
        clickSoundService.stop()
        isEventTapRunning = false
    }

    func requestAccessibility() {
        _ = EventTapManager.requestAccessibilityPermission()
        refreshPermissionsAndEventTap()
    }

    func rescanDevices() {
        multitouchBridge.refreshDevices()
    }

    // MARK: - Test & Benchmark Hooks
    nonisolated func simulateTouchFrame(
        device: ConnectedTouchDevice,
        touches: [TouchPointSnapshot],
        timestamp: Double
    ) {
        processMultitouchFrame(device: device, touches: touches, timestamp: timestamp)
    }

    nonisolated func simulatePhysicalClickRemap() -> RecognizedGesture? {
        evaluatePhysicalClickRemap()
    }

    nonisolated func simulatePhysicalButtonStateForTesting(isPressed: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        stateLock.withLock { state in
            state.isPhysicalButtonPressed = isPressed
            state.lastPhysicalClickWallTime = now
            state.hadPhysicalClick = true
        }
    }

    nonisolated func simulateShouldSuppressNativeSmartZoomForTesting() -> Bool {
        shouldSuppressSmartZoom()
    }

    nonisolated func simulateShouldSuppressScrollWheelForTesting() -> Bool {
        shouldSuppressScrollWheel()
    }

    nonisolated func trackedSlotCountsForTesting() -> (initialCount: Int, anchorCount: Int, currentContactsCount: Int) {
        stateLock.withLock { state in
            (state.initialPositions.count, state.anchorPositions.count, state.currentContacts.count)
        }
    }

    nonisolated func diagnosticContext() -> ResourceMonitor.DiagnosticContext {
        let trusted = EventTapManager.isAccessibilityTrusted()
        return stateLock.withLock { state in
            ResourceMonitor.DiagnosticContext(
                settingsWindowOpen: state.isVisualizerVisible,
                connectedDeviceCount: state.connectedDeviceCount,
                isEventTapRunning: state.isEventTapRunning,
                isAccessibilityGranted: trusted
            )
        }
    }

    private func refreshPermissionsAndEventTap() {
        let trusted = EventTapManager.isAccessibilityTrusted()
        isAccessibilityGranted = trusted
        if trusted {
            if !eventTapManager.isTapActive {
                _ = eventTapManager.start()
            }
            isEventTapRunning = eventTapManager.isTapActive
        } else {
            if eventTapManager.isTapActive {
                eventTapManager.stop()
            }
            isEventTapRunning = false
        }
        let running = isEventTapRunning
        stateLock.withLock { $0.isEventTapRunning = running }
    }

    private func wireCallbacks() {
        settings.onDeviceFilterChanged = { [weak self] in
            self?.stateLock.withLock { state in
                state = RecognizerState()
            }
            self?.liveTouches = []
        }

        multitouchBridge.onDevicesChanged = { [weak self] devices in
            self?.handleConnectedDevicesChanged(devices)
        }

        multitouchBridge.onFrame = { [weak self] device, touches, timestamp in
            self?.processMultitouchFrame(device: device, touches: touches, timestamp: timestamp)
        }

        eventTapManager.onPhysicalClickDetected = { [weak self] in
            let now = ProcessInfo.processInfo.systemUptime
            self?.stateLock.withLock { state in
                state.hadPhysicalClick = true
                state.lastPhysicalClickWallTime = now
            }
        }

        eventTapManager.onPhysicalButtonStateChanged = { [weak self] isPressed in
            let now = ProcessInfo.processInfo.systemUptime
            self?.stateLock.withLock { state in
                state.isPhysicalButtonPressed = isPressed
                state.lastPhysicalClickWallTime = now
                state.hadPhysicalClick = true
            }
        }

        eventTapManager.shouldRemapPhysicalClickToMiddle = { [weak self] in
            guard let self else { return nil }
            return self.evaluatePhysicalClickRemap()
        }

        eventTapManager.shouldSuppressNativeSmartZoom = { [weak self] in
            guard let self else { return false }
            return self.shouldSuppressSmartZoom()
        }

        eventTapManager.shouldSuppressScrollWheel = { [weak self] in
            guard let self else { return false }
            return self.shouldSuppressScrollWheel()
        }

        eventTapManager.onPhysicalMiddleClickTriggered = { [weak self] gesture in
            guard let self else { return }
            let deviceName = self.stateLock.withLock { $0.activeDeviceName }
            self.recordRecognizedGesture(gesture, deviceName: deviceName)
        }
    }

    nonisolated func simulateDevicesChangedForTesting(_ devices: [ConnectedTouchDevice]) {
        handleConnectedDevicesChanged(devices)
    }

    private nonisolated func handleConnectedDevicesChanged(_ devices: [ConnectedTouchDevice]) {
        let snapshot = settings.currentSnapshot()
        let hasEligible = devices.contains { $0.isMagicMouse || snapshot.allowTrackpadForTesting }

        if !hasEligible {
            let shouldReleaseLeftDrag = stateLock.withLock { state -> Bool in
                let wasDragging = state.twoFingerLeftDragActive
                state.currentContacts = []
                state.activeDeviceIsEligible = false
                state.activeDeviceIsMagicMouse = false
                resetSession(&state)
                return wasDragging
            }
            eventTapManager.endTwoFingerLeftDrag()
            if shouldReleaseLeftDrag {
                actionExecutor.perform(.twoFingerLeftDragEnd, action: nil)
            }
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            self.connectedDevices = devices
            let count = devices.count
            self.stateLock.withLock { $0.connectedDeviceCount = count }
            let hasMagicMouse = devices.contains(where: \.isMagicMouse)
            self.settings.magicMouseSpeedManager.handleMagicMouseConnectionChanged(hasMagicMouse)
            if !hasEligible, !self.liveTouches.isEmpty {
                self.liveTouches = []
            }
        }
    }

    private nonisolated func shouldSuppressScrollWheel() -> Bool {
        let snapshot = settings.currentSnapshot()
        guard snapshot.isEnabled else { return false }
        let now = ProcessInfo.processInfo.systemUptime
        return stateLock.withLock { state in
            if state.twoFingerLeftDragActive {
                return true
            }
            guard state.activeDeviceIsMagicMouse else {
                return false
            }
            if state.currentContacts.count >= 2 {
                return true
            }
            // Suppress trailing momentum/inertia scroll right after lifting 2+ fingers off Magic Mouse
            return (now - state.lastMultiFingerMagicMouseWallTime) < 0.22
        }
    }

    private nonisolated func shouldSuppressSmartZoom() -> Bool {
        let snapshot = settings.currentSnapshot()
        guard snapshot.isEnabled else { return false }
        let now = ProcessInfo.processInfo.systemUptime
        return stateLock.withLock { state in
            guard state.activeDeviceIsEligible else { return false }
            // Suppress macOS 1-finger double-tap Smart Zoom whenever 1-finger Tap-to-Click is active
            // or during/shortly after a physical double-click on Magic Mouse.
            if snapshot.singleFingerTapClickEnabled && (now - state.lastFrameWallTime < 0.80) {
                return true
            }
            if state.isPhysicalButtonPressed || (now - state.lastPhysicalClickWallTime < 0.80) {
                return true
            }
            return false
        }
    }

    private nonisolated func evaluatePhysicalClickRemap() -> RecognizedGesture? {
        let snapshot = settings.currentSnapshot()
        guard snapshot.isEnabled else { return nil }

        let now = ProcessInfo.processInfo.systemUptime
        return stateLock.withLock { state -> RecognizedGesture? in
            guard state.activeDeviceIsEligible,
                  now - state.lastFrameWallTime < 0.35,
                  !state.didTriggerSteppedPinch
            else { return nil }

            let contacts = state.currentContacts
            let hasThreeFingerEvidence =
                contacts.count >= 3 ||
                (contacts.count != 1 && now - state.lastThreeFingerWallTime < 0.35)
            if hasThreeFingerEvidence && snapshot.threeFingerClickMiddleClick {
                state.gestureConsumed = true
                return .clickThreeFingerMiddle
            }

            if contacts.count == 1 && snapshot.singleFingerCenterClick {
                let finger = contacts[0]
                if finger.x >= 0.38 && finger.x <= 0.62 && finger.y >= 0.25 {
                    state.gestureConsumed = true
                    return .clickCenterMiddle
                }
            }

            return nil
        }
    }

    private nonisolated func processMultitouchFrame(
        device: ConnectedTouchDevice,
        touches: [TouchPointSnapshot],
        timestamp: Double
    ) {
        let snapshot = settings.currentSnapshot()
        let isEligibleDevice = device.isMagicMouse || (snapshot.allowTrackpadForTesting && !device.isMagicMouse)
        guard isEligibleDevice else { return }

        let minSize = snapshot.sensitivity.minTouchSize
        let firmContacts = touches.filter { $0.isTouching && $0.size >= minSize }
        // On Magic Mouse's steeply curved right rim, the 3rd (ring) finger often registers
        // a lighter capacitive contact (size >= 0.05, state 3/4/5/7). Promote rim contacts
        // ONLY when at least 2 firm fingers are already touching so 1F/2F anti-ghosting stays strict.
        let activeContacts: [TouchPointSnapshot]
        if firmContacts.count >= 2 && touches.count >= 3 {
            let firmIDs = Set(firmContacts.map(\.id))
            let extraRimContacts = touches.filter { t in
                !firmIDs.contains(t.id) &&
                (t.state == 3 || t.state == 4 || t.state == 5 || t.state == 7) &&
                t.size >= 0.05
            }
            activeContacts = firmContacts + extraRimContacts
        } else {
            activeContacts = firmContacts
        }
        let wallNow = ProcessInfo.processInfo.systemUptime

        // Sample cursor on session start/end or when anchoring 2 fingers
        let needsCursorSample = stateLock.withLock { state in
            (!state.inSession && !activeContacts.isEmpty) ||
            (state.inSession && activeContacts.isEmpty) ||
            (activeContacts.count == 2 && state.anchorFingerCount != 2)
        }
        let sampledCursor = needsCursorSample ? cursorLocationProvider() : .zero

        var matchedCustomGesture: CustomGesture?
        var recordingLiveUpdate: (Int, [NormalizedTouchPoint])?
        var recordingCompleted: (Int, [NormalizedTouchPoint])?

        let (triggeredGesture, shouldScheduleFlush) = stateLock.withLock { state -> (RecognizedGesture?, Bool) in
            // Scope active touch sessions to a single device so interleaved frames
            // from a second eligible device (e.g. Trackpad + Magic Mouse) cannot corrupt state.
            if state.inSession,
               let sessionDeviceID = state.activeSessionDeviceID,
               sessionDeviceID != device.id {
                return (nil, false)
            }
            if !state.inSession, activeContacts.isEmpty,
               let sessionDeviceID = state.activeSessionDeviceID,
               sessionDeviceID != device.id {
                return (nil, false)
            }

            state.currentContacts = activeContacts
            state.lastFrameWallTime = wallNow
            state.activeDeviceIsEligible = true
            state.activeDeviceIsMagicMouse = device.isMagicMouse
            state.activeDeviceName = device.name
            if device.isMagicMouse && activeContacts.count >= 2 {
                state.lastMultiFingerMagicMouseWallTime = wallNow
            }
            if activeContacts.count >= 3 {
                state.lastThreeFingerWallTime = wallNow
            }

            let isDirectClickLock = state.isPhysicalButtonPressed ||
                (wallNow - state.lastPhysicalClickWallTime < Self.postPhysicalClickThreeFingerLockoutSeconds)
            let isDoubleClickBounceLock = isDirectClickLock ||
                (wallNow - state.lastPhysicalClickWallTime < Self.postPhysicalClickLockoutSeconds)
            if isDirectClickLock {
                state.hadPhysicalClick = true
            }

            var hasNewUIData = false
            if state.isVisualizerVisible {
                if activeContacts.isEmpty {
                    if !state.lastPublishedWasEmpty {
                        state.lastPublishedWasEmpty = true
                        state.lastUIPushWallTime = wallNow
                        state.pendingTouchesForUI = []
                        state.pendingDeviceNameForUI = device.name
                        hasNewUIData = true
                    }
                } else if wallNow - state.lastUIPushWallTime >= (1.0 / 35.0) {
                    state.lastPublishedWasEmpty = false
                    state.lastUIPushWallTime = wallNow
                    state.pendingTouchesForUI = activeContacts
                    state.pendingDeviceNameForUI = device.name
                    hasNewUIData = true
                }
            }

            func finish(_ recognized: RecognizedGesture?) -> (RecognizedGesture?, Bool) {
                if let recognized {
                    let entry = GestureLogEntry(gesture: recognized, deviceName: device.name, date: Date())
                    state.pendingGestureLogs.append(entry)
                    if state.pendingGestureLogs.count > Self.maxHistoryEntries {
                        state.pendingGestureLogs.removeFirst(state.pendingGestureLogs.count - Self.maxHistoryEntries)
                    }
                    hasNewUIData = true
                }
                if hasNewUIData && !state.isUIFlushScheduled {
                    state.isUIFlushScheduled = true
                    return (recognized, true)
                }
                return (recognized, false)
            }

            guard snapshot.isEnabled else {
                var releaseDrag: RecognizedGesture?
                if state.twoFingerLeftDragActive {
                    state.twoFingerLeftDragActive = false
                    eventTapManager.endTwoFingerLeftDrag()
                    releaseDrag = .twoFingerLeftDragEnd
                }
                resetSession(&state)
                return finish(releaseDrag)
            }

            if state.twoFingerLeftDragActive {
                if !snapshot.twoFingerLeftDrag || activeContacts.count != 2 || isDirectClickLock || state.isPhysicalButtonPressed {
                    state.twoFingerLeftDragActive = false
                    state.twoFingerHoldStartTime = nil
                    state.twoFingerHoldAnchorCursor = nil
                    eventTapManager.endTwoFingerLeftDrag()
                    if activeContacts.isEmpty {
                        resetSession(&state)
                    } else {
                        state.gestureConsumed = true
                        updatePreviousFramePositions(&state, contacts: activeContacts)
                    }
                    return finish(.twoFingerLeftDragEnd)
                }
                updatePreviousFramePositions(&state, contacts: activeContacts)
                return finish(nil)
            }

            // Isolated Custom Gesture Recording Mode: captures raw touch path without triggering any built-in gestures
            if state.isRecordingCustomGesture {
                if activeContacts.isEmpty {
                    if !state.recordingPoints.isEmpty {
                        recordingCompleted = (state.recordingPeakFingerCount, state.recordingPoints)
                        state.recordingPeakFingerCount = 0
                        state.recordingPoints.removeAll(keepingCapacity: true)
                    }
                    return finish(nil)
                }

                let c = centroid(of: activeContacts)
                let pt = NormalizedTouchPoint(x: Double(c.x), y: Double(c.y))
                if activeContacts.count > state.recordingPeakFingerCount {
                    state.recordingPeakFingerCount = activeContacts.count
                    state.recordingPoints.removeAll(keepingCapacity: true)
                    state.recordingPoints.append(pt)
                } else if activeContacts.count == state.recordingPeakFingerCount {
                    if let last = state.recordingPoints.last {
                        if hypot(pt.x - last.x, pt.y - last.y) >= 0.008, state.recordingPoints.count < 160 {
                            state.recordingPoints.append(pt)
                        }
                    } else {
                        state.recordingPoints.append(pt)
                    }
                }
                recordingLiveUpdate = (state.recordingPeakFingerCount, state.recordingPoints)
                return finish(nil)
            }

            if activeContacts.isEmpty {
                var tapResult: RecognizedGesture?
                if state.inSession {
                    tapResult = evaluateTapOnRelease(
                        state: &state,
                        snapshot: snapshot,
                        timestamp: timestamp,
                        currentCursor: sampledCursor,
                        isDoubleClickBounceLocked: isDoubleClickBounceLock
                    )
                    if tapResult == .tapLeftClick || tapResult == .sideClickLeft {
                        state.lastSingleFingerTapTime = timestamp
                    }

                    // Isolated post-session custom gesture check:
                    // Only runs if user has saved custom gestures AND no built-in gesture consumed this touch session.
                    if tapResult == nil,
                       !state.gestureConsumed,
                       !state.hadPhysicalClick,
                       !snapshot.customGestures.isEmpty,
                       !state.customPathPoints.isEmpty {
                        if let match = CustomGestureMatcher.bestMatch(
                            rawPoints: state.customPathPoints,
                            fingerCount: state.customPathFingerCount,
                            candidates: snapshot.customGestures
                        ) {
                            matchedCustomGesture = match.gesture
                        }
                    }

                    resetSession(&state)
                }
                return finish(tapResult)
            }

            if !state.inSession {
                state.inSession = true
                state.activeSessionDeviceID = device.id
                state.sessionStartTime = timestamp
                state.sessionStartCursor = sampledCursor
                state.peakFingerCount = activeContacts.count
                state.totalSessionFrames = 0
                state.twoFingerFrames = 0
                state.threeFingerFrames = 0
                state.firstTwoFingerTime = nil
                state.lastTwoFingerTime = nil
                state.minSecondFingerSize = 1.0
                state.firstThreeFingerTime = nil
                state.lastThreeFingerTime = nil
                state.initialPositions.removeAll(keepingCapacity: true)
                state.previousFramePositions.removeAll(keepingCapacity: true)
                state.maxFingerDisplacement = 0
                state.initialTwoFingerPairIDs = nil
                state.initialTwoFingerSpread = nil
                state.maxSpreadDeltaInSession = 0
                state.gestureConsumed = false
                state.didTriggerSteppedPinch = false
                state.hadPhysicalClick = isDirectClickLock
                state.anchorFingerCount = 0
            }

            state.totalSessionFrames += 1
            state.peakFingerCount = max(state.peakFingerCount, activeContacts.count)

            // Collect compact path only when user has saved custom gestures (zero overhead otherwise)
            if !snapshot.customGestures.isEmpty, !state.gestureConsumed {
                let c = centroid(of: activeContacts)
                let pt = NormalizedTouchPoint(x: Double(c.x), y: Double(c.y))
                if activeContacts.count > state.customPathFingerCount {
                    state.customPathFingerCount = activeContacts.count
                    state.customPathPoints.removeAll(keepingCapacity: true)
                    state.customPathPoints.append(pt)
                } else if activeContacts.count == state.customPathFingerCount {
                    if let last = state.customPathPoints.last {
                        if hypot(pt.x - last.x, pt.y - last.y) >= 0.008, state.customPathPoints.count < 128 {
                            state.customPathPoints.append(pt)
                        }
                    } else {
                        state.customPathPoints.append(pt)
                    }
                }
            }

            if activeContacts.count == 2 {
                state.twoFingerFrames += 1
                if state.firstTwoFingerTime == nil {
                    state.firstTwoFingerTime = timestamp
                }
                state.lastTwoFingerTime = timestamp
                let weakerFingerSize = min(activeContacts[0].size, activeContacts[1].size)
                state.minSecondFingerSize = min(state.minSecondFingerSize, weakerFingerSize)
            } else if activeContacts.count >= 3 {
                state.threeFingerFrames += 1
                if state.firstThreeFingerTime == nil {
                    state.firstThreeFingerTime = timestamp
                }
                state.lastThreeFingerTime = timestamp
            }

            for contact in activeContacts {
                if let origin = state.initialPositions[contact.id] {
                    let dist = hypot(contact.x - origin.x, contact.y - origin.y)
                    if dist > state.maxFingerDisplacement {
                        state.maxFingerDisplacement = dist
                    }
                } else {
                    if state.initialPositions.count >= Self.maxTrackedFingerSlots {
                        let activeIDs = Set(activeContacts.map(\.id))
                        state.initialPositions = state.initialPositions.filter { activeIDs.contains($0.key) }
                    }
                    if state.initialPositions.count < Self.maxTrackedFingerSlots {
                        state.initialPositions[contact.id] = (contact.x, contact.y)
                    }
                }
            }

            if activeContacts.count == 2 {
                let idA = min(activeContacts[0].id, activeContacts[1].id)
                let idB = max(activeContacts[0].id, activeContacts[1].id)
                let twoFingerDist = hypot(
                    activeContacts[0].x - activeContacts[1].x,
                    activeContacts[0].y - activeContacts[1].y
                )
                if let pair = state.initialTwoFingerPairIDs,
                   let baseSpread = state.initialTwoFingerSpread {
                    if pair.0 == idA && pair.1 == idB {
                        let delta = abs(twoFingerDist - baseSpread)
                        if delta > state.maxSpreadDeltaInSession {
                            state.maxSpreadDeltaInSession = delta
                        }
                    }
                } else {
                    state.initialTwoFingerPairIDs = (idA, idB)
                    state.initialTwoFingerSpread = twoFingerDist
                }
            }

            if activeContacts.count != state.anchorFingerCount {
                state.twoFingerHoldStartTime = nil
                state.twoFingerHoldAnchorCursor = nil

                var restingTapResult: RecognizedGesture?
                if snapshot.singleFingerSideClick,
                   !state.gestureConsumed,
                   !state.didTriggerSteppedPinch,
                   !state.hadPhysicalClick,
                   !state.isPhysicalButtonPressed,
                   !isDoubleClickBounceLock,
                   timestamp >= state.cooldownUntil,
                   timestamp >= state.tapSuppressUntil {
                    if state.anchorFingerCount == 1,
                       activeContacts.count == 2,
                       state.previousFramePositions.count == 1,
                       let baseID = state.previousFramePositions.keys.first,
                       let baseFinger = activeContacts.first(where: { $0.id == baseID }),
                       let newFinger = activeContacts.first(where: { $0.id != baseID }) {
                        state.restingTapCandidateID = newFinger.id
                        state.restingTapBaseID = baseID
                        state.restingTapStartTime = timestamp
                        state.restingTapStartPos = (newFinger.x, newFinger.y)
                        state.restingTapBaseStartPos = (baseFinger.x, baseFinger.y)
                        state.restingTapMaxDisp = 0
                        state.restingTapStartCursor = cursorLocationProvider()
                    } else if state.anchorFingerCount == 2,
                              activeContacts.count == 1,
                              state.restingTapCandidateID != nil,
                              let baseID = state.restingTapBaseID,
                              activeContacts[0].id == baseID {
                        let duration = timestamp - state.restingTapStartTime
                        let curCursor = cursorLocationProvider()
                        let cursorTravel = hypot(
                            curCursor.x - state.restingTapStartCursor.x,
                            curCursor.y - state.restingTapStartCursor.y
                        )
                        let maxCursorTravel = Self.maxTapCursorTravel(for: snapshot, isThreeFinger: false)
                        if duration >= 0.018,
                           duration <= snapshot.sensitivity.maxTapDuration,
                           state.restingTapMaxDisp <= snapshot.sensitivity.maxTapMovement,
                           state.restingTapStartPos.y >= Self.sideClickMinValidY,
                           cursorTravel <= maxCursorTravel {
                            restingTapResult = state.restingTapStartPos.x < snapshot.sideClickRightThresholdX
                                ? .sideClickLeft
                                : .sideClickRight
                            state.didTriggerRestingTap = true
                            state.cooldownUntil = timestamp + 0.02
                            if restingTapResult == .sideClickLeft {
                                state.lastSingleFingerTapTime = timestamp
                            }
                        }
                        state.restingTapCandidateID = nil
                        state.restingTapBaseID = nil
                    } else {
                        state.restingTapCandidateID = nil
                        state.restingTapBaseID = nil
                    }
                } else {
                    state.restingTapCandidateID = nil
                    state.restingTapBaseID = nil
                }

                let anchorPt = needsCursorSample ? sampledCursor : state.sessionStartCursor
                setAnchor(&state, contacts: activeContacts, timestamp: timestamp, cursor: anchorPt)
                updatePreviousFramePositions(&state, contacts: activeContacts)
                return finish(restingTapResult)
            }

            if activeContacts.count == 2,
               let candID = state.restingTapCandidateID,
               let baseID = state.restingTapBaseID {
                if let cand = activeContacts.first(where: { $0.id == candID }),
                   let base = activeContacts.first(where: { $0.id == baseID }) {
                    let candDisp = hypot(cand.x - state.restingTapStartPos.x, cand.y - state.restingTapStartPos.y)
                    let baseDisp = hypot(base.x - state.restingTapBaseStartPos.x, base.y - state.restingTapBaseStartPos.y)
                    if candDisp > state.restingTapMaxDisp {
                        state.restingTapMaxDisp = candDisp
                    }
                    if candDisp > snapshot.sensitivity.maxTapMovement ||
                       baseDisp > snapshot.sensitivity.maxTapMovement * 1.4 ||
                       (timestamp - state.restingTapStartTime) > snapshot.sensitivity.maxTapDuration {
                        state.restingTapCandidateID = nil
                        state.restingTapBaseID = nil
                    }
                } else {
                    state.restingTapCandidateID = nil
                    state.restingTapBaseID = nil
                }
            }

            // Re-anchor 2-finger pinch baseline whenever fingers rest idle on the mouse surface
            // (e.g. while moving the mouse to hover over a button before clicking).
            if activeContacts.count == 2 && !state.didTriggerSteppedPinch {
                let c0 = activeContacts[0]
                let c1 = activeContacts[1]
                if let p0 = state.previousFramePositions[c0.id],
                   let p1 = state.previousFramePositions[c1.id] {
                    let step0 = hypot(c0.x - p0.x, c0.y - p0.y)
                    let step1 = hypot(c1.x - p1.x, c1.y - p1.y)
                    if step0 < 0.0025 && step1 < 0.0025 {
                        state.idleTwoFingerFrames += 1
                        state.consecutivePinchFrames = 0
                        if state.idleTwoFingerFrames >= 5 {
                            let curCursor = cursorLocationProvider()
                            setAnchor(&state, contacts: activeContacts, timestamp: timestamp, cursor: curCursor)
                        }
                    } else {
                        state.idleTwoFingerFrames = 0
                    }
                }
            }

            guard !state.gestureConsumed,
                  !state.hadPhysicalClick,
                  !state.isPhysicalButtonPressed,
                  !isDirectClickLock,
                  timestamp >= state.cooldownUntil
            else {
                state.twoFingerHoldStartTime = nil
                state.twoFingerHoldAnchorCursor = nil
                updatePreviousFramePositions(&state, contacts: activeContacts)
                return finish(nil)
            }

            if activeContacts.count == 2, snapshot.twoFingerLeftDrag {
                let c0 = activeContacts[0]
                let c1 = activeContacts[1]
                let isStationary = (state.previousFramePositions[c0.id].map {
                    hypot(c0.x - $0.x, c0.y - $0.y) < 0.0025
                } ?? true)
                    && (state.previousFramePositions[c1.id].map {
                        hypot(c1.x - $0.x, c1.y - $0.y) < 0.0025
                    } ?? true)

                if isStationary {
                    if let holdStart = state.twoFingerHoldStartTime {
                        if timestamp - holdStart >= 0.28 {
                            let curCursor = cursorLocationProvider()
                            if let anchorCursor = state.twoFingerHoldAnchorCursor {
                                let cursorTravel = hypot(curCursor.x - anchorCursor.x, curCursor.y - anchorCursor.y)
                                if cursorTravel >= 3.0 {
                                    state.twoFingerLeftDragActive = true
                                    state.gestureConsumed = true
                                    eventTapManager.beginTwoFingerLeftDrag()
                                    updatePreviousFramePositions(&state, contacts: activeContacts)
                                    return finish(.twoFingerLeftDragStart)
                                }
                            } else {
                                state.twoFingerHoldAnchorCursor = curCursor
                            }
                        }
                    } else {
                        state.twoFingerHoldStartTime = timestamp
                        state.twoFingerHoldAnchorCursor = nil
                    }
                } else {
                    state.twoFingerHoldStartTime = nil
                    state.twoFingerHoldAnchorCursor = nil
                }
            }

            var recognized: RecognizedGesture?
            if activeContacts.count == 3 {
                // 55ms stabilization window lets physical 3-finger clicks close the switch
                // before 3-finger pinch/swipe evaluates.
                guard timestamp - state.anchorTimestamp >= 0.055 else {
                    updatePreviousFramePositions(&state, contacts: activeContacts)
                    return finish(nil)
                }
                recognized = evaluateThreeFingerGestures(
                    state: &state,
                    contacts: activeContacts,
                    snapshot: snapshot,
                    timestamp: timestamp
                )
            } else if activeContacts.count == 2 && state.peakFingerCount == 2 {
                guard !isDoubleClickBounceLock,
                      timestamp - state.anchorTimestamp >= 0.055
                else {
                    updatePreviousFramePositions(&state, contacts: activeContacts)
                    return finish(nil)
                }
                recognized = evaluateTwoFingerGestures(
                    state: &state,
                    contacts: activeContacts,
                    snapshot: snapshot,
                    timestamp: timestamp
                )
            } else if activeContacts.count == 1 && AppSwitcherHUDController.isHUDVisible {
                let curCentroid = centroid(of: activeContacts)
                let dx = curCentroid.x - state.anchorCentroid.x
                let dy = curCentroid.y - state.anchorCentroid.y
                if abs(dx) >= 0.10 && abs(dx) > abs(dy) * 1.25 {
                    let stepReverse = (dx < 0)
                    setAnchor(&state, contacts: activeContacts, timestamp: timestamp, cursor: cursorLocationProvider())
                    state.cooldownUntil = timestamp + 0.14
                    state.tapSuppressUntil = max(state.tapSuppressUntil, timestamp + 0.35)
                    Task { @MainActor in
                        AppSwitcherHUDController.shared.step(reverse: stepReverse)
                    }
                }
            }

            updatePreviousFramePositions(&state, contacts: activeContacts)
            return finish(recognized)
        }

        if let (fingers, livePoints) = recordingLiveUpdate {
            let cb = recordingCallbacksLock.withLock { $0.onLivePath }
            cb?(fingers, livePoints)
        }
        if let (fingers, finalPoints) = recordingCompleted {
            let cb = recordingCallbacksLock.withLock { $0.onCompleted }
            cb?(fingers, finalPoints)
        }

        if let triggeredGesture {
            let overrideAction = snapshot.actionOverrides[triggeredGesture]
            if snapshot.headphoneClickSoundEnabled,
               Self.shouldPlayTapClickSound(for: triggeredGesture, overrideAction: overrideAction) {
                clickSoundService.playTapClickIfHeadphonesConnected(
                    style: snapshot.headphoneClickSoundStyle,
                    volume: snapshot.headphoneClickSoundVolume
                )
            }
            actionExecutor.perform(triggeredGesture, action: overrideAction)
        } else if let matchedCustomGesture {
            actionExecutor.performAction(matchedCustomGesture.action)
        }

        if shouldScheduleFlush {
            scheduleCoalescedUIFlush()
        }
    }

    nonisolated static func shouldPlayTapClickSound(
        for gesture: RecognizedGesture,
        overrideAction: GestureAction?
    ) -> Bool {
        if case .disabled = overrideAction {
            return false
        }
        switch gesture {
        case .tapLeftClick,
             .sideClickLeft,
             .tapRightClick,
             .sideClickRight,
             .tapMiddleClick,
             .twoFingerLeftDragStart:
            return true
        default:
            return false
        }
    }

    private nonisolated func updatePreviousFramePositions(
        _ state: inout RecognizerState,
        contacts: [TouchPointSnapshot]
    ) {
        state.previousFramePositions.removeAll(keepingCapacity: true)
        for c in contacts.prefix(Self.maxTrackedFingerSlots) {
            state.previousFramePositions[c.id] = (c.x, c.y)
        }
    }

    private nonisolated func setAnchor(
        _ state: inout RecognizerState,
        contacts: [TouchPointSnapshot],
        timestamp: Double,
        cursor: CGPoint
    ) {
        state.anchorFingerCount = contacts.count
        state.anchorTimestamp = timestamp
        state.anchorCursor = cursor
        state.anchorCentroid = centroid(of: contacts)
        let curSpread = spread(of: contacts, around: state.anchorCentroid)
        state.anchorSpread = curSpread
        state.lastTwoFingerSpread = curSpread
        state.idleTwoFingerFrames = 0
        state.consecutivePinchFrames = 0
        state.pinchDirectionSign = 0
        state.anchorPositions.removeAll(keepingCapacity: true)
        for c in contacts.prefix(Self.maxTrackedFingerSlots) {
            state.anchorPositions[c.id] = (c.x, c.y)
        }
    }

    private nonisolated func resetSession(_ state: inout RecognizerState) {
        state.inSession = false
        state.activeSessionDeviceID = nil
        state.peakFingerCount = 0
        state.totalSessionFrames = 0
        state.twoFingerFrames = 0
        state.threeFingerFrames = 0
        state.firstTwoFingerTime = nil
        state.lastTwoFingerTime = nil
        state.minSecondFingerSize = 1.0
        state.firstThreeFingerTime = nil
        state.lastThreeFingerTime = nil
        state.initialPositions.removeAll(keepingCapacity: false)
        state.previousFramePositions.removeAll(keepingCapacity: false)
        state.maxFingerDisplacement = 0
        state.initialTwoFingerPairIDs = nil
        state.initialTwoFingerSpread = nil
        state.maxSpreadDeltaInSession = 0
        state.gestureConsumed = false
        state.didTriggerSteppedPinch = false
        state.customPathFingerCount = 0
        state.customPathPoints.removeAll(keepingCapacity: true)
        state.hadPhysicalClick = false
        state.anchorFingerCount = 0
        state.idleTwoFingerFrames = 0
        state.consecutivePinchFrames = 0
        state.pinchDirectionSign = 0
        state.twoFingerLeftDragActive = false
        
        state.twoFingerHoldStartTime = nil
        state.twoFingerHoldAnchorCursor = nil
        state.restingTapCandidateID = nil
        state.restingTapBaseID = nil
        state.restingTapMaxDisp = 0
        state.didTriggerRestingTap = false
        state.anchorPositions.removeAll(keepingCapacity: false)
    }

    private nonisolated static func maxTapCursorTravel(
        for snapshot: SettingsSnapshot,
        isThreeFinger: Bool
    ) -> CGFloat {
        let base: CGFloat = isThreeFinger ? 22.0 : 16.0
        guard snapshot.magicMouseCursorSpeedEnabled,
              snapshot.magicMouseCursorSpeed > SystemCursorSpeedController.systemStandardMaxSpeed
        else {
            return base
        }
        let extraRatio = min(
            max((snapshot.magicMouseCursorSpeed - SystemCursorSpeedController.systemStandardMaxSpeed) / 3.0, 0),
            1.0
        )
        return base + CGFloat(extraRatio) * 12.0
    }

    private nonisolated func evaluateTapOnRelease(
        state: inout RecognizerState,
        snapshot: SettingsSnapshot,
        timestamp: Double,
        currentCursor: CGPoint,
        isDoubleClickBounceLocked: Bool
    ) -> RecognizedGesture? {
        guard !state.gestureConsumed,
              !state.didTriggerSteppedPinch,
              !state.didTriggerRestingTap,
              !state.hadPhysicalClick,
              !state.isPhysicalButtonPressed,
              timestamp >= state.cooldownUntil,
              timestamp >= state.tapSuppressUntil
        else { return nil }

        // 3-finger taps on Magic Mouse's curved arch take slightly longer and involve
        // natural pad roll of the shorter ring finger on the right rim.
        let isThreeFingerCandidate = (state.peakFingerCount >= 3 && state.threeFingerFrames >= 2)
        let allowedDuration = isThreeFingerCandidate
            ? (snapshot.sensitivity.maxTapDuration + 0.14)
            : snapshot.sensitivity.maxTapDuration
        let allowedMovement = isThreeFingerCandidate
            ? (snapshot.sensitivity.maxTapMovement * 1.95)
            : snapshot.sensitivity.maxTapMovement

        let duration = timestamp - state.sessionStartTime
        guard duration >= 0.018 && duration <= allowedDuration else {
            return nil
        }

        guard state.maxFingerDisplacement <= allowedMovement else {
            return nil
        }

        // Only apply 2-finger spread-delta pinch rejection to 2-finger taps (never 3-finger taps!)
        if state.peakFingerCount == 2 && state.maxSpreadDeltaInSession > snapshot.sensitivity.maxTapMovement {
            return nil
        }

        let cursorTravel = hypot(
            currentCursor.x - state.sessionStartCursor.x,
            currentCursor.y - state.sessionStartCursor.y
        )
        let maxCursorTravel = Self.maxTapCursorTravel(for: snapshot, isThreeFinger: isThreeFingerCandidate)
        guard cursorTravel <= maxCursorTravel else { return nil }

        if state.peakFingerCount >= 3 && state.threeFingerFrames >= 2 {
            guard snapshot.threeFingerTapMiddleClick else { return nil }
            return .tapMiddleClick
        }

        // 1-finger and 2-finger taps remain locked out across the full 700ms post-physical-double-click window
        guard !isDoubleClickBounceLocked else { return nil }

        switch state.peakFingerCount {
        case 1:
            guard snapshot.singleFingerTapClickEnabled else { return nil }
            if snapshot.singleFingerSideClick {
                guard state.anchorCentroid.y >= Self.sideClickMinValidY else { return nil }
                return state.anchorCentroid.x < snapshot.sideClickRightThresholdX ? .sideClickLeft : .sideClickRight
            }
            return .tapLeftClick

        case 2:
            let totalFrames = max(state.totalSessionFrames, 1)
            let isFollowUpAfter1FTap = (timestamp - state.lastSingleFingerTapTime) < 0.38

            if state.twoFingerFrames <= 2 && totalFrames >= 5 {
                if isFollowUpAfter1FTap && snapshot.singleFingerTapClickEnabled {
                    if snapshot.singleFingerSideClick {
                        guard state.anchorCentroid.y >= Self.sideClickMinValidY else { return nil }
                        return state.anchorCentroid.x < snapshot.sideClickRightThresholdX ? .sideClickLeft : .sideClickRight
                    }
                    return .tapLeftClick
                }
                return nil
            }

            if isFollowUpAfter1FTap {
                guard state.twoFingerFrames == totalFrames && state.minSecondFingerSize >= 0.45 else {
                    return nil
                }
            }

            guard snapshot.twoFingerTapRightClick,
                  state.twoFingerFrames >= 3,
                  let first2F = state.firstTwoFingerTime,
                  let last2F = state.lastTwoFingerTime,
                  (first2F - state.sessionStartTime) <= 0.040,
                  (timestamp - last2F) <= 0.045,
                  Double(state.twoFingerFrames) >= Double(totalFrames) * 0.65
            else {
                return nil
            }
            return .tapRightClick

        default:
            return nil
        }
    }

    private nonisolated func evaluateTwoFingerGestures(
        state: inout RecognizerState,
        contacts: [TouchPointSnapshot],
        snapshot: SettingsSnapshot,
        timestamp: Double
    ) -> RecognizedGesture? {
        guard contacts.count == 2 else { return nil }
        let c0 = contacts[0]
        let c1 = contacts[1]

        let curCentroid = centroid(of: contacts)
        let curSpread = spread(of: contacts, around: curCentroid)
        let spreadDelta = curSpread - state.anchorSpread

        // Track frame-by-frame bilateral opposing pinch consistency
        let stepSpreadDelta = curSpread - state.lastTwoFingerSpread
        state.lastTwoFingerSpread = curSpread
        if let p0 = state.previousFramePositions[c0.id],
           let p1 = state.previousFramePositions[c1.id] {
            let s0x = c0.x - p0.x
            let s0y = c0.y - p0.y
            let s1x = c1.x - p1.x
            let s1y = c1.y - p1.y
            let stepDot = s0x * s1x + s0y * s1y
            let currentSign = stepSpreadDelta > 0.002 ? 1 : (stepSpreadDelta < -0.002 ? -1 : 0)

            if currentSign != 0 && stepDot < 0 {
                if currentSign == state.pinchDirectionSign {
                    state.consecutivePinchFrames += 1
                } else {
                    state.pinchDirectionSign = currentSign
                    state.consecutivePinchFrames = 1
                }
            } else if abs(stepSpreadDelta) > 0.003 && stepDot > 0.0005 {
                // Parallel motion resets pinch frame streak
                state.consecutivePinchFrames = 0
            }
        }

        if let a0 = state.anchorPositions[c0.id],
           let a1 = state.anchorPositions[c1.id] {
            let v0x = c0.x - a0.x
            let v0y = c0.y - a0.y
            let v1x = c1.x - a1.x
            let v1y = c1.y - a1.y

            let len0 = hypot(v0x, v0y)
            let len1 = hypot(v1x, v1y)
            let dot = v0x * v1x + v0y * v1y

            // 1. Strict Bilateral Opposing-Motion 2-Finger Pinch:
            // Requires >= 4 consecutive opposing pinch frames, both fingers moving >= minPerFinger,
            // strong opposing angle (cosAngle <= -0.42), and stationary mouse cursor.
            let minPerFinger = snapshot.sensitivity.minPinchPerFingerTravel
            if snapshot.twoFingerPinchZoom,
               state.consecutivePinchFrames >= 4,
               len0 >= minPerFinger,
               len1 >= minPerFinger,
               abs(spreadDelta) >= snapshot.sensitivity.twoFingerPinchThreshold {
                let cosAngle = dot / (len0 * len1)
                let centroidShift = hypot(
                    curCentroid.x - state.anchorCentroid.x,
                    curCentroid.y - state.anchorCentroid.y
                )
                if cosAngle <= -0.42 && centroidShift < abs(spreadDelta) * 0.70 {
                    let curCursor = cursorLocationProvider()
                    let cursorMove = hypot(
                        curCursor.x - state.anchorCursor.x,
                        curCursor.y - state.anchorCursor.y
                    )
                    guard cursorMove <= 12.0 else {
                        // User is physically moving the mouse across the desk, not pinching
                        setAnchor(&state, contacts: contacts, timestamp: timestamp, cursor: curCursor)
                        return nil
                    }

                    let gesture: RecognizedGesture = (spreadDelta > 0) ? .pinch2FZoomIn : .pinch2FZoomOut
                    setAnchor(&state, contacts: contacts, timestamp: timestamp, cursor: curCursor)
                    state.didTriggerSteppedPinch = true
                    state.cooldownUntil = timestamp + 0.18
                    state.tapSuppressUntil = max(state.tapSuppressUntil, timestamp + Self.postGestureTapLockoutSeconds)
                    return gesture
                }
            }

            // 2. 2-Finger Horizontal Swipe (both fingers moving together horizontally)
            if !state.didTriggerSteppedPinch,
               snapshot.twoFingerSwipeNavigation,
               v0x * v1x > 0 {
                let dx = curCentroid.x - state.anchorCentroid.x
                let dy = curCentroid.y - state.anchorCentroid.y
                if abs(dx) >= snapshot.sensitivity.twoFingerSwipeThreshold && abs(dx) > abs(dy) * 1.45 {
                    state.gestureConsumed = true
                    state.cooldownUntil = timestamp + 0.32
                    state.tapSuppressUntil = max(state.tapSuppressUntil, timestamp + Self.postGestureTapLockoutSeconds)
                    if snapshot.naturalSwipeDirection {
                        return dx > 0 ? .swipe2FBack : .swipe2FForward
                    } else {
                        return dx < 0 ? .swipe2FBack : .swipe2FForward
                    }
                }
            }
        }

        return nil
    }

    private nonisolated func evaluateThreeFingerGestures(
        state: inout RecognizerState,
        contacts: [TouchPointSnapshot],
        snapshot: SettingsSnapshot,
        timestamp: Double
    ) -> RecognizedGesture? {
        guard contacts.count == 3 else { return nil }
        let curCentroid = centroid(of: contacts)
        let curSpread = spread(of: contacts, around: curCentroid)

        let dx = curCentroid.x - state.anchorCentroid.x
        let dy = curCentroid.y - state.anchorCentroid.y
        let radiusDelta = curSpread - state.anchorSpread

        let horizThreshold = snapshot.sensitivity.threeFingerHorizontalSwipeThreshold
        let vertThreshold = snapshot.sensitivity.threeFingerVerticalSwipeThreshold
        let pinchThreshold = snapshot.sensitivity.threeFingerPinchThreshold

        if snapshot.threeFingerSwipeSpaces,
           abs(dx) >= horizThreshold,
           abs(dx) > abs(dy) * 1.35,
           abs(dx) > abs(radiusDelta) * 1.4 {
            state.gestureConsumed = true
            state.cooldownUntil = timestamp + 0.36
            state.tapSuppressUntil = max(state.tapSuppressUntil, timestamp + Self.postGestureTapLockoutSeconds)
            if snapshot.naturalSwipeDirection {
                return dx < 0 ? .swipe3FSpaceRight : .swipe3FSpaceLeft
            } else {
                return dx < 0 ? .swipe3FSpaceLeft : .swipe3FSpaceRight
            }
        }

        if abs(dy) >= vertThreshold,
           abs(dy) > abs(dx) * 1.35,
           abs(dy) > abs(radiusDelta) * 1.3 {
            if dy > 0 && snapshot.threeFingerSwipeUpMissionControl {
                state.gestureConsumed = true
                state.cooldownUntil = timestamp + 0.38
                state.tapSuppressUntil = max(state.tapSuppressUntil, timestamp + Self.postGestureTapLockoutSeconds)
                return .swipe3FMissionControl
            } else if dy < 0 && snapshot.threeFingerSwipeDownAppExpose {
                state.gestureConsumed = true
                state.cooldownUntil = timestamp + 0.38
                state.tapSuppressUntil = max(state.tapSuppressUntil, timestamp + Self.postGestureTapLockoutSeconds)
                return .swipe3FAppExpose
            }
        }

        if snapshot.threeFingerPinchDesktopApps,
           hypot(dx, dy) < 0.14,
           abs(radiusDelta) >= pinchThreshold {
            state.gestureConsumed = true
            state.cooldownUntil = timestamp + 0.45
            state.tapSuppressUntil = max(state.tapSuppressUntil, timestamp + Self.postGestureTapLockoutSeconds)
            return radiusDelta < 0 ? .pinch3FLaunchpad : .pinch3FShowDesktop
        }

        return nil
    }

    private nonisolated func centroid(of contacts: [TouchPointSnapshot]) -> (x: Float, y: Float) {
        guard !contacts.isEmpty else { return (0, 0) }
        var sumX: Float = 0
        var sumY: Float = 0
        for c in contacts {
            sumX += c.x
            sumY += c.y
        }
        let n = Float(contacts.count)
        return (sumX / n, sumY / n)
    }

    private nonisolated func spread(
        of contacts: [TouchPointSnapshot],
        around center: (x: Float, y: Float)
    ) -> Float {
        if contacts.count == 2 {
            return hypot(contacts[0].x - contacts[1].x, contacts[0].y - contacts[1].y)
        }
        guard !contacts.isEmpty else { return 0 }
        var total: Float = 0
        for c in contacts {
            total += hypot(c.x - center.x, c.y - center.y)
        }
        return total / Float(contacts.count)
    }

    private nonisolated func recordRecognizedGesture(_ gesture: RecognizedGesture, deviceName: String) {
        let entry = GestureLogEntry(gesture: gesture, deviceName: deviceName, date: Date())
        let shouldSchedule = stateLock.withLock { state -> Bool in
            state.pendingGestureLogs.append(entry)
            if state.pendingGestureLogs.count > Self.maxHistoryEntries {
                state.pendingGestureLogs.removeFirst(state.pendingGestureLogs.count - Self.maxHistoryEntries)
            }
            guard !state.isUIFlushScheduled else { return false }
            state.isUIFlushScheduled = true
            return true
        }
        if shouldSchedule {
            scheduleCoalescedUIFlush()
        }
    }

    private nonisolated func scheduleCoalescedUIFlush() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let (touches, deviceName, logs) = self.stateLock.withLock {
                state -> ([TouchPointSnapshot]?, String?, [GestureLogEntry]) in
                let t = state.pendingTouchesForUI
                let d = state.pendingDeviceNameForUI
                let l = state.pendingGestureLogs
                state.pendingTouchesForUI = nil
                state.pendingDeviceNameForUI = nil
                state.pendingGestureLogs.removeAll(keepingCapacity: true)
                state.isUIFlushScheduled = false
                return (t, d, l)
            }

            if let touches {
                self.liveTouches = touches
            }
            if let deviceName {
                self.activeDeviceName = deviceName
            }
            if !logs.isEmpty {
                for entry in logs {
                    self.lastRecognizedGesture = entry
                    self.recentGestures.insert(entry, at: 0)
                }
                if self.recentGestures.count > Self.maxHistoryEntries {
                    self.recentGestures.removeLast(self.recentGestures.count - Self.maxHistoryEntries)
                }
            }
        }
    }
}
