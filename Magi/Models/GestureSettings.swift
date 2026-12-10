import Combine
import Foundation
import ServiceManagement
import os

enum SensitivityPreset: String, CaseIterable, Identifiable, Sendable {
    case light
    case balanced
    case strict

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "Nhạy cao (Nhẹ)"
        case .balanced: return "Tiêu chuẩn"
        case .strict: return "Chặt chẽ (Chống chạm nhầm)"
        }
    }

    var subtitle: String {
        switch self {
        case .light:
            return "Phản hồi nhanh với lực chạm nhẹ và quãng đường vuốt ngắn."
        case .balanced:
            return "Cân bằng tối ưu giữa tốc độ nhận diện và khả năng chống chạm nhầm trên Magic Mouse."
        case .strict:
            return "Yêu cầu thao tác dứt khoát hơn, phù hợp nếu bạn hay tì nhiều ngón lên chuột."
        }
    }

    var maxTapDuration: TimeInterval {
        switch self {
        case .light: return 0.26
        case .balanced: return 0.22
        case .strict: return 0.18
        }
    }

    var maxTapMovement: Float {
        switch self {
        case .light: return 0.055
        case .balanced: return 0.042
        case .strict: return 0.030
        }
    }

    var minTouchSize: Float {
        switch self {
        case .light: return 0.10
        case .balanced: return 0.16
        case .strict: return 0.24
        }
    }

    var twoFingerSwipeThreshold: Float {
        switch self {
        case .light: return 0.18
        case .balanced: return 0.23
        case .strict: return 0.29
        }
    }

    var threeFingerHorizontalSwipeThreshold: Float {
        switch self {
        case .light: return 0.14
        case .balanced: return 0.18
        case .strict: return 0.24
        }
    }

    var threeFingerVerticalSwipeThreshold: Float {
        switch self {
        case .light: return 0.13
        case .balanced: return 0.17
        case .strict: return 0.22
        }
    }

    var twoFingerPinchThreshold: Float {
        switch self {
        case .light: return 0.17
        case .balanced: return 0.22
        case .strict: return 0.27
        }
    }

    var minPinchPerFingerTravel: Float {
        switch self {
        case .light: return 0.055
        case .balanced: return 0.075
        case .strict: return 0.095
        }
    }

    var threeFingerPinchThreshold: Float {
        switch self {
        case .light: return 0.13
        case .balanced: return 0.16
        case .strict: return 0.20
        }
    }
}

enum RecognizedGesture: String, Sendable {
    case tapLeftClick = "Chạm 1 ngón → Chuột trái"
    case tapRightClick = "Chạm 2 ngón → Chuột phải"
    case tapMiddleClick = "Chạm 3 ngón → Middle Click"
    case clickThreeFingerMiddle = "Bấm 3 ngón → Middle Click"
    case clickCenterMiddle = "Bấm giữa chuột → Middle Click"
    case swipe2FBack = "Vuốt 2 ngón → Quay lại (⌘[)"
    case swipe2FForward = "Vuốt 2 ngón → Tiếp theo (⌘])"
    case swipe3FSpaceLeft = "Vuốt 3 ngón → Desktop bên trái"
    case swipe3FSpaceRight = "Vuốt 3 ngón → Desktop bên phải"
    case swipe3FMissionControl = "Vuốt 3 ngón lên → Mission Control"
    case swipe3FAppExpose = "Vuốt 3 ngón xuống → App Exposé"
    case pinch2FZoomIn = "Mở 2 ngón → Phóng to (⌘+)"
    case pinch2FZoomOut = "Chụm 2 ngón → Thu nhỏ (⌘-)"
    case pinch3FLaunchpad = "Chụm 3 ngón → Mở Apps / Launchpad"
    case pinch3FShowDesktop = "Mở 3 ngón → Hiện Desktop"

