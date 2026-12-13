import Combine
import Foundation
import ServiceManagement
import os

enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case vietnamese = "vi"
    case english = "en"

    var id: String { rawValue }

    var locale: Locale {
        switch self {
        case .system:
            return .autoupdatingCurrent
        case .vietnamese:
            return Locale(identifier: "vi")
        case .english:
            return Locale(identifier: "en")
        }
    }

    var title: String {
        switch self {
        case .system:
            return AppLanguage.localized("Theo hệ thống")
        case .vietnamese:
            return "Tiếng Việt"
        case .english:
            return "English"
        }
    }

    var appleLanguagesValue: [String]? {
        switch self {
        case .system:
            return nil
        case .vietnamese:
            return ["vi"]
        case .english:
            return ["en"]
        }
    }

    private static let activeLocaleLock = OSAllocatedUnfairLock<Locale>(initialState: .autoupdatingCurrent)

    static var activeLocale: Locale {
        activeLocaleLock.withLock { $0 }
    }

    static func setActiveLanguage(_ language: AppLanguage) {
        activeLocaleLock.withLock { $0 = language.locale }
    }

    static func localized(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: .main, locale: activeLocale)
    }
}

enum SideClickSplitPreset: Double, CaseIterable, Identifiable, Sendable {
    case balanced50 = 0.50
    case ergonomic56 = 0.56
    case wideLeft62 = 0.62

    var id: Double { rawValue }

    var title: String {
        switch self {
        case .balanced50: return "50 / 50"
        case .ergonomic56: return "56 / 44"
        case .wideLeft62: return "62 / 38"
        }
    }

    var thresholdX: Float {
        Float(rawValue)
    }
}

