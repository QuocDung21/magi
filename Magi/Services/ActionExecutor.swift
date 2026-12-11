import AppKit
import CoreFoundation
import CoreGraphics
import Darwin
import Foundation

protocol GestureActionPerforming: Sendable {
    func perform(_ gesture: RecognizedGesture)
    func perform(_ gesture: RecognizedGesture, action: GestureAction?)
}

extension GestureActionPerforming {
    func perform(_ gesture: RecognizedGesture, action: GestureAction?) {
        perform(gesture)
    }
}

final class ActionExecutor: GestureActionPerforming, @unchecked Sendable {
    static let synthesizedEventTag: Int64 = 0x4D41_4749 // "MAGI"

    private typealias FnCoreDockSendNotification = @convention(c) (CFString, UnsafeMutableRawPointer?) -> OSStatus

    private let executionQueue = DispatchQueue(label: "com.sasuke.Magi.ActionExecutor", qos: .userInteractive)
    private var fnCoreDockSendNotification: FnCoreDockSendNotification?
    private var appServicesHandle: UnsafeMutableRawPointer?

    // Multi-click state (supports double/triple tap-to-click)
    private var lastClickWallTime: TimeInterval = -10
    private var lastClickLocation: CGPoint = .zero
    private var lastClickButton: CGMouseButton = .left
    private var currentClickState: Int64 = 1

    init() {
        let path = "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
        if let handle = dlopen(path, RTLD_LAZY) {
            appServicesHandle = handle
            if let sym = dlsym(handle, "CoreDockSendNotification") {
                fnCoreDockSendNotification = unsafeBitCast(sym, to: FnCoreDockSendNotification.self)
            }
        }
    }

    deinit {
        if let appServicesHandle {
            dlclose(appServicesHandle)
        }
    }

    func perform(_ gesture: RecognizedGesture) {
        perform(gesture, action: nil)
    }

    func perform(_ gesture: RecognizedGesture, action: GestureAction?) {
        executionQueue.async { [weak self] in
            self?.executeNow(gesture, action: action)
        }
    }

    private func executeNow(_ gesture: RecognizedGesture, action: GestureAction?) {
        switch gesture {
        case .clickThreeFingerMiddle, .clickCenterMiddle:
            // Handled inline in EventTapManager by remapping physical down/drag/up events
            return
        case .twoFingerLeftDragStart:
            postLeftButtonState(down: true)
            return
        case .twoFingerLeftDragEnd:
            postLeftButtonState(down: false)
            return
        default:
            break
        }

        let effectiveAction = action ?? gesture.defaultAction
        guard let effectiveAction else { return }

        switch effectiveAction {
        case .disabled:
            return
        case .shortcut(let shortcut):
            postKeyCombo(keyCode: shortcut.keyCode, modifiers: shortcut.cgEventFlags)
        case .builtIn(let builtIn):
            executeBuiltIn(builtIn, sourceGesture: gesture)
        }
    }

    private func executeBuiltIn(_ action: BuiltInGestureAction, sourceGesture: RecognizedGesture) {
        switch action {
        case .leftClick:
            postMouseClick(button: .left, downType: .leftMouseDown, upType: .leftMouseUp)

        case .rightClick:
            postMouseClick(button: .right, downType: .rightMouseDown, upType: .rightMouseUp)

        case .middleClick:
            postMouseClick(button: .center, downType: .otherMouseDown, upType: .otherMouseUp)

        case .navigateBack:
            // Command + [ (virtual key 33)
            postKeyCombo(keyCode: 33, modifiers: .maskCommand)

        case .navigateForward:
            // Command + ] (virtual key 30)
            postKeyCombo(keyCode: 30, modifiers: .maskCommand)

        case .spaceLeft:
            // Control + Left Arrow (virtual key 123), or custom symbolic hotkey 79
            postSymbolicHotkeyOrFallback(hotkeyID: "79", fallbackKeyCode: 123, fallbackModifiers: .maskControl)

        case .spaceRight:
            // Control + Right Arrow (virtual key 124), or custom symbolic hotkey 81
            postSymbolicHotkeyOrFallback(hotkeyID: "81", fallbackKeyCode: 124, fallbackModifiers: .maskControl)

        case .missionControl:
            if !sendDockNotification("com.apple.expose.awake") {
                openSystemApp("/System/Applications/Mission Control.app")
            }

        case .appExpose:
            if !sendDockNotification("com.apple.expose.front.awake") {
                // Control + Down Arrow fallback
                postSymbolicHotkeyOrFallback(hotkeyID: "33", fallbackKeyCode: 125, fallbackModifiers: .maskControl)
            }

        case .zoomIn:
            if sourceGesture == .pinch2FZoomIn {
                guard !Self.isAnyMouseButtonPhysicallyPressed() else { return }
            }
            // Command + = (virtual key 24)
            postKeyCombo(keyCode: 24, modifiers: .maskCommand)

        case .zoomOut:
            if sourceGesture == .pinch2FZoomOut {
                guard !Self.isAnyMouseButtonPhysicallyPressed() else { return }
            }
            // Command + - (virtual key 27)
            postKeyCombo(keyCode: 27, modifiers: .maskCommand)

        case .launchpad:
            if !sendDockNotification("com.apple.launchpad.toggle") {
                if FileManager.default.fileExists(atPath: "/System/Applications/Apps.app") {
                    openSystemApp("/System/Applications/Apps.app")
                } else {
                    openSystemApp("/System/Applications/Launchpad.app")
                }
            }

        case .showDesktop:
            if !sendDockNotification("com.apple.showdesktop.awake") {
                // F11 fallback (virtual key 103)
                postSymbolicHotkeyOrFallback(hotkeyID: "36", fallbackKeyCode: 103, fallbackModifiers: [])
            }
        }
    }