    var symbolName: String {
        switch self {
        case .tapLeftClick: return "hand.point.up.left.fill"
        case .tapRightClick: return "hand.tap.fill"
        case .tapMiddleClick, .clickThreeFingerMiddle, .clickCenterMiddle: return "computermouse.fill"
        case .swipe2FBack: return "chevron.backward.circle.fill"
        case .swipe2FForward: return "chevron.forward.circle.fill"
        case .swipe3FSpaceLeft: return "arrow.left.to.line.compact"
        case .swipe3FSpaceRight: return "arrow.right.to.line.compact"
        case .swipe3FMissionControl: return "rectangle.3.group.fill"
        case .swipe3FAppExpose: return "macwindow.on.rectangle"
        case .pinch2FZoomIn: return "plus.magnifyingglass"
        case .pinch2FZoomOut: return "minus.magnifyingglass"
        case .pinch3FLaunchpad: return "square.grid.3x3.fill"
        case .pinch3FShowDesktop: return "menubar.dock.rectangle"
        }
    }
}

struct SettingsSnapshot: Sendable {
    var isEnabled: Bool
    var allowTrackpadForTesting: Bool
    var naturalSwipeDirection: Bool
    var sensitivity: SensitivityPreset

    // Middle Click
    var threeFingerTapMiddleClick: Bool
    var threeFingerClickMiddleClick: Bool
    var singleFingerCenterClick: Bool

    // Tap-to-Click
    var singleFingerTapToClick: Bool
    var singleFingerSideClick: Bool
    var twoFingerTapRightClick: Bool

    // Multi-finger Swipes
    var twoFingerSwipeNavigation: Bool
    var threeFingerSwipeSpaces: Bool
    var threeFingerSwipeUpMissionControl: Bool
    var threeFingerSwipeDownAppExpose: Bool

    // Pinch
    var twoFingerPinchZoom: Bool
    var threeFingerPinchDesktopApps: Bool
}

@MainActor
final class GestureSettings: ObservableObject {
    private let defaults: UserDefaults
    nonisolated let snapshotLock: OSAllocatedUnfairLock<SettingsSnapshot>

    @Published var isEnabled: Bool {
        didSet { save("isEnabled", isEnabled) }
    }

    @Published var allowTrackpadForTesting: Bool {
        didSet {
            save("allowTrackpadForTesting", allowTrackpadForTesting)
            onDeviceFilterChanged?()
        }
    }

    @Published var naturalSwipeDirection: Bool {
        didSet { save("naturalSwipeDirection", naturalSwipeDirection) }
    }

    @Published var sensitivity: SensitivityPreset {
        didSet {
            defaults.set(sensitivity.rawValue, forKey: "sensitivity")
            syncSnapshot()
        }
    }

    // MARK: - Middle Click
    @Published var threeFingerTapMiddleClick: Bool {
        didSet { save("threeFingerTapMiddleClick", threeFingerTapMiddleClick) }
    }

    @Published var threeFingerClickMiddleClick: Bool {
        didSet { save("threeFingerClickMiddleClick", threeFingerClickMiddleClick) }
    }

    @Published var singleFingerCenterClick: Bool {
        didSet { save("singleFingerCenterClick", singleFingerCenterClick) }
    }

    // MARK: - Tap to Click
    @Published var singleFingerTapToClick: Bool {
        didSet { save("singleFingerTapToClick", singleFingerTapToClick) }
    }

    @Published var singleFingerSideClick: Bool {
        didSet { save("singleFingerSideClick", singleFingerSideClick) }
    }

    @Published var twoFingerTapRightClick: Bool {
        didSet { save("twoFingerTapRightClick", twoFingerTapRightClick) }
    }

    // MARK: - Multi-finger Swipes
    @Published var twoFingerSwipeNavigation: Bool {
        didSet { save("twoFingerSwipeNavigation", twoFingerSwipeNavigation) }
    }

    @Published var threeFingerSwipeSpaces: Bool {
        didSet { save("threeFingerSwipeSpaces", threeFingerSwipeSpaces) }
    }

    @Published var threeFingerSwipeUpMissionControl: Bool {
        didSet { save("threeFingerSwipeUpMissionControl", threeFingerSwipeUpMissionControl) }
    }

