import AppKit
import CoreGraphics
import Foundation

struct CustomShortcut: Codable, Equatable, Hashable, Sendable {
    var keyCode: UInt16
    var modifiers: UInt64

    var cgEventFlags: CGEventFlags {
        CGEventFlags(rawValue: modifiers)
    }

    var displayString: String {
        var result = ""
        let flags = cgEventFlags
        if flags.contains(.maskControl) { result += "⌃" }
        if flags.contains(.maskAlternate) { result += "⌥" }
        if flags.contains(.maskShift) { result += "⇧" }
        if flags.contains(.maskCommand) { result += "⌘" }
        result += Self.keyLabel(for: keyCode)
        return result
    }

    static func from(event: NSEvent) -> CustomShortcut? {
        let keyCode = event.keyCode
        // Reject bare modifier keys
        if Self.modifierOnlyKeyCodes.contains(keyCode) {
            return nil
        }

        let relevant = event.modifierFlags.intersection([.command, .option, .control, .shift])
        var cgFlags: CGEventFlags = []
        if relevant.contains(.command) { cgFlags.insert(.maskCommand) }
        if relevant.contains(.option) { cgFlags.insert(.maskAlternate) }
        if relevant.contains(.control) { cgFlags.insert(.maskControl) }
        if relevant.contains(.shift) { cgFlags.insert(.maskShift) }

        // Require at least one modifier unless it's a function key (F1-F12)
        if cgFlags.isEmpty && !Self.functionKeyCodes.contains(keyCode) {
            return nil
        }

        return CustomShortcut(keyCode: keyCode, modifiers: cgFlags.rawValue)
    }

    private static let modifierOnlyKeyCodes: Set<UInt16> = [
        54, 55, 56, 57, 58, 59, 60, 61, 62, 63
    ]

    private static let functionKeyCodes: Set<UInt16> = [
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111
    ]

    static func keyLabel(for keyCode: UInt16) -> String {
        switch keyCode {
        case 0: return "A"
        case 1: return "S"
        case 2: return "D"
        case 3: return "F"
        case 4: return "H"
        case 5: return "G"
        case 6: return "Z"
        case 7: return "X"
        case 8: return "C"
        case 9: return "V"
        case 11: return "B"
        case 12: return "Q"
        case 13: return "W"
        case 14: return "E"
        case 15: return "R"
        case 16: return "Y"
        case 17: return "T"
        case 18: return "1"
        case 19: return "2"
        case 20: return "3"
        case 21: return "4"
        case 22: return "6"
        case 23: return "5"
        case 24: return "="
        case 25: return "9"
        case 26: return "7"
        case 27: return "-"
        case 28: return "8"
        case 29: return "0"
        case 30: return "]"
        case 31: return "O"
        case 32: return "U"
        case 33: return "["
        case 34: return "I"
        case 35: return "P"
        case 36: return "↩"
        case 37: return "L"
        case 38: return "J"
        case 39: return "'"
        case 40: return "K"
        case 41: return ";"
        case 42: return "\\"
        case 43: return ","
        case 44: return "/"
        case 45: return "N"
        case 46: return "M"
        case 47: return "."
        case 48: return "⇥"
        case 49: return "␣"
        case 50: return "`"
        case 51: return "⌫"
        case 53: return "⎋"
        case 96: return "F5"
        case 97: return "F6"
        case 98: return "F7"
        case 99: return "F3"
        case 100: return "F8"
        case 101: return "F9"
        case 103: return "F11"
        case 109: return "F10"
        case 111: return "F12"
        case 115: return "↖"
        case 116: return "⇞"
        case 117: return "⌦"
        case 118: return "F4"
        case 119: return "↘"
        case 120: return "F2"
        case 121: return "⇟"
        case 122: return "F1"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        default: return "#\(keyCode)"
        }
    }
}

enum BuiltInGestureAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case leftClick
    case rightClick
    case middleClick
    case navigateBack
    case navigateForward
    case spaceLeft
    case spaceRight
    case smartSpaceLeft
    case smartSpaceRight
    case switchAppPrevious
    case switchAppNext
    case missionControl
    case appExpose
    case zoomIn
    case zoomOut
    case launchpad
    case showDesktop

    var id: String { rawValue }

    var title: String {
        switch self {
        case .leftClick: return AppLanguage.localized("Nhấp trái")
        case .rightClick: return AppLanguage.localized("Nhấp phải")
        case .middleClick: return AppLanguage.localized("Nhấp giữa")
        case .navigateBack: return AppLanguage.localized("Quay lại (⌘[)")
        case .navigateForward: return AppLanguage.localized("Tiến tới (⌘])")
        case .spaceLeft: return AppLanguage.localized("Desktop bên trái")
        case .spaceRight: return AppLanguage.localized("Desktop bên phải")
        case .smartSpaceLeft: return AppLanguage.localized("Desktop trái / ⌘⇧Tab thông minh")
        case .smartSpaceRight: return AppLanguage.localized("Desktop phải / ⌘Tab thông minh")
        case .switchAppPrevious: return AppLanguage.localized("Đổi ứng dụng trước (⌘⇧Tab)")
        case .switchAppNext: return AppLanguage.localized("Đổi ứng dụng tiếp (⌘Tab)")
        case .missionControl: return AppLanguage.localized("Mission Control")
        case .appExpose: return AppLanguage.localized("App Exposé")
        case .zoomIn: return AppLanguage.localized("Phóng to (⌘+)")
        case .zoomOut: return AppLanguage.localized("Thu nhỏ (⌘-)")
        case .launchpad: return AppLanguage.localized("Mở Launchpad")
        case .showDesktop: return AppLanguage.localized("Hiện Desktop")
        }
    }
}

enum GestureAction: Codable, Equatable, Hashable, Sendable {
    case builtIn(BuiltInGestureAction)
    case shortcut(CustomShortcut)
    case openApp(bundlePath: String, displayName: String)
    case openURL(String)
    case disabled

    var displayTitle: String {
        switch self {
        case .builtIn(let action):
            return action.title
        case .shortcut(let shortcut):
            return shortcut.displayString
        case .openApp(_, let displayName):
            return displayName
        case .openURL(let urlString):
            return urlString
        case .disabled:
            return AppLanguage.localized("Không làm gì")
        }
    }
}
