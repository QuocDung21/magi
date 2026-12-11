import CoreGraphics
import Foundation
import XCTest

@MainActor
final class GestureActionMappingTests: XCTestCase {
    private func makeDefaults() -> (UserDefaults, String) {
        let suiteName = "com.sasuke.MagiTests.ActionMapping.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (defaults, suiteName)
    }

    func testCustomShortcutDisplayFormatting() {
        let cmdW = CustomShortcut(keyCode: 13, modifiers: CGEventFlags.maskCommand.rawValue)
        XCTAssertEqual(cmdW.displayString, "⌘W")

        let ctrlShiftTab = CustomShortcut(
            keyCode: 48,
            modifiers: (CGEventFlags.maskControl.rawValue | CGEventFlags.maskShift.rawValue)
        )
        XCTAssertEqual(ctrlShiftTab.displayString, "⌃⇧⇥")

        let f11 = CustomShortcut(keyCode: 103, modifiers: 0)
        XCTAssertEqual(f11.displayString, "F11")
    }

    func testActionOverridesPersistReloadAndReset() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = GestureSettings(defaults: defaults)
        XCTAssertFalse(settings.hasAnyCustomAction)
        XCTAssertEqual(settings.action(for: .swipe2FBack), .builtIn(.navigateBack))

        let cmdW = CustomShortcut(keyCode: 13, modifiers: CGEventFlags.maskCommand.rawValue)
        settings.setAction(.shortcut(cmdW), for: .swipe2FBack)
        settings.setAction(.builtIn(.missionControl), for: .tapMiddleClick)

        XCTAssertTrue(settings.hasAnyCustomAction)
        XCTAssertTrue(settings.isActionCustomized(for: .swipe2FBack))
        XCTAssertEqual(settings.action(for: .swipe2FBack), .shortcut(cmdW))
        XCTAssertEqual(settings.currentSnapshot().actionOverrides[.swipe2FBack], .shortcut(cmdW))

        // Reload from same UserDefaults suite
        let reloaded = GestureSettings(defaults: defaults)
        XCTAssertEqual(reloaded.action(for: .swipe2FBack), .shortcut(cmdW))
        XCTAssertEqual(reloaded.action(for: .tapMiddleClick), .builtIn(.missionControl))

        // Setting back to default removes override
        reloaded.setAction(.builtIn(.navigateBack), for: .swipe2FBack)
        XCTAssertFalse(reloaded.isActionCustomized(for: .swipe2FBack))
        XCTAssertTrue(reloaded.hasAnyCustomAction)

        // Restore recommended defaults clears all custom mappings
        reloaded.restoreRecommendedDefaults()
        XCTAssertFalse(reloaded.hasAnyCustomAction)
        XCTAssertEqual(reloaded.action(for: .tapMiddleClick), .builtIn(.middleClick))
    }

    func testGestureEngineForwardsMappedActionToExecutor() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = GestureSettings(defaults: defaults)
        let cmdT = CustomShortcut(keyCode: 17, modifiers: CGEventFlags.maskCommand.rawValue)
        settings.setAction(.shortcut(cmdT), for: .tapMiddleClick)

        let recorder = ActionRecordingExecutor()
        let engine = GestureEngine(settings: settings, actionExecutor: recorder)

        var time: Double = 10.0
        let dt = 1.0 / 120.0
        let threeContacts = [
            TouchStreamFixture.touch(id: 1, x: 0.30, y: 0.55, size: 0.75),
            TouchStreamFixture.touch(id: 2, x: 0.50, y: 0.55, size: 0.75),
            TouchStreamFixture.touch(id: 3, x: 0.70, y: 0.55, size: 0.75)
        ]

        for _ in 0..<6 {
            engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: threeContacts, timestamp: time)
            time += dt
        }
        engine.simulateTouchFrame(device: TouchStreamFixture.magicMouseDevice, touches: [], timestamp: time)

        XCTAssertEqual(recorder.recorded.count, 1)
        XCTAssertEqual(recorder.recorded.first?.0, .tapMiddleClick)
        XCTAssertEqual(recorder.recorded.first?.1, .shortcut(cmdT))
    }
}

private final class ActionRecordingExecutor: GestureActionPerforming, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [(RecognizedGesture, GestureAction?)] = []

    var recorded: [(RecognizedGesture, GestureAction?)] {
        lock.lock()
        defer { lock.unlock() }
        return items
    }

    func perform(_ gesture: RecognizedGesture) {
        perform(gesture, action: nil)
    }

    func perform(_ gesture: RecognizedGesture, action: GestureAction?) {
        lock.lock()
        items.append((gesture, action))
        lock.unlock()
    }
}