enum SensitivityPreset: String, CaseIterable, Identifiable, Sendable {
    case light
    case balanced
    case strict

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return AppLanguage.localized("Nhạy cao")
        case .balanced: return AppLanguage.localized("Cân bằng")
        case .strict: return AppLanguage.localized("Chặt")
        }
    }

    var subtitle: String {
        switch self {
        case .light:
            return AppLanguage.localized("Nhận thao tác nhanh hơn với lực chạm nhẹ và quãng vuốt ngắn.")
        case .balanced:
            return AppLanguage.localized("Cân bằng tốc độ nhận diện và khả năng tránh thao tác nhầm.")
        case .strict:
            return AppLanguage.localized("Cần thao tác rõ ràng hơn, phù hợp khi thường đặt nhiều ngón lên chuột.")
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
        case .light: return 0.14
        case .balanced: return 0.18
        case .strict: return 0.24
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

enum RecognizedGesture: String, Codable, Hashable, Sendable {
    case tapLeftClick = "Chạm 1 ngón → Nhấp trái"
    case tapRightClick = "Chạm 2 ngón → Nhấp phải"
    case sideClickLeft = "Chạm vùng trái → Nhấp trái"
    case sideClickRight = "Chạm vùng phải → Nhấp phải"
    case tapMiddleClick = "Chạm 3 ngón → Nhấp giữa"
    case clickThreeFingerMiddle = "Bấm 3 ngón → Nhấp giữa"
    case clickCenterMiddle = "Bấm vùng giữa → Nhấp giữa"
    case swipe2FBack = "Vuốt 2 ngón → Desktop bên trái / ⌘⇧Tab"
    case swipe2FForward = "Vuốt 2 ngón → Desktop bên phải / ⌘Tab"
    case swipe3FSpaceLeft = "Vuốt 3 ngón → Desktop bên trái"
    case swipe3FSpaceRight = "Vuốt 3 ngón → Desktop bên phải"
    case swipe3FMissionControl = "Vuốt 3 ngón lên → Mission Control"
    case swipe3FAppExpose = "Vuốt 3 ngón xuống → App Exposé"
    case pinch2FZoomIn = "Mở 2 ngón → Phóng to (⌘+)"
    case pinch2FZoomOut = "Chụm 2 ngón → Thu nhỏ (⌘-)"
    case pinch3FLaunchpad = "Chụm 3 ngón → Mở Launchpad"
    case pinch3FShowDesktop = "Mở 3 ngón → Hiện Desktop"
    case twoFingerLeftDragStart = "Giữ 2 ngón → Bắt đầu kéo chuột trái"
    case twoFingerLeftDragEnd = "Giữ 2 ngón → Kết thúc kéo chuột trái"

    var symbolName: String {
        switch self {
        case .tapLeftClick, .sideClickLeft: return "hand.point.up.left.fill"
        case .tapRightClick, .sideClickRight: return "hand.tap.fill"
        case .tapMiddleClick, .clickThreeFingerMiddle, .clickCenterMiddle: return "computermouse.fill"
        case .swipe2FBack: return "arrow.left.to.line.compact"
        case .swipe2FForward: return "arrow.right.to.line.compact"
        case .swipe3FSpaceLeft: return "arrow.left.to.line.compact"
        case .swipe3FSpaceRight: return "arrow.right.to.line.compact"
        case .swipe3FMissionControl: return "rectangle.3.group.fill"
        case .swipe3FAppExpose: return "macwindow.on.rectangle"
        case .pinch2FZoomIn: return "plus.magnifyingglass"
        case .pinch2FZoomOut: return "minus.magnifyingglass"
        case .pinch3FLaunchpad: return "square.grid.3x3.fill"
        case .pinch3FShowDesktop: return "menubar.dock.rectangle"
        case .twoFingerLeftDragStart: return "hand.point.up.fill"
        case .twoFingerLeftDragEnd: return "hand.point.up.fill"
        }
    }

    var defaultAction: GestureAction? {
        switch self {
        case .tapLeftClick: return .builtIn(.leftClick)
        case .tapRightClick: return .builtIn(.rightClick)
        case .sideClickLeft: return .builtIn(.leftClick)
        case .sideClickRight: return .builtIn(.rightClick)
        case .tapMiddleClick: return .builtIn(.middleClick)
        case .swipe2FBack: return .builtIn(.smartSpaceLeft)
        case .swipe2FForward: return .builtIn(.smartSpaceRight)
        case .swipe3FSpaceLeft: return .builtIn(.spaceLeft)
        case .swipe3FSpaceRight: return .builtIn(.spaceRight)
        case .swipe3FMissionControl: return .builtIn(.missionControl)
        case .swipe3FAppExpose: return .builtIn(.appExpose)
        case .pinch2FZoomIn: return .builtIn(.zoomIn)
        case .pinch2FZoomOut: return .builtIn(.zoomOut)
        case .pinch3FLaunchpad: return .builtIn(.launchpad)
        case .pinch3FShowDesktop: return .builtIn(.showDesktop)
        case .clickThreeFingerMiddle, .clickCenterMiddle, .twoFingerLeftDragStart, .twoFingerLeftDragEnd:
            return nil
        }
    }
}

struct SettingsSnapshot: Sendable {
    var isEnabled: Bool
    var allowTrackpadForTesting: Bool
    var naturalSwipeDirection: Bool
    var headphoneClickSoundEnabled: Bool
    var headphoneClickSoundStyle: ClickSoundStyle
    var headphoneClickSoundVolume: Double
    var sensitivity: SensitivityPreset

    // Middle Click
    var threeFingerTapMiddleClick: Bool
    var threeFingerClickMiddleClick: Bool
    var singleFingerCenterClick: Bool

    // Tap-to-Click
    var singleFingerTapToClick: Bool
    var singleFingerSideClick: Bool
    var sideClickRightThresholdX: Float
    var twoFingerTapRightClick: Bool
    var singleFingerTapClickEnabled: Bool {
        singleFingerTapToClick || singleFingerSideClick
    }
    var magicMouseCursorSpeedEnabled: Bool
    var magicMouseCursorSpeed: Double

    // Multi-finger Swipes
    var twoFingerSwipeNavigation: Bool
    var twoFingerLeftDrag: Bool
    var threeFingerSwipeSpaces: Bool
    var threeFingerSwipeUpMissionControl: Bool
    var threeFingerSwipeDownAppExpose: Bool

    // Pinch
    var twoFingerPinchZoom: Bool
    var threeFingerPinchDesktopApps: Bool

    // Custom action overrides
    var actionOverrides: [RecognizedGesture: GestureAction]

    // Custom recorded gestures (isolated feature)
    var customGestures: [CustomGesture]
}

@MainActor
final class GestureSettings: ObservableObject {
    private let defaults: UserDefaults
    let magicMouseSpeedManager: MagicMouseSpeedManager
    nonisolated let snapshotLock: OSAllocatedUnfairLock<SettingsSnapshot>
    private var isBatchUpdating: Bool = false

    @Published var isEnabled: Bool {
        didSet { save("isEnabled", isEnabled, oldValue: oldValue) }
    }

    @Published var allowTrackpadForTesting: Bool {
        didSet {
            guard allowTrackpadForTesting != oldValue else { return }
            save("allowTrackpadForTesting", allowTrackpadForTesting, oldValue: oldValue)
            onDeviceFilterChanged?()
        }
    }

    @Published var naturalSwipeDirection: Bool {
        didSet { save("naturalSwipeDirection", naturalSwipeDirection, oldValue: oldValue) }
    }

    @Published var gesturePreviewEnabled: Bool {
        didSet {
            guard gesturePreviewEnabled != oldValue else { return }
            defaults.set(gesturePreviewEnabled, forKey: "gesturePreviewEnabled")
        }
    }

    @Published var headphoneClickSoundEnabled: Bool {
        didSet { save("headphoneClickSoundEnabled", headphoneClickSoundEnabled, oldValue: oldValue) }
    }

    @Published var headphoneClickSoundStyle: ClickSoundStyle {
        didSet {
            guard headphoneClickSoundStyle != oldValue else { return }
            defaults.set(headphoneClickSoundStyle.rawValue, forKey: "headphoneClickSoundStyle")
            syncSnapshotIfNeeded()
        }
    }

    @Published var headphoneClickSoundVolume: Double {
        didSet {
            let clamped = min(max(headphoneClickSoundVolume, ClickSoundService.volumeRange.lowerBound), ClickSoundService.volumeRange.upperBound)
            if clamped != headphoneClickSoundVolume {
                headphoneClickSoundVolume = clamped
                return
            }
            guard headphoneClickSoundVolume != oldValue else { return }
            defaults.set(headphoneClickSoundVolume, forKey: "headphoneClickSoundVolume")
            syncSnapshotIfNeeded()
        }
    }

    @Published var sensitivity: SensitivityPreset {
        didSet {
            guard sensitivity != oldValue else { return }
            defaults.set(sensitivity.rawValue, forKey: "sensitivity")
            syncSnapshotIfNeeded()
        }
    }

    @Published private(set) var magicMouseCursorSpeedEnabled: Bool
    @Published private(set) var magicMouseCursorSpeed: Double
    @Published private(set) var isMagicMouseCursorSpeedApplied: Bool = false
    @Published private(set) var isOtherMouseActive: Bool = false
    @Published var cursorTrackingSpeedError: String?

    // MARK: - Middle Click
    @Published var threeFingerTapMiddleClick: Bool {
        didSet { save("threeFingerTapMiddleClick", threeFingerTapMiddleClick, oldValue: oldValue) }
    }

    @Published var threeFingerClickMiddleClick: Bool {
        didSet { save("threeFingerClickMiddleClick", threeFingerClickMiddleClick, oldValue: oldValue) }
    }

    @Published var singleFingerCenterClick: Bool {
        didSet { save("singleFingerCenterClick", singleFingerCenterClick, oldValue: oldValue) }
}

    // MARK: - Tap to Click
    @Published var singleFingerTapToClick: Bool {
        didSet {
            guard singleFingerTapToClick != oldValue else { return }
            if singleFingerTapToClick && singleFingerSideClick {
                singleFingerSideClick = false
            }
            save("singleFingerTapToClick", singleFingerTapToClick, oldValue: oldValue)
        }
    }

    @Published var singleFingerSideClick: Bool {
        didSet {
            guard singleFingerSideClick != oldValue else { return }
            if singleFingerSideClick && singleFingerTapToClick {
                singleFingerTapToClick = false
            }
            save("singleFingerSideClick", singleFingerSideClick, oldValue: oldValue)
        }
    }

    @Published var sideClickSplit: SideClickSplitPreset {
        didSet {
            guard sideClickSplit != oldValue else { return }
            defaults.set(sideClickSplit.rawValue, forKey: "sideClickSplit")
            syncSnapshotIfNeeded()
        }
    }

    @Published var twoFingerTapRightClick: Bool {
        didSet { save("twoFingerTapRightClick", twoFingerTapRightClick, oldValue: oldValue) }
    }

    // MARK: - Multi-finger Swipes
    @Published var twoFingerSwipeNavigation: Bool {
        didSet { save("twoFingerSwipeNavigation", twoFingerSwipeNavigation, oldValue: oldValue) }
    }

    @Published var twoFingerLeftDrag: Bool {
        didSet { save("twoFingerLeftDrag", twoFingerLeftDrag, oldValue: oldValue) }
    }

    @Published var threeFingerSwipeSpaces: Bool {
        didSet { save("threeFingerSwipeSpaces", threeFingerSwipeSpaces, oldValue: oldValue) }
    }

    @Published var threeFingerSwipeUpMissionControl: Bool {
        didSet { save("threeFingerSwipeUpMissionControl", threeFingerSwipeUpMissionControl, oldValue: oldValue) }
    }

    @Published var threeFingerSwipeDownAppExpose: Bool {
        didSet { save("threeFingerSwipeDownAppExpose", threeFingerSwipeDownAppExpose, oldValue: oldValue) }
    }

    // MARK: - Pinch
    @Published var twoFingerPinchZoom: Bool {
        didSet { save("twoFingerPinchZoom", twoFingerPinchZoom, oldValue: oldValue) }
    }

    @Published var threeFingerPinchDesktopApps: Bool {
        didSet { save("threeFingerPinchDesktopApps", threeFingerPinchDesktopApps, oldValue: oldValue) }
    }

    // MARK: - Custom Action Mapping
    @Published private(set) var actionOverrides: [RecognizedGesture: GestureAction]

    // MARK: - Custom Recorded Gestures (Isolated)
    @Published private(set) var customGestures: [CustomGesture]

    // MARK: - System
    @Published var appLanguage: AppLanguage {
        didSet {
            guard appLanguage != oldValue else { return }
            defaults.set(appLanguage.rawValue, forKey: "appLanguage")
            if let languages = appLanguage.appleLanguagesValue {
                defaults.set(languages, forKey: "AppleLanguages")
            } else {
                defaults.removeObject(forKey: "AppleLanguages")
            }
            AppLanguage.setActiveLanguage(appLanguage)
            onLanguageChanged?()
        }
    }
    @Published var hasCompletedOnboarding: Bool {
        didSet {
            guard hasCompletedOnboarding != oldValue else { return }
            defaults.set(hasCompletedOnboarding, forKey: "hasCompletedOnboarding")
        }
    }
    @Published var launchAtLogin: Bool = false
    @Published var launchAtLoginError: String?

    var onDeviceFilterChanged: (() -> Void)?
    var onLanguageChanged: (() -> Void)?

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
        get { singleFingerTapToClick || singleFingerSideClick || twoFingerTapRightClick || twoFingerLeftDrag }
        set {
            singleFingerTapToClick = newValue
            singleFingerSideClick = false
            twoFingerTapRightClick = newValue
            twoFingerLeftDrag = newValue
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

    var hasAnyGestureEnabled: Bool {
        isMiddleClickGroupEnabled ||
        isTapToClickGroupEnabled ||
        isSwipeGroupEnabled ||
        isPinchGroupEnabled
    }

    var hasAnyEnabledCustomGesture: Bool {
        customGestures.contains(where: \.isEnabled)
    }

    /// Cursor speed uses IOKit HID directly and does not require Accessibility.
    /// Only gesture actions and headphone click sound require Accessibility permission.
    var requiresAccessibility: Bool {
        isEnabled && (hasAnyGestureEnabled || hasAnyEnabledCustomGesture || headphoneClickSoundEnabled)
    }

    /// True when either gesture handling or dedicated Magic Mouse cursor speed is active.
    var isAnyFeatureActive: Bool {
        (isEnabled && (hasAnyGestureEnabled || hasAnyEnabledCustomGesture || headphoneClickSoundEnabled)) || magicMouseCursorSpeedEnabled
    }

    init(
        defaults: UserDefaults = .standard,
        cursorSpeedController: (any CursorSpeedControlling)? = nil,
        mouseActivityMonitor: (any MouseActivityMonitoring)? = nil
    ) {
        self.defaults = defaults
        let speedController = cursorSpeedController ?? SystemCursorSpeedController()
        self.magicMouseSpeedManager = MagicMouseSpeedManager(
            controller: speedController,
            monitor: mouseActivityMonitor,
            defaults: defaults
        )

        func boolOrDefault(_ key: String, _ fallback: Bool) -> Bool {
            if defaults.object(forKey: key) == nil {
                return fallback
            }
            return defaults.bool(forKey: key)
        }

        let initialEnabled = boolOrDefault("isEnabled", true)
        let initialAllowTrackpad = boolOrDefault("allowTrackpadForTesting", false)
        let initialNaturalSwipe = boolOrDefault("naturalSwipeDirection", true)
        let initialGesturePreview = boolOrDefault("gesturePreviewEnabled", true)
        let initialHeadphoneClickSound = boolOrDefault("headphoneClickSoundEnabled", false)
        let rawClickSoundStyle = defaults.string(forKey: "headphoneClickSoundStyle") ?? ClickSoundStyle.softTick.rawValue
        let initialClickSoundStyle = ClickSoundStyle(rawValue: rawClickSoundStyle) ?? .softTick
        let initialClickSoundVolume: Double
        if defaults.object(forKey: "headphoneClickSoundVolume") != nil {
            let raw = defaults.double(forKey: "headphoneClickSoundVolume")
            initialClickSoundVolume = raw.isFinite
                ? min(max(raw, ClickSoundService.volumeRange.lowerBound), ClickSoundService.volumeRange.upperBound)
                : ClickSoundService.defaultVolume
        } else {
            initialClickSoundVolume = ClickSoundService.defaultVolume
        }
        let rawSensitivity = defaults.string(forKey: "sensitivity") ?? SensitivityPreset.balanced.rawValue
        let initialSensitivity = SensitivityPreset(rawValue: rawSensitivity) ?? .balanced

        let initial3FTapMiddle = boolOrDefault("threeFingerTapMiddleClick", true)
        let initial3FClickMiddle = boolOrDefault("threeFingerClickMiddleClick", true)
        let initialCenterClick = boolOrDefault("singleFingerCenterClick", false)

        let initial1FSideClick = boolOrDefault("singleFingerSideClick", false)
        let storedSideSplit = defaults.object(forKey: "sideClickSplit") != nil
            ? SideClickSplitPreset(rawValue: defaults.double(forKey: "sideClickSplit")) ?? .ergonomic56
            : .ergonomic56
        let stored1FTap = boolOrDefault("singleFingerTapToClick", true)
        let initial1FTap = stored1FTap && !initial1FSideClick
        if stored1FTap && initial1FSideClick {
            defaults.set(false, forKey: "singleFingerTapToClick")
        }
        let initial2FTap = boolOrDefault("twoFingerTapRightClick", true)

        let initial2FSwipe = boolOrDefault("twoFingerSwipeNavigation", true)
        let initial2FLeftDrag = boolOrDefault("twoFingerLeftDrag", true)
        let initial3FSpaces = boolOrDefault("threeFingerSwipeSpaces", true)
        let initial3FMission = boolOrDefault("threeFingerSwipeUpMissionControl", true)
        let initial3FExpose = boolOrDefault("threeFingerSwipeDownAppExpose", true)

        let initial2FPinch = boolOrDefault("twoFingerPinchZoom", true)
        let initial3FPinch = boolOrDefault("threeFingerPinchDesktopApps", true)

        let initialActionOverrides = Self.loadActionOverrides(from: defaults)
        let initialCustomGestures = CustomGestureStore.load(from: defaults)

        let initialMagicMouseSpeedEnabled = boolOrDefault("magicMouseCursorSpeedEnabled", false)
        let storedMagicMouseSpeed: Double
        if defaults.object(forKey: "magicMouseCursorSpeed") != nil {
            let raw = defaults.double(forKey: "magicMouseCursorSpeed")
            storedMagicMouseSpeed = SystemCursorSpeedController.normalizeSpeed(raw)
        } else {
            storedMagicMouseSpeed = SystemCursorSpeedController.defaultSpeed
        }

        self.isEnabled = initialEnabled
        self.allowTrackpadForTesting = initialAllowTrackpad
        self.naturalSwipeDirection = initialNaturalSwipe
        self.gesturePreviewEnabled = initialGesturePreview
        self.headphoneClickSoundEnabled = initialHeadphoneClickSound
        self.headphoneClickSoundStyle = initialClickSoundStyle
        self.headphoneClickSoundVolume = initialClickSoundVolume
        self.sensitivity = initialSensitivity
        self.magicMouseCursorSpeedEnabled = initialMagicMouseSpeedEnabled
        self.magicMouseCursorSpeed = storedMagicMouseSpeed
        self.threeFingerTapMiddleClick = initial3FTapMiddle
        self.threeFingerClickMiddleClick = initial3FClickMiddle
        self.singleFingerCenterClick = initialCenterClick
        self.singleFingerTapToClick = initial1FTap
        self.singleFingerSideClick = initial1FSideClick
        self.sideClickSplit = storedSideSplit
        self.twoFingerTapRightClick = initial2FTap
        self.twoFingerSwipeNavigation = initial2FSwipe
        self.twoFingerLeftDrag = initial2FLeftDrag
        self.threeFingerSwipeSpaces = initial3FSpaces
        self.threeFingerSwipeUpMissionControl = initial3FMission
        self.threeFingerSwipeDownAppExpose = initial3FExpose
        self.twoFingerPinchZoom = initial2FPinch
        self.threeFingerPinchDesktopApps = initial3FPinch
        self.actionOverrides = initialActionOverrides
        self.customGestures = initialCustomGestures
        let rawLanguage = defaults.string(forKey: "appLanguage") ?? AppLanguage.system.rawValue
        let initialAppLanguage = AppLanguage(rawValue: rawLanguage) ?? .system
        AppLanguage.setActiveLanguage(initialAppLanguage)
        self.appLanguage = initialAppLanguage
        self.hasCompletedOnboarding = boolOrDefault("hasCompletedOnboarding", false)

        let initialSnapshot = SettingsSnapshot(
            isEnabled: initialEnabled,
            allowTrackpadForTesting: initialAllowTrackpad,
            naturalSwipeDirection: initialNaturalSwipe,
            headphoneClickSoundEnabled: initialHeadphoneClickSound,
            headphoneClickSoundStyle: initialClickSoundStyle,
            headphoneClickSoundVolume: initialClickSoundVolume,
            sensitivity: initialSensitivity,
            threeFingerTapMiddleClick: initial3FTapMiddle,
            threeFingerClickMiddleClick: initial3FClickMiddle,
            singleFingerCenterClick: initialCenterClick,
            singleFingerTapToClick: initial1FTap,
            singleFingerSideClick: initial1FSideClick,
            sideClickRightThresholdX: storedSideSplit.thresholdX,
            twoFingerTapRightClick: initial2FTap,
            magicMouseCursorSpeedEnabled: initialMagicMouseSpeedEnabled,
            magicMouseCursorSpeed: storedMagicMouseSpeed,
            twoFingerSwipeNavigation: initial2FSwipe,
            twoFingerLeftDrag: initial2FLeftDrag,
            threeFingerSwipeSpaces: initial3FSpaces,
            threeFingerSwipeUpMissionControl: initial3FMission,
            threeFingerSwipeDownAppExpose: initial3FExpose,
            twoFingerPinchZoom: initial2FPinch,
            threeFingerPinchDesktopApps: initial3FPinch,
            actionOverrides: initialActionOverrides,
            customGestures: initialCustomGestures
        )
        self.snapshotLock = OSAllocatedUnfairLock(initialState: initialSnapshot)
        self.launchAtLogin = (SMAppService.mainApp.status == .enabled)
        self.magicMouseSpeedManager.onStateChanged = { [weak self] in
            self?.syncCursorSpeedState()
        }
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

    func startCursorSpeedManagement() {
        magicMouseSpeedManager.start(
            isEnabled: magicMouseCursorSpeedEnabled,
            targetSpeed: magicMouseCursorSpeed
        )
        syncCursorSpeedState()
    }

    func stopCursorSpeedManagement() {
        magicMouseSpeedManager.stop()
        syncCursorSpeedState()
    }

    func setMagicMouseCursorSpeedEnabled(_ enabled: Bool) {
        magicMouseCursorSpeedEnabled = enabled
        defaults.set(enabled, forKey: "magicMouseCursorSpeedEnabled")
        magicMouseSpeedManager.update(
            isEnabled: enabled,
            targetSpeed: magicMouseCursorSpeed
        )
        syncSnapshot()
        syncCursorSpeedState()
    }

    func setMagicMouseCursorSpeed(_ speed: Double, persist: Bool = true) {
        let boundedSpeed = SystemCursorSpeedController.normalizeSpeed(speed)
        magicMouseCursorSpeed = boundedSpeed
        if persist {
            defaults.set(boundedSpeed, forKey: "magicMouseCursorSpeed")
        }
        magicMouseSpeedManager.update(
            isEnabled: magicMouseCursorSpeedEnabled,
            targetSpeed: boundedSpeed
        )
        syncSnapshot()
        syncCursorSpeedState()
    }

    func resetMagicMouseCursorSpeed() {
        setMagicMouseCursorSpeed(SystemCursorSpeedController.defaultSpeed, persist: true)
    }

    func stepMagicMouseCursorSpeed(by delta: Double) {
        let stepped = SystemCursorSpeedController.normalizeSpeed(magicMouseCursorSpeed + delta)
        setMagicMouseCursorSpeed(stepped, persist: true)
    }

    func disableAllGesturesForSpeedOnlyMode() {
        isBatchUpdating = true
        defer {
            isBatchUpdating = false
            syncSnapshot()
        }
        threeFingerTapMiddleClick = false
        threeFingerClickMiddleClick = false
        singleFingerCenterClick = false
        singleFingerTapToClick = false
        singleFingerSideClick = false
        twoFingerTapRightClick = false
        twoFingerSwipeNavigation = false
        twoFingerLeftDrag = false
        threeFingerSwipeSpaces = false
        threeFingerSwipeUpMissionControl = false
        threeFingerSwipeDownAppExpose = false
        twoFingerPinchZoom = false
        threeFingerPinchDesktopApps = false
        headphoneClickSoundEnabled = false
    }

    private func syncCursorSpeedState() {
        isMagicMouseCursorSpeedApplied = magicMouseSpeedManager.isOverrideApplied
        isOtherMouseActive = (magicMouseSpeedManager.activeMouseKind == .otherMouse)
        cursorTrackingSpeedError = magicMouseSpeedManager.lastError
    }

    func action(for gesture: RecognizedGesture) -> GestureAction {
        actionOverrides[gesture] ?? gesture.defaultAction ?? .disabled
    }

    func isActionCustomized(for gesture: RecognizedGesture) -> Bool {
        actionOverrides[gesture] != nil
    }

    var hasAnyCustomAction: Bool {
        !actionOverrides.isEmpty
    }

    func setAction(_ action: GestureAction, for gesture: RecognizedGesture) {
        if action == gesture.defaultAction {
            actionOverrides.removeValue(forKey: gesture)
        } else {
            actionOverrides[gesture] = action
        }
        persistActionOverrides()
        syncSnapshot()
    }

    func resetAction(for gesture: RecognizedGesture) {
        guard actionOverrides.removeValue(forKey: gesture) != nil else { return }
        persistActionOverrides()
        syncSnapshot()
    }

    func resetAllActions() {
        guard !actionOverrides.isEmpty else { return }
        actionOverrides.removeAll()
        persistActionOverrides()
        syncSnapshot()
    }

    // MARK: - Custom Gesture CRUD

    func addCustomGesture(_ gesture: CustomGesture) {
        customGestures.insert(gesture, at: 0)
        CustomGestureStore.save(customGestures, to: defaults)
        syncSnapshot()
    }

    func updateCustomGesture(_ gesture: CustomGesture) {
        guard let idx = customGestures.firstIndex(where: { $0.id == gesture.id }) else { return }
        customGestures[idx] = gesture
        CustomGestureStore.save(customGestures, to: defaults)
        syncSnapshot()
    }

    func toggleCustomGesture(id: UUID, isEnabled: Bool) {
        guard let idx = customGestures.firstIndex(where: { $0.id == id }) else { return }
        customGestures[idx].isEnabled = isEnabled
        CustomGestureStore.save(customGestures, to: defaults)
        syncSnapshot()
    }

    func setCustomGestureAction(_ action: GestureAction, for id: UUID) {
        guard let idx = customGestures.firstIndex(where: { $0.id == id }) else { return }
        customGestures[idx].action = action
        CustomGestureStore.save(customGestures, to: defaults)
        syncSnapshot()
    }

    func deleteCustomGesture(id: UUID) {
        customGestures.removeAll { $0.id == id }
        CustomGestureStore.save(customGestures, to: defaults)
        syncSnapshot()
    }

    func restoreRecommendedDefaults() {
        isBatchUpdating = true
        defer {
            isBatchUpdating = false
            syncSnapshot()
        }
        isEnabled = true
        allowTrackpadForTesting = false
        naturalSwipeDirection = true
        gesturePreviewEnabled = true
        headphoneClickSoundEnabled = false
        headphoneClickSoundStyle = .softTick
        headphoneClickSoundVolume = ClickSoundService.defaultVolume
        sensitivity = .balanced
        threeFingerTapMiddleClick = true
        threeFingerClickMiddleClick = true
        singleFingerCenterClick = false
        singleFingerTapToClick = true
        singleFingerSideClick = false
        sideClickSplit = .ergonomic56
        twoFingerTapRightClick = true
        twoFingerSwipeNavigation = true
        twoFingerLeftDrag = true
        threeFingerSwipeSpaces = true
        threeFingerSwipeUpMissionControl = true
        threeFingerSwipeDownAppExpose = true
        twoFingerPinchZoom = true
        threeFingerPinchDesktopApps = true
        resetAllActions()
    }

    nonisolated func currentSnapshot() -> SettingsSnapshot {
        snapshotLock.withLock { $0 }
    }

    private func save(_ key: String, _ value: Bool, oldValue: Bool) {
        guard value != oldValue else { return }
        defaults.set(value, forKey: key)
        syncSnapshotIfNeeded()
    }

    private func syncSnapshotIfNeeded() {
        guard !isBatchUpdating else { return }
        syncSnapshot()
    }

    private func syncSnapshot() {
        let updated = SettingsSnapshot(
            isEnabled: isEnabled,
            allowTrackpadForTesting: allowTrackpadForTesting,
            naturalSwipeDirection: naturalSwipeDirection,
            headphoneClickSoundEnabled: headphoneClickSoundEnabled,
            headphoneClickSoundStyle: headphoneClickSoundStyle,
            headphoneClickSoundVolume: headphoneClickSoundVolume,
            sensitivity: sensitivity,
            threeFingerTapMiddleClick: threeFingerTapMiddleClick,
            threeFingerClickMiddleClick: threeFingerClickMiddleClick,
            singleFingerCenterClick: singleFingerCenterClick,
            singleFingerTapToClick: singleFingerTapToClick,
            singleFingerSideClick: singleFingerSideClick,
            sideClickRightThresholdX: sideClickSplit.thresholdX,
            twoFingerTapRightClick: twoFingerTapRightClick,
            magicMouseCursorSpeedEnabled: magicMouseCursorSpeedEnabled,
            magicMouseCursorSpeed: magicMouseCursorSpeed,
            twoFingerSwipeNavigation: twoFingerSwipeNavigation,
            twoFingerLeftDrag: twoFingerLeftDrag,
            threeFingerSwipeSpaces: threeFingerSwipeSpaces,
            threeFingerSwipeUpMissionControl: threeFingerSwipeUpMissionControl,
            threeFingerSwipeDownAppExpose: threeFingerSwipeDownAppExpose,
            twoFingerPinchZoom: twoFingerPinchZoom,
            threeFingerPinchDesktopApps: threeFingerPinchDesktopApps,
            actionOverrides: actionOverrides,
            customGestures: customGestures
        )
        snapshotLock.withLock { $0 = updated }
    }

    private static let actionOverridesKey = "gestureActionOverrides"

    private static func loadActionOverrides(from defaults: UserDefaults) -> [RecognizedGesture: GestureAction] {
        guard let data = defaults.data(forKey: actionOverridesKey),
              let rawMap = try? JSONDecoder().decode([String: GestureAction].self, from: data)
        else {
            return [:]
        }
        var decoded: [RecognizedGesture: GestureAction] = [:]
        for (rawKey, value) in rawMap {
            if let gesture = RecognizedGesture(rawValue: rawKey), value != gesture.defaultAction {
                decoded[gesture] = value
            }
        }
        return decoded
    }

    private func persistActionOverrides() {
        if actionOverrides.isEmpty {
            defaults.removeObject(forKey: Self.actionOverridesKey)
            return
        }
        let rawMap = Dictionary(uniqueKeysWithValues: actionOverrides.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(rawMap) {
            defaults.set(data, forKey: Self.actionOverridesKey)
        }
    }
}