    @Published var threeFingerSwipeDownAppExpose: Bool {
        didSet { save("threeFingerSwipeDownAppExpose", threeFingerSwipeDownAppExpose) }
    }

    // MARK: - Pinch
    @Published var twoFingerPinchZoom: Bool {
        didSet { save("twoFingerPinchZoom", twoFingerPinchZoom) }
    }

    @Published var threeFingerPinchDesktopApps: Bool {
        didSet { save("threeFingerPinchDesktopApps", threeFingerPinchDesktopApps) }
    }

    // MARK: - System
    @Published var launchAtLogin: Bool = false
    @Published var launchAtLoginError: String?

    var onDeviceFilterChanged: (() -> Void)?

    // MARK: - Quick Group Computed Bindings
    var isMiddleClickGroupEnabled: Bool {
        get { threeFingerTapMiddleClick || threeFingerClickMiddleClick || singleFingerCenterClick }
        set {
            threeFingerTapMiddleClick = newValue
            threeFingerClickMiddleClick = newValue
            if !newValue {
                singleFingerCenterClick = false
            }
        }
    }

    var isTapToClickGroupEnabled: Bool {
        get { singleFingerTapToClick || twoFingerTapRightClick }
        set {
            singleFingerTapToClick = newValue
            twoFingerTapRightClick = newValue
        }
    }

    var isSwipeGroupEnabled: Bool {
        get {
            twoFingerSwipeNavigation ||
            threeFingerSwipeSpaces ||
            threeFingerSwipeUpMissionControl ||
            threeFingerSwipeDownAppExpose
        }
        set {
            twoFingerSwipeNavigation = newValue
            threeFingerSwipeSpaces = newValue
            threeFingerSwipeUpMissionControl = newValue
            threeFingerSwipeDownAppExpose = newValue
        }
    }

    var isPinchGroupEnabled: Bool {
        get { twoFingerPinchZoom || threeFingerPinchDesktopApps }
        set {
            twoFingerPinchZoom = newValue
            threeFingerPinchDesktopApps = newValue
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        func boolOrDefault(_ key: String, _ fallback: Bool) -> Bool {
            if defaults.object(forKey: key) == nil {
                return fallback
            }
            return defaults.bool(forKey: key)
        }

        let initialEnabled = boolOrDefault("isEnabled", true)
        let initialAllowTrackpad = boolOrDefault("allowTrackpadForTesting", false)
        let initialNaturalSwipe = boolOrDefault("naturalSwipeDirection", true)
        let rawSensitivity = defaults.string(forKey: "sensitivity") ?? SensitivityPreset.balanced.rawValue
        let initialSensitivity = SensitivityPreset(rawValue: rawSensitivity) ?? .balanced

        let initial3FTapMiddle = boolOrDefault("threeFingerTapMiddleClick", true)
        let initial3FClickMiddle = boolOrDefault("threeFingerClickMiddleClick", true)
        let initialCenterClick = boolOrDefault("singleFingerCenterClick", false)

        let initial1FTap = boolOrDefault("singleFingerTapToClick", true)
        let initial1FSideClick = boolOrDefault("singleFingerSideClick", false)
        let initial2FTap = boolOrDefault("twoFingerTapRightClick", true)

        let initial2FSwipe = boolOrDefault("twoFingerSwipeNavigation", true)
        let initial3FSpaces = boolOrDefault("threeFingerSwipeSpaces", true)
        let initial3FMission = boolOrDefault("threeFingerSwipeUpMissionControl", true)
        let initial3FExpose = boolOrDefault("threeFingerSwipeDownAppExpose", true)

        let initial2FPinch = boolOrDefault("twoFingerPinchZoom", true)
        let initial3FPinch = boolOrDefault("threeFingerPinchDesktopApps", true)

        self.isEnabled = initialEnabled
        self.allowTrackpadForTesting = initialAllowTrackpad
        self.naturalSwipeDirection = initialNaturalSwipe
        self.sensitivity = initialSensitivity
        self.threeFingerTapMiddleClick = initial3FTapMiddle
        self.threeFingerClickMiddleClick = initial3FClickMiddle
        self.singleFingerCenterClick = initialCenterClick
        self.singleFingerTapToClick = initial1FTap
        self.singleFingerSideClick = initial1FSideClick
        self.twoFingerTapRightClick = initial2FTap
        self.twoFingerSwipeNavigation = initial2FSwipe
        self.threeFingerSwipeSpaces = initial3FSpaces
        self.threeFingerSwipeUpMissionControl = initial3FMission
        self.threeFingerSwipeDownAppExpose = initial3FExpose
        self.twoFingerPinchZoom = initial2FPinch
        self.threeFingerPinchDesktopApps = initial3FPinch

        let initialSnapshot = SettingsSnapshot(
            isEnabled: initialEnabled,
            allowTrackpadForTesting: initialAllowTrackpad,
            naturalSwipeDirection: initialNaturalSwipe,
            sensitivity: initialSensitivity,
            threeFingerTapMiddleClick: initial3FTapMiddle,
            threeFingerClickMiddleClick: initial3FClickMiddle,
            singleFingerCenterClick: initialCenterClick,
            singleFingerTapToClick: initial1FTap,
            singleFingerSideClick: initial1FSideClick,
            twoFingerTapRightClick: initial2FTap,
            twoFingerSwipeNavigation: initial2FSwipe,
            threeFingerSwipeSpaces: initial3FSpaces,
            threeFingerSwipeUpMissionControl: initial3FMission,
            threeFingerSwipeDownAppExpose: initial3FExpose,
            twoFingerPinchZoom: initial2FPinch,
            threeFingerPinchDesktopApps: initial3FPinch
        )
        self.snapshotLock = OSAllocatedUnfairLock(initialState: initialSnapshot)
        self.launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
            launchAtLoginError = error.localizedDescription
        }
    }

