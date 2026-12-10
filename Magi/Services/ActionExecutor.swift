import AppKit
import CoreFoundation
import CoreGraphics
import Darwin
import Foundation

protocol GestureActionPerforming: Sendable {
    func perform(_ gesture: RecognizedGesture)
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
        executionQueue.async { [weak self] in
            self?.executeNow(gesture)
        }
    }

    private func executeNow(_ gesture: RecognizedGesture) {
        switch gesture {
        case .tapLeftClick:
            postMouseClick(button: .left, downType: .leftMouseDown, upType: .leftMouseUp)

        case .tapRightClick:
            postMouseClick(button: .right, downType: .rightMouseDown, upType: .rightMouseUp)

        case .tapMiddleClick:
            postMouseClick(button: .center, downType: .otherMouseDown, upType: .otherMouseUp)

        case .clickThreeFingerMiddle, .clickCenterMiddle:
            // Handled inline in EventTapManager by remapping physical down/drag/up events
            break

        case .swipe2FBack:
            // Command + [ (virtual key 33)
            postKeyCombo(keyCode: 33, modifiers: .maskCommand)

        case .swipe2FForward:
            // Command + ] (virtual key 30)
            postKeyCombo(keyCode: 30, modifiers: .maskCommand)

        case .swipe3FSpaceLeft:
            // Control + Left Arrow (virtual key 123), or custom symbolic hotkey 79
            postSymbolicHotkeyOrFallback(hotkeyID: "79", fallbackKeyCode: 123, fallbackModifiers: .maskControl)

        case .swipe3FSpaceRight:
            // Control + Right Arrow (virtual key 124), or custom symbolic hotkey 81
            postSymbolicHotkeyOrFallback(hotkeyID: "81", fallbackKeyCode: 124, fallbackModifiers: .maskControl)

        case .swipe3FMissionControl:
            if !sendDockNotification("com.apple.expose.awake") {
                openSystemApp("/System/Applications/Mission Control.app")
            }

        case .swipe3FAppExpose:
            if !sendDockNotification("com.apple.expose.front.awake") {
                // Control + Down Arrow fallback
                postSymbolicHotkeyOrFallback(hotkeyID: "33", fallbackKeyCode: 125, fallbackModifiers: .maskControl)
            }

        case .pinch2FZoomIn:
            guard !Self.isAnyMouseButtonPhysicallyPressed() else { return }
            // Command + = (virtual key 24)
            postKeyCombo(keyCode: 24, modifiers: .maskCommand)

        case .pinch2FZoomOut:
            guard !Self.isAnyMouseButtonPhysicallyPressed() else { return }
            // Command + - (virtual key 27)
            postKeyCombo(keyCode: 27, modifiers: .maskCommand)

        case .pinch3FLaunchpad:
            if !sendDockNotification("com.apple.launchpad.toggle") {
                if FileManager.default.fileExists(atPath: "/System/Applications/Apps.app") {
                    openSystemApp("/System/Applications/Apps.app")
                } else {
                    openSystemApp("/System/Applications/Launchpad.app")
                }
            }

        case .pinch3FShowDesktop:
            if !sendDockNotification("com.apple.showdesktop.awake") {
                // F11 fallback (virtual key 103)
                postSymbolicHotkeyOrFallback(hotkeyID: "36", fallbackKeyCode: 103, fallbackModifiers: [])
            }
        }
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
        usleep(10_000)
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
