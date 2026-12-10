# Copilot Instructions

## Repository overview

Magi is a menu-bar macOS app for adding tap, swipe, pinch, and middle-click gestures to a Magic Mouse. It is a Swift/SwiftUI Xcode project targeting macOS 15, with no package-manager dependencies.

- `Magi/MagiApp.swift` owns the app lifecycle and the single `AppState` that connects settings, the gesture engine, the menu-bar UI, and the settings window.
- `Magi/Models/GestureSettings.swift` is the persistent `@Published` settings model backed by `UserDefaults`; it also maintains a locked `SettingsSnapshot` for the recognizer's non-main-thread hot paths.
- `Magi/Services/MultitouchBridge.swift` dynamically loads Apple's private `MultitouchSupport.framework`, discovers HID touch devices, and forwards raw 120 Hz touch frames.
- `Magi/Services/GestureEngine.swift` filters devices and finger contacts, tracks gesture sessions, and decides which `RecognizedGesture` to emit.
- `Magi/Services/EventTapManager.swift` installs the global CGEvent tap for physical mouse clicks and native Smart Zoom suppression.
- `Magi/Services/ActionExecutor.swift` converts recognized gestures into synthetic mouse/key events and macOS Dock/system notifications.
- `Magi/Views/` contains the menu-bar popover, settings window, and live touch visualizer.
- `MagiTests/` uses XCTest with synthetic touch streams and a `MockActionExecutor`; it also contains memory, RAM, and performance benchmarks.

## Build, test, and lint

Run commands from the repository root.

```sh
# Build Debug
xcodebuild build -project Magi.xcodeproj -scheme Magi -configuration Debug

# Run the complete test suite
xcodebuild test -project Magi.xcodeproj -scheme Magi -configuration Debug -destination 'platform=macOS'

# Run one test class
xcodebuild test -project Magi.xcodeproj -scheme Magi -configuration Debug \
  -destination 'platform=macOS' \
  -only-testing:MagiTests/ThreeFingerMiddleClickTests

# Run one test method
xcodebuild test -project Magi.xcodeproj -scheme Magi -configuration Debug \
  -destination 'platform=macOS' \
  -only-testing:MagiTests/ThreeFingerMiddleClickTests/testRealisticStaggeredThreeFingerTapWithLightRingFingerFiresMiddleClick
```

The shared scheme is `Magi`. There is no separate lint configuration or lint script in the repository.

## Architecture and thread boundaries

The runtime pipeline is:

`MultitouchBridge -> GestureEngine -> RecognizedGesture -> ActionExecutor`

`EventTapManager` is a parallel input path for physical mouse down/up/drag events. It remaps eligible physical clicks to middle-button events and can suppress native Smart Zoom.

Keep data crossing between UI callbacks and recognizer hot paths consistent:

- `AppState`, `GestureEngine`, SwiftUI views, and settings UI changes should use `@MainActor`.
- `GestureEngine.processMultitouchFrame` is nonisolated and uses `OSAllocatedUnfairLock` for recognizer state. Read settings in that path through `GestureSettings.currentSnapshot()` rather than directly reading `@Published` properties.
- `GestureSettings` publishes UI state and mirrors it into `SettingsSnapshot`; when adding a setting, update both persistence/initialization and the snapshot used by gesture recognition.
- `MultitouchBridge` and `EventTapManager` deliberately use callback and sendability boundaries; preserve `@unchecked Sendable`/lock patterns unless replacing them with a safer actor design.

## Native macOS conventions

- Device eligibility is Magic Mouse by default. Trackpads are accepted only when `allowTrackpadForTesting` is enabled.
- Gesture recognition depends on normalized touch coordinates (`0...1`) and the `sensitivity` preset thresholds. Preserve the 120 Hz frame assumptions and finger-session state machines when changing recognizer behavior.
- Synthetic events created by Magi carry `ActionExecutor.synthesizedEventTag` (`0x4D414749`); `EventTapManager` ignores those events to prevent remapping or Smart Zoom recursion.
- `ActionExecutor` reads custom macOS symbolic hotkeys from `com.apple.symbolichotkeys` and has fallbacks for common key codes/system apps. Preserve the private-state CGEventSource used for synthetic key combos.
- Accessibility permission is required for event taps and synthetic system actions. UI code must continue to expose permission state instead of assuming it is granted.
- The app uses private macOS APIs for multitouch and Dock notifications; changes to `MTTouch`, framework symbols, or `MTDevice` ABI require preserving ABI checks and graceful fallbacks.
- UI strings and comments are predominantly Vietnamese; follow the existing locale when adding or adjusting user-facing gesture text.

## Tests

- Use `MockActionExecutor` instead of `ActionExecutor` in gesture tests to avoid posting real mouse and keyboard events.
- Use `TouchStreamFixture` for 120 Hz synthetic contact streams. Each test should use an isolated `UserDefaults` suite from `makeIsolatedSettings()` and clean it with `cleanupIsolatedDefaults(suiteName:)`.
- Test hooks on `GestureEngine` are in the `// MARK: - Test & Benchmark Hooks` section. Add recognizer behavior through the existing frame/physical-click hooks rather than depending on hardware.
- The suite includes memory and sustained-frame benchmarks. Keep `RecognizerState` dictionaries and history bounded, and avoid allocations on the 120 Hz hot path.