    func restoreRecommendedDefaults() {
        isEnabled = true
        allowTrackpadForTesting = false
        naturalSwipeDirection = true
        sensitivity = .balanced
        threeFingerTapMiddleClick = true
        threeFingerClickMiddleClick = true
        singleFingerCenterClick = false
        singleFingerTapToClick = true
        singleFingerSideClick = false
        twoFingerTapRightClick = true
        twoFingerSwipeNavigation = true
        threeFingerSwipeSpaces = true
        threeFingerSwipeUpMissionControl = true
        threeFingerSwipeDownAppExpose = true
        twoFingerPinchZoom = true
        threeFingerPinchDesktopApps = true
    }

    nonisolated func currentSnapshot() -> SettingsSnapshot {
        snapshotLock.withLock { $0 }
    }

    private func save(_ key: String, _ value: Bool) {
        defaults.set(value, forKey: key)
        syncSnapshot()
    }

    private func syncSnapshot() {
        let updated = SettingsSnapshot(
            isEnabled: isEnabled,
            allowTrackpadForTesting: allowTrackpadForTesting,
            naturalSwipeDirection: naturalSwipeDirection,
            sensitivity: sensitivity,
            threeFingerTapMiddleClick: threeFingerTapMiddleClick,
            threeFingerClickMiddleClick: threeFingerClickMiddleClick,
            singleFingerCenterClick: singleFingerCenterClick,
            singleFingerTapToClick: singleFingerTapToClick,
            singleFingerSideClick: singleFingerSideClick,
            twoFingerTapRightClick: twoFingerTapRightClick,
            twoFingerSwipeNavigation: twoFingerSwipeNavigation,
            threeFingerSwipeSpaces: threeFingerSwipeSpaces,
            threeFingerSwipeUpMissionControl: threeFingerSwipeUpMissionControl,
            threeFingerSwipeDownAppExpose: threeFingerSwipeDownAppExpose,
            twoFingerPinchZoom: twoFingerPinchZoom,
            threeFingerPinchDesktopApps: threeFingerPinchDesktopApps
        )
        snapshotLock.withLock { $0 = updated }
    }
}
