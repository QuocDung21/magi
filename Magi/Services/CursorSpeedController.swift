import CoreFoundation
import Darwin
import Foundation

@MainActor
protocol CursorSpeedControlling: AnyObject {
    var isAvailable: Bool { get }
    func currentSpeed() -> Double?
    func setSpeed(_ speed: Double) throws
}

@MainActor
final class SystemCursorSpeedController: CursorSpeedControlling {
    nonisolated static let range: ClosedRange<Double> = 0.5...6.0
    nonisolated static let systemStandardMaxSpeed: Double = 3.0
    nonisolated static let defaultSpeed: Double = 3.0

    private static let fixedPointScale: Double = 65_536.0
    private static let simpleClientType: Int32 = 4
    private static let hidMouseAccelerationKey = "HIDMouseAcceleration" as CFString
    private static let preferencesDomain = "NSGlobalDomain" as CFString
    private static let preferencesKey = "com.apple.mouse.scaling" as CFString

    private typealias FnCreateWithType = @convention(c) (CFAllocator?, Int32, CFDictionary?) -> UnsafeMutableRawPointer?
    private typealias FnCopyProperty = @convention(c) (UnsafeMutableRawPointer, CFString) -> CFTypeRef?
    private typealias FnSetProperty = @convention(c) (UnsafeMutableRawPointer, CFString, CFTypeRef) -> Bool

    private var dylibHandle: UnsafeMutableRawPointer?
    private var clientRef: UnsafeMutableRawPointer?
    private var fnCopyProperty: FnCopyProperty?
    private var fnSetProperty: FnSetProperty?

    var isAvailable: Bool {
        clientRef != nil && fnCopyProperty != nil && fnSetProperty != nil
    }

    init() {
        loadHIDClient()
    }

    deinit {
        if let clientRef {
            Unmanaged<AnyObject>.fromOpaque(clientRef).release()
        }
        if let dylibHandle {
            dlclose(dylibHandle)
        }
    }

    func currentSpeed() -> Double? {
        if let clientRef,
           let fnCopyProperty,
           let number = fnCopyProperty(clientRef, Self.hidMouseAccelerationKey) as? NSNumber {
            let speed = Double(number.int64Value) / Self.fixedPointScale
            if speed.isFinite, speed >= 0 {
                return speed
            }
        }

        if let prefValue = CFPreferencesCopyValue(
            Self.preferencesKey,
            Self.preferencesDomain,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        ) as? NSNumber,
           prefValue.doubleValue.isFinite,
           prefValue.doubleValue >= 0 {
            return prefValue.doubleValue
        }

        return nil
    }

    func setSpeed(_ speed: Double) throws {
        guard speed.isFinite, speed >= 0, speed <= Self.range.upperBound else {
            throw CursorSpeedPreferenceError.invalidSpeed
        }

        guard let clientRef, let fnSetProperty else {
            throw CursorSpeedPreferenceError.unavailable
        }

        let fixedPoint = Int64((speed * Self.fixedPointScale).rounded())
        let success = fnSetProperty(
            clientRef,
            Self.hidMouseAccelerationKey,
            NSNumber(value: fixedPoint)
        )
        guard success else {
            throw CursorSpeedPreferenceError.writeFailed
        }
    }

    private func loadHIDClient() {
        guard let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY) else {
            return
        }
        dylibHandle = handle

        guard let createSym = dlsym(handle, "IOHIDEventSystemClientCreateWithType"),
              let copySym = dlsym(handle, "IOHIDEventSystemClientCopyProperty"),
              let setSym = dlsym(handle, "IOHIDEventSystemClientSetProperty")
        else {
            return
        }

        let fnCreate = unsafeBitCast(createSym, to: FnCreateWithType.self)
        guard let client = fnCreate(kCFAllocatorDefault, Self.simpleClientType, nil) else {
            return
        }

        clientRef = client
        fnCopyProperty = unsafeBitCast(copySym, to: FnCopyProperty.self)
        fnSetProperty = unsafeBitCast(setSym, to: FnSetProperty.self)
    }
}

enum CursorSpeedPreferenceError: LocalizedError, Equatable {
    case invalidSpeed
    case unavailable
    case writeFailed

    var errorDescription: String? {
        switch self {
        case .invalidSpeed:
            return String(localized: "Giá trị tốc độ con trỏ không hợp lệ.")
        case .unavailable:
            return String(localized: "Không thể kết nối hệ thống HID của macOS để điều chỉnh tốc độ con trỏ.")
        case .writeFailed:
            return String(localized: "Không thể áp dụng tốc độ con trỏ cho Magic Mouse.")
        }
    }
}
