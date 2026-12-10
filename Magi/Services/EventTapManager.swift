import AppKit
import ApplicationServices
import CoreFoundation
import CoreGraphics
import Foundation

private let cgEventTapCallback: CGEventTapCallBack = { proxy, type, event, userInfo in
    guard let userInfo else {
        return Unmanaged.passUnretained(event)
    }
    let manager = Unmanaged<EventTapManager>.fromOpaque(userInfo).takeUnretainedValue()
    return manager.handleEvent(proxy: proxy, type: type, event: event)
}

final class EventTapManager: @unchecked Sendable {
    private static let rawGestureEventType: UInt32 = 29       // NSEvent.EventType.gesture
    private static let rawSmartMagnifyEventType: UInt32 = 32  // NSEvent.EventType.smartMagnify

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isRemappingToMiddleButton: Bool = false

    var shouldRemapPhysicalClickToMiddle: (@Sendable () -> RecognizedGesture?)?
    var shouldSuppressNativeSmartZoom: (@Sendable () -> Bool)?
    var onPhysicalClickDetected: (@Sendable () -> Void)?
    var onPhysicalButtonStateChanged: (@Sendable (_ isPressed: Bool) -> Void)?
    var onPhysicalMiddleClickTriggered: (@Sendable (RecognizedGesture) -> Void)?

    var isTapActive: Bool {
        guard let eventTap else { return false }
        return CGEvent.tapIsEnabled(tap: eventTap)
    }

    deinit {
        stop()
    }

    static func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPermission() -> Bool {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        if !trusted,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        return trusted
    }

    @MainActor
    @discardableResult
    func start() -> Bool {
        if let eventTap {
            if !CGEvent.tapIsEnabled(tap: eventTap) {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return CGEvent.tapIsEnabled(tap: eventTap)
        }

        guard Self.isAccessibilityTrusted() else {
            return false
        }

        let maskTypes: [CGEventType] = [
            .leftMouseDown,
            .leftMouseUp,
            .leftMouseDragged,
            .rightMouseDown,
            .rightMouseUp,
            .rightMouseDragged
        ]
        var mouseMask: CGEventMask = 0
        for item in maskTypes {
            mouseMask |= (CGEventMask(1) << CGEventMask(item.rawValue))
        }

        var fullMask = mouseMask
        fullMask |= (CGEventMask(1) << CGEventMask(Self.rawGestureEventType))
        fullMask |= (CGEventMask(1) << CGEventMask(Self.rawSmartMagnifyEventType))

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        func tryCreateTap(location: CGEventTapLocation, mask: CGEventMask) -> CFMachPort? {
            CGEvent.tapCreate(
                tap: location,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: mask,
                callback: cgEventTapCallback,
                userInfo: selfPtr
            )
        }

        let tap = tryCreateTap(location: .cghidEventTap, mask: fullMask)
            ?? tryCreateTap(location: .cghidEventTap, mask: mouseMask)
            ?? tryCreateTap(location: .cgSessionEventTap, mask: fullMask)
            ?? tryCreateTap(location: .cgSessionEventTap, mask: mouseMask)

        guard let tap else { return false }
        eventTap = tap

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        isRemappingToMiddleButton = false
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            CFMachPortInvalidate(eventTap)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        runLoopSource = nil
        eventTap = nil
    }

    fileprivate func handleEvent(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            isRemappingToMiddleButton = false
            return Unmanaged.passUnretained(event)
        }

        // Ignore synthetic events posted by Magi itself
        if event.getIntegerValueField(.eventSourceUserData) == ActionExecutor.synthesizedEventTag {
            return Unmanaged.passUnretained(event)
        }

        // Suppress macOS built-in Magic Mouse 1-finger double-tap Smart Zoom when clicking/tapping twice
        if type.rawValue == Self.rawSmartMagnifyEventType {
            if shouldSuppressNativeSmartZoom?() == true {
                return nil
            }
            return Unmanaged.passUnretained(event)
        }
        if type.rawValue == Self.rawGestureEventType {
            if shouldSuppressNativeSmartZoom?() == true,
               NSEvent(cgEvent: event)?.type == .smartMagnify {
                return nil
            }
            return Unmanaged.passUnretained(event)
        }

        switch type {
        case .leftMouseDown, .rightMouseDown:
            onPhysicalClickDetected?()
            onPhysicalButtonStateChanged?(true)
            if let remappedGesture = shouldRemapPhysicalClickToMiddle?() {
                isRemappingToMiddleButton = true
                onPhysicalMiddleClickTriggered?(remappedGesture)
                if let cleanMiddle = makeCleanMiddleMouseEvent(from: event, mouseType: .otherMouseDown) {
                    return Unmanaged.passRetained(cleanMiddle)
                }
                event.type = .otherMouseDown
                event.setIntegerValueField(.mouseEventButtonNumber, value: 2)
            }

        case .leftMouseDragged, .rightMouseDragged:
            if isRemappingToMiddleButton {
                if let cleanDrag = makeCleanMiddleMouseEvent(from: event, mouseType: .otherMouseDragged) {
                    return Unmanaged.passRetained(cleanDrag)
                }
                event.type = .otherMouseDragged
                event.setIntegerValueField(.mouseEventButtonNumber, value: 2)
            }

        case .leftMouseUp, .rightMouseUp:
            onPhysicalClickDetected?()
            onPhysicalButtonStateChanged?(false)
            if isRemappingToMiddleButton {
                isRemappingToMiddleButton = false
                if let cleanUp = makeCleanMiddleMouseEvent(from: event, mouseType: .otherMouseUp) {
                    return Unmanaged.passRetained(cleanUp)
                }
                event.type = .otherMouseUp
                event.setIntegerValueField(.mouseEventButtonNumber, value: 2)
            }

        default:
            break
        }

        return Unmanaged.passUnretained(event)
    }

    private func makeCleanMiddleMouseEvent(from original: CGEvent, mouseType: CGEventType) -> CGEvent? {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let middle = CGEvent(
            mouseEventSource: source,
            mouseType: mouseType,
            mouseCursorPosition: original.location,
            mouseButton: .center
        ) else {
            return nil
        }

        middle.flags = original.flags
        let clickState = max(original.getIntegerValueField(.mouseEventClickState), 1)
        middle.setIntegerValueField(.mouseEventClickState, value: clickState)
        middle.setIntegerValueField(.mouseEventButtonNumber, value: 2)
        if mouseType == .otherMouseDragged {
            middle.setIntegerValueField(.mouseEventDeltaX, value: original.getIntegerValueField(.mouseEventDeltaX))
            middle.setIntegerValueField(.mouseEventDeltaY, value: original.getIntegerValueField(.mouseEventDeltaY))
        }
        middle.setIntegerValueField(.eventSourceUserData, value: ActionExecutor.synthesizedEventTag)
        return middle
    }
}