    private func postLeftButtonState(down: Bool) {
        let source = CGEventSource(stateID: .hidSystemState)
        let location = CGEvent(source: nil)?.location ?? .zero
        guard let event = CGEvent(
            mouseEventSource: source,
            mouseType: down ? .leftMouseDown : .leftMouseUp,
            mouseCursorPosition: location,
            mouseButton: .left
        ) else { return }
        event.setIntegerValueField(.mouseEventButtonNumber, value: 0)
        event.setIntegerValueField(.mouseEventClickState, value: 1)
        event.setIntegerValueField(.eventSourceUserData, value: Self.synthesizedEventTag)
        event.post(tap: .cghidEventTap)
    }

    private func sendDockNotification(_ name: String) -> Bool {
        guard let fnCoreDockSendNotification else { return false }
        let status = fnCoreDockSendNotification(name as CFString, nil)
        return status == noErr
    }

    private func openSystemApp(_ path: String) {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else { return }
        let config = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.openApplication(at: url, configuration: config, completionHandler: nil)
    }

    private func postMouseClick(button: CGMouseButton, downType: CGEventType, upType: CGEventType) {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return }
        let location = CGEvent(source: nil)?.location ?? .zero
        let now = ProcessInfo.processInfo.systemUptime
        let doubleClickWindow = NSEvent.doubleClickInterval

        if button == lastClickButton,
           (now - lastClickWallTime) <= doubleClickWindow,
           hypot(location.x - lastClickLocation.x, location.y - lastClickLocation.y) <= 8.0 {
            currentClickState = min(currentClickState + 1, 3)
        } else {
            currentClickState = 1
        }
        lastClickWallTime = now
        lastClickLocation = location
        lastClickButton = button

        guard let down = CGEvent(mouseEventSource: source, mouseType: downType, mouseCursorPosition: location, mouseButton: button),
              let up = CGEvent(mouseEventSource: source, mouseType: upType, mouseCursorPosition: location, mouseButton: button)
        else { return }

        down.setIntegerValueField(.mouseEventClickState, value: currentClickState)
        up.setIntegerValueField(.mouseEventClickState, value: currentClickState)
        if button == .center {
            down.setIntegerValueField(.mouseEventButtonNumber, value: 2)
            up.setIntegerValueField(.mouseEventButtonNumber, value: 2)
        }
        down.setIntegerValueField(.eventSourceUserData, value: Self.synthesizedEventTag)
        up.setIntegerValueField(.eventSourceUserData, value: Self.synthesizedEventTag)

        down.post(tap: .cghidEventTap)
        usleep(4_000)
        up.post(tap: .cghidEventTap)
    }

    private func postSymbolicHotkeyOrFallback(
        hotkeyID: String,
        fallbackKeyCode: CGKeyCode,
        fallbackModifiers: CGEventFlags
    ) {
        if let suite = UserDefaults(suiteName: "com.apple.symbolichotkeys"),
           let hotkeys = suite.dictionary(forKey: "AppleSymbolicHotKeys"),
           let entry = hotkeys[hotkeyID] as? [String: Any],
           let enabled = entry["enabled"] as? Bool,
           enabled,
           let value = entry["value"] as? [String: Any],
           let params = value["parameters"] as? [Int],
           params.count >= 3,
           params[1] >= 0,
           params[1] < 256 {
            let customKeyCode = CGKeyCode(params[1])
            let rawFlags = UInt64(bitPattern: Int64(params[2]))
            let relevantMask: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
            let customMods = CGEventFlags(rawValue: rawFlags).intersection(relevantMask)
            postKeyCombo(keyCode: customKeyCode, modifiers: customMods)
            return
        }

        postKeyCombo(keyCode: fallbackKeyCode, modifiers: fallbackModifiers)
    }

    private static func isAnyMouseButtonPhysicallyPressed() -> Bool {
        CGEventSource.buttonState(.combinedSessionState, button: .left) ||
        CGEventSource.buttonState(.combinedSessionState, button: .right) ||
        CGEventSource.buttonState(.combinedSessionState, button: .center)
    }

    private func postKeyCombo(keyCode: CGKeyCode, modifiers: CGEventFlags) {
        // Use .privateState so synthetic modifier flags (e.g. .maskCommand for Zoom)
        // never bleed into physical HID mouse clicks as Command+Click.
        guard let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else { return }

        // Preserve intrinsic flags (such as .maskSecondaryFn / .maskNumericPad for arrow keys)
        // while setting modifier keys on keyDown and releasing modifiers cleanly on keyUp.
        let standardModifiers: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
        var downFlags = down.flags.subtracting(standardModifiers)
        downFlags.formUnion(modifiers)
        down.flags = downFlags

        let upFlags = up.flags.subtracting(standardModifiers)
        up.flags = upFlags

        down.setIntegerValueField(.eventSourceUserData, value: Self.synthesizedEventTag)
        up.setIntegerValueField(.eventSourceUserData, value: Self.synthesizedEventTag)

        down.post(tap: .cgAnnotatedSessionEventTap)
        usleep(10_000)
        up.post(tap: .cgAnnotatedSessionEventTap)
    }
}
