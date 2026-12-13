import AppKit
import ApplicationServices
import CoreFoundation
import CoreGraphics
import Darwin
import Foundation

protocol GestureActionPerforming: Sendable {
    func perform(_ gesture: RecognizedGesture)
    func perform(_ gesture: RecognizedGesture, action: GestureAction?)
    func performAction(_ action: GestureAction)
}

extension GestureActionPerforming {
    func perform(_ gesture: RecognizedGesture, action: GestureAction?) {
        perform(gesture)
    }

    func performAction(_ action: GestureAction) {}
}

final class ActionExecutor: GestureActionPerforming, @unchecked Sendable {
    static let synthesizedEventTag: Int64 = 0x4D41_4749 // "MAGI"

    private typealias FnCoreDockSendNotification = @convention(c) (CFString, UnsafeMutableRawPointer?) -> OSStatus

    private let executionQueue = DispatchQueue(label: "com.sasuke.Magi.ActionExecutor", qos: .userInteractive)
    private let fullscreenDetector: @Sendable () -> Bool
    private var fnCoreDockSendNotification: FnCoreDockSendNotification?
    private var appServicesHandle: UnsafeMutableRawPointer?

    // Multi-click state (supports double/triple tap-to-click)
    private var lastClickWallTime: TimeInterval = -10
    private var lastClickLocation: CGPoint = .zero
    private var lastClickButton: CGMouseButton = .left
    private var currentClickState: Int64 = 1

    init(fullscreenDetector: @escaping @Sendable () -> Bool = ActionExecutor.detectFrontmostWindowFullscreen) {
        self.fullscreenDetector = fullscreenDetector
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

    func performAction(_ action: GestureAction) {
        executionQueue.async { [weak self] in
            self?.executeAction(action, sourceGesture: nil)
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
        executeAction(effectiveAction, sourceGesture: gesture)
    }

    private func executeAction(_ action: GestureAction, sourceGesture: RecognizedGesture?) {
        switch action {
        case .disabled:
            return
        case .shortcut(let shortcut):
            postKeyCombo(keyCode: shortcut.keyCode, modifiers: shortcut.cgEventFlags)
        case .openApp(let bundlePath, _):
            openSystemApp(bundlePath)
        case .openURL(let rawURL):
            openExternalURL(rawURL)
        case .builtIn(let builtIn):
            executeBuiltIn(builtIn, sourceGesture: sourceGesture)
        }
    }

    static func resolveSmartAction(
        _ action: BuiltInGestureAction,
        isFrontmostFullscreen: Bool
    ) -> BuiltInGestureAction {
        switch action {
        case .smartSpaceLeft:
            return isFrontmostFullscreen ? .spaceLeft : .switchAppPrevious
        case .smartSpaceRight:
            return isFrontmostFullscreen ? .spaceRight : .switchAppNext
        default:
            return action
        }
    }

    private func executeBuiltIn(_ action: BuiltInGestureAction, sourceGesture: RecognizedGesture?) {
        let resolvedAction: BuiltInGestureAction
        switch action {
        case .smartSpaceLeft, .smartSpaceRight:
            resolvedAction = Self.resolveSmartAction(action, isFrontmostFullscreen: fullscreenDetector())
        default:
            resolvedAction = action
        }

        switch resolvedAction {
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

        case .smartSpaceLeft, .smartSpaceRight:
            // Already resolved above
            break

        case .switchAppPrevious:
            postAppSwitch(reverse: true)

        case .switchAppNext:
            postAppSwitch(reverse: false)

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

    private func openExternalURL(_ rawURL: String) {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else { return }
        NSWorkspace.shared.open(url)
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

    static func detectFrontmostWindowFullscreen() -> Bool {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else {
            return false
        }
        let appElement = AXUIElementCreateApplication(pid)

        var windowRef: CFTypeRef?
        var status = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &windowRef)
        if status != .success || windowRef == nil {
            status = AXUIElementCopyAttributeValue(appElement, kAXMainWindowAttribute as CFString, &windowRef)
        }
        guard status == .success, let rawWindow = windowRef, CFGetTypeID(rawWindow) == AXUIElementGetTypeID() else {
            return false
        }

        let windowElement = unsafeDowncast(rawWindow as AnyObject, to: AXUIElement.self)
        var fullScreenRef: CFTypeRef?
        let fsStatus = AXUIElementCopyAttributeValue(windowElement, "AXFullScreen" as CFString, &fullScreenRef)
        if fsStatus == .success, let boolNumber = fullScreenRef as? NSNumber {
            return boolNumber.boolValue
        }
        return false
    }

    private func postAppSwitch(reverse: Bool) {
        Task { @MainActor in
            AppSwitcherHUDController.shared.step(reverse: reverse)
        }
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
