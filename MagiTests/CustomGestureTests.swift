import CoreGraphics
import Foundation
import XCTest

@MainActor
final class CustomGestureTests: XCTestCase {
    private func makeDefaults() -> (UserDefaults, String) {
        let suiteName = "com.sasuke.MagiTests.CustomGestures.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (defaults, suiteName)
    }

    private func lShapePath() -> [NormalizedTouchPoint] {
        // Down then right (L shape)
        var pts: [NormalizedTouchPoint] = []
        for i in 0...10 {
            pts.append(NormalizedTouchPoint(x: 0.30, y: 0.80 - Double(i) * 0.05))
        }
        for i in 1...10 {
            pts.append(NormalizedTouchPoint(x: 0.30 + Double(i) * 0.04, y: 0.30))
        }
        return pts
    }

    private func invertedLPath() -> [NormalizedTouchPoint] {
        // Right then down (7 shape — distinct from L)
        var pts: [NormalizedTouchPoint] = []
        for i in 0...10 {
            pts.append(NormalizedTouchPoint(x: 0.30 + Double(i) * 0.04, y: 0.80))
        }
        for i in 1...10 {
            pts.append(NormalizedTouchPoint(x: 0.70, y: 0.80 - Double(i) * 0.05))
        }
        return pts
    }

    func testMatcherRecognizesShapePreservesOrientationAndIsolatesFingerCount() throws {
        let template = try XCTUnwrap(CustomGestureMatcher.makeTemplate(from: lShapePath()))
        XCTAssertEqual(template.count, CustomGestureMatcher.resampleCount)

        let lGesture = CustomGesture(
            name: "L-Shape",
            fingerCount: 2,
            templatePoints: template,
            action: .openURL("https://apple.com")
        )

        // Same shape & finger count -> strong match
        let hit = CustomGestureMatcher.bestMatch(
            rawPoints: lShapePath(),
            fingerCount: 2,
            candidates: [lGesture]
        )
        XCTAssertEqual(hit?.gesture.id, lGesture.id)
        XCTAssertGreaterThan(hit?.score ?? 0, 0.90)

        // Different finger count -> must NOT match
        let wrongFingers = CustomGestureMatcher.bestMatch(
            rawPoints: lShapePath(),
            fingerCount: 3,
            candidates: [lGesture]
        )
        XCTAssertNil(wrongFingers)

        // Distinct orientation (7-shape vs L-shape) -> must NOT match
        let wrongShape = CustomGestureMatcher.bestMatch(
            rawPoints: invertedLPath(),
            fingerCount: 2,
            candidates: [lGesture]
        )
        XCTAssertNil(wrongShape)

        // Duplicate warning detects nearly identical template
        let dup = CustomGestureMatcher.closestDuplicate(
            template: template,
            fingerCount: 2,
            existing: [lGesture]
        )
        XCTAssertEqual(dup?.gesture.id, lGesture.id)
    }

    func testCustomGesturePersistenceAndCRUDInSettings() throws {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = GestureSettings(defaults: defaults)
        let template = try XCTUnwrap(CustomGestureMatcher.makeTemplate(from: lShapePath()))
        let gesture = CustomGesture(
            name: "Open Notes",
            fingerCount: 2,
            templatePoints: template,
            action: .openApp(bundlePath: "/System/Applications/Notes.app", displayName: "Notes")
        )

        settings.addCustomGesture(gesture)
        XCTAssertEqual(settings.customGestures.count, 1)
        XCTAssertEqual(settings.currentSnapshot().customGestures.count, 1)

        let reloaded = GestureSettings(defaults: defaults)
        XCTAssertEqual(reloaded.customGestures.first?.name, "Open Notes")
        XCTAssertEqual(reloaded.customGestures.first?.action, .openApp(bundlePath: "/System/Applications/Notes.app", displayName: "Notes"))

        reloaded.toggleCustomGesture(id: gesture.id, isEnabled: false)
        XCTAssertFalse(reloaded.customGestures[0].isEnabled)

        reloaded.setCustomGestureAction(.openURL("https://example.com"), for: gesture.id)
        XCTAssertEqual(reloaded.customGestures[0].action, .openURL("https://example.com"))

        reloaded.deleteCustomGesture(id: gesture.id)
        XCTAssertTrue(reloaded.customGestures.isEmpty)
    }

    func testEngineRecordingModeIsolatesFromBuiltInGesturesAndMatchesAtRuntime() throws {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = GestureSettings(defaults: defaults)
        // Disable built-in 2F swipe so our 2F L-shape isn't consumed early
        settings.twoFingerSwipeNavigation = false
        settings.twoFingerPinchZoom = false

        let executor = CustomActionRecordingExecutor()
        let engine = GestureEngine(settings: settings, actionExecutor: executor)

        // 1. Recording mode captures path without firing any built-in gesture
        var recordedFingers = 0
        var recordedPoints: [NormalizedTouchPoint] = []
        engine.startCustomGestureRecording(
            onLivePath: { _, _ in },
            onCompleted: { fingers, points in
                recordedFingers = fingers
                recordedPoints = points
            }
        )

        var time: Double = 5.0
        let dt = 1.0 / 120.0
        for pt in lShapePath() {
            let contacts = [
                TouchStreamFixture.touch(id: 1, x: Float(pt.x - 0.08), y: Float(pt.y), size: 0.75),
                TouchStreamFixture.touch(id: 2, x: Float(pt.x + 0.08), y: Float(pt.y), size: 0.75)
            ]
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: contacts, timestamp: time)
            time += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: time)
        engine.stopCustomGestureRecording()

        XCTAssertEqual(recordedFingers, 2)
        XCTAssertGreaterThanOrEqual(recordedPoints.count, CustomGestureMatcher.minRawPointCount)
        XCTAssertTrue(executor.builtInGestures.isEmpty)
        XCTAssertTrue(executor.customActions.isEmpty)

        // 2. Save recorded gesture & verify runtime execution
        let template = try XCTUnwrap(CustomGestureMatcher.makeTemplate(from: recordedPoints))
        let saved = CustomGesture(
            name: "L Open URL",
            fingerCount: recordedFingers,
            templatePoints: template,
            action: .openURL("https://apple.com")
        )
        settings.addCustomGesture(saved)

        time += 1.0
        for pt in lShapePath() {
            let contacts = [
                TouchStreamFixture.touch(id: 1, x: Float(pt.x - 0.08), y: Float(pt.y), size: 0.75),
                TouchStreamFixture.touch(id: 2, x: Float(pt.x + 0.08), y: Float(pt.y), size: 0.75)
            ]
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: contacts, timestamp: time)
            time += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: time)

        XCTAssertEqual(executor.customActions, [.openURL("https://apple.com")])
    }
}

private final class CustomActionRecordingExecutor: GestureActionPerforming, @unchecked Sendable {
    private let lock = NSLock()
    private var _builtIn: [RecognizedGesture] = []
    private var _custom: [GestureAction] = []

    var builtInGestures: [RecognizedGesture] {
        lock.lock(); defer { lock.unlock() }
        return _builtIn
    }

    var customActions: [GestureAction] {
        lock.lock(); defer { lock.unlock() }
        return _custom
    }

    func perform(_ gesture: RecognizedGesture) {
        perform(gesture, action: nil)
    }

    func perform(_ gesture: RecognizedGesture, action: GestureAction?) {
        lock.lock()
        _builtIn.append(gesture)
        lock.unlock()
    }

    func performAction(_ action: GestureAction) {
        lock.lock()
        _custom.append(action)
        lock.unlock()
    }
}
