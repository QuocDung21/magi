import SwiftUI

enum GesturePreview: Equatable {
    case oneFingerLeftClick
    case twoFingerRightClick
    case twoFingerLeftDrag
    case threeFingerMiddleTap
    case threeFingerMiddlePress
    case centerMiddleClick
    case sideClickZones
    case twoFingerNavigation
    case threeFingerSpaces
    case missionControl
    case appExpose
    case twoFingerZoom
    case threeFingerDesktop
    case pointerMovement
    case trackpadTesting

    enum Motion {
        case tap
        case press
        case drag
        case sideClick
        case horizontalSwipe
        case verticalSwipeUp
        case verticalSwipeDown
        case pinch
        case pointerMovement
    }

    var title: LocalizedStringKey {
        switch self {
        case .oneFingerLeftClick: "Chạm 1 ngón → Nhấp trái"
        case .twoFingerRightClick: "Chạm 2 ngón → Nhấp phải"
        case .twoFingerLeftDrag: "Giữ 2 ngón → Kéo chuột trái"
        case .threeFingerMiddleTap: "Chạm 3 ngón → Nhấp giữa"
        case .threeFingerMiddlePress: "Bấm 3 ngón → Nhấp giữa (giữ và kéo)"
        case .centerMiddleClick: "Bấm 1 ngón ở vùng giữa → Nhấp giữa"
        case .sideClickZones: "Chạm 1 ngón theo vùng trái/phải"
        case .twoFingerNavigation: "Vuốt 2 ngón trái/phải → Quay lại/tiến tới"
        case .threeFingerSpaces: "Vuốt 3 ngón trái/phải → Chuyển Desktop"
        case .missionControl: "Vuốt 3 ngón lên → Mission Control"
        case .appExpose: "Vuốt 3 ngón xuống → App Exposé"
        case .twoFingerZoom: "Chụm/mở 2 ngón → Thu nhỏ/phóng to"
        case .threeFingerDesktop: "Chụm/mở 3 ngón → Launchpad/Hiện Desktop"
        case .pointerMovement: "Tốc độ con trỏ"
        case .trackpadTesting: "Cho phép thử trên trackpad"
        }
    }

    var fingerPositions: [CGFloat] {
        switch self {
        case .oneFingerLeftClick, .centerMiddleClick, .sideClickZones:
            [0.5]
        case .twoFingerRightClick, .twoFingerLeftDrag, .twoFingerNavigation, .twoFingerZoom:
            [0.39, 0.61]
        case .threeFingerMiddleTap, .threeFingerMiddlePress, .threeFingerSpaces,
             .missionControl, .appExpose, .threeFingerDesktop:
            [0.28, 0.5, 0.72]
        case .trackpadTesting:
            [0.39, 0.61]
        case .pointerMovement:
            []
        }
    }

    var motion: Motion {
        switch self {
        case .oneFingerLeftClick, .twoFingerRightClick, .threeFingerMiddleTap:
            .tap
        case .threeFingerMiddlePress, .centerMiddleClick:
            .press
        case .twoFingerLeftDrag:
            .drag
        case .sideClickZones:
            .sideClick
        case .twoFingerNavigation, .threeFingerSpaces, .trackpadTesting:
            .horizontalSwipe
        case .missionControl:
            .verticalSwipeUp
        case .appExpose:
            .verticalSwipeDown
        case .twoFingerZoom, .threeFingerDesktop:
            .pinch
        case .pointerMovement:
            .pointerMovement
        }
    }

    func fingerScale(at progress: Double) -> CGFloat {
        switch motion {
        case .tap, .press:
            0.80 + 0.20 * CGFloat(0.5 + 0.5 * sin(progress * 2 * .pi))
        default:
            1
        }
    }

    func position(ofFingerAt index: Int, progress: Double) -> CGPoint {
        let wave = CGFloat(sin(progress * 2 * .pi))
        switch motion {
        case .tap, .press:
            return CGPoint(x: fingerPositions[index], y: 0.34)
        case .drag:
            let dx = 0.08 * wave
            let dy = 0.05 * CGFloat(cos(progress * 2 * .pi))
            return CGPoint(x: fingerPositions[index] + dx, y: 0.34 + dy)
        case .sideClick:
            return CGPoint(x: 0.53 + 0.22 * wave, y: 0.34)
        case .horizontalSwipe:
            return CGPoint(x: fingerPositions[index] + 0.14 * wave, y: 0.34)
        case .verticalSwipeUp:
            return CGPoint(x: fingerPositions[index], y: 0.36 - 0.13 * wave)
        case .verticalSwipeDown:
            return CGPoint(x: fingerPositions[index], y: 0.34 + 0.13 * wave)
        case .pinch:
            let spread = 0.62 + 1.45 * (0.5 + 0.5 * wave)
            return CGPoint(x: 0.5 + (fingerPositions[index] - 0.5) * spread, y: 0.34)
        case .pointerMovement:
            return CGPoint(x: 0.5 + 0.24 * wave, y: 0.34)
        }
    }

    var showsCenterZone: Bool {
        self == .centerMiddleClick
    }

    var showsSideClickZones: Bool {
        self == .sideClickZones
    }
}

struct TouchVisualizerView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var model: TouchVisualizerModel

    let showCenterZone: Bool
    let showSideClickZones: Bool
    var sideClickSplitRatio: CGFloat = CGFloat(GestureEngine.sideClickRightThresholdX)
    let isEnabled: Bool
    var preview: GesturePreview? = nil

    private var touches: [TouchPointSnapshot] { model.liveTouches }
    private var deviceName: String? { model.activeDeviceName }
    private var isDark: Bool { colorScheme == .dark }
    private let mouseShape = RoundedRectangle(cornerRadius: 58, style: .continuous)
    private let innerShellShape = RoundedRectangle(cornerRadius: 56, style: .continuous)

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                // 1-4. Static Magic Mouse chassis & glossy shell (rasterized off-screen once to reduce GPU cost)
                ZStack {
                    mouseShape
                        .fill(
                            LinearGradient(
                                colors: isDark
                                    ? [Color(white: 0.32), Color(white: 0.18)]
                                    : [Color(white: 0.86), Color(white: 0.76)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .shadow(color: Color.black.opacity(isDark ? 0.45 : 0.14), radius: 12, x: 0, y: 7)
                        .shadow(color: Color.black.opacity(isDark ? 0.28 : 0.06), radius: 2, x: 0, y: 1)

                    innerShellShape
                        .fill(
                            LinearGradient(
                                colors: isDark
                                    ? [Color(white: 0.19), Color(white: 0.13), Color(white: 0.11)]
                                    : [Color(white: 1.0), Color(white: 0.975), Color(white: 0.945)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .padding(2)

                    innerShellShape
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.white.opacity(isDark ? 0.08 : 0.55), location: 0.0),
                                    .init(color: Color.clear, location: 0.36)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .padding(2)

                    innerShellShape
                        .strokeBorder(
                            LinearGradient(
                                colors: isDark
                                    ? [Color.white.opacity(0.20), Color.white.opacity(0.05)]
                                    : [Color.white.opacity(0.95), Color.black.opacity(0.06)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.75
                        )
                        .padding(2)
                }
                .drawingGroup()

                // 5. Interactive touch surface layer
                GeometryReader { proxy in
                    let w = proxy.size.width
                    let h = proxy.size.height
                    let activePreview = touches.isEmpty ? preview : nil
                    let displayCenterZone = activePreview?.showsCenterZone ?? showCenterZone
                    let displaySideClickZones = activePreview?.showsSideClickZones ?? showSideClickZones

                    // Optional L/R side-click zones cleanly seated in upper touch surface above Apple logo
                    if displaySideClickZones {
                        let zoneWidth = w - 10
                        let zoneHeight = h * 0.65
                        let leftRatio = sideClickSplitRatio

                        HStack(spacing: 0) {
                            sideClickZone("L")
                                .frame(width: zoneWidth * leftRatio)
                            Rectangle()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color.accentColor.opacity(0.08),
                                            Color.accentColor.opacity(0.45),
                                            Color.accentColor.opacity(0.08)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(width: 1)
                            sideClickZone("R")
                                .frame(width: max(zoneWidth * (1 - leftRatio) - 1, 0))
                        }
                        .frame(width: zoneWidth, height: zoneHeight)
                        .clipShape(
                            UnevenRoundedRectangle(
                                topLeadingRadius: 50,
                                bottomLeadingRadius: 26,
                                bottomTrailingRadius: 26,
                                topTrailingRadius: 50,
                                style: .continuous
                            )
                        )
                        .overlay(
                            UnevenRoundedRectangle(
                                topLeadingRadius: 50,
                                bottomLeadingRadius: 26,
                                bottomTrailingRadius: 26,
                                topTrailingRadius: 50,
                                style: .continuous
                            )
                            .strokeBorder(Color.accentColor.opacity(0.16), lineWidth: 0.75)
                        )
                        .position(x: w * 0.5, y: zoneHeight * 0.5 + 5)
                    }

                    // Optional center middle-click zone
                    if displayCenterZone {
                        let zoneWidth = w * (0.62 - 0.38)
                        let zoneHeight = h * 0.50
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.accentColor.opacity(0.10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(
                                        Color.accentColor.opacity(0.42),
                                        style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                                    )
                            )
                            .frame(width: zoneWidth, height: zoneHeight)
                            .position(x: w * 0.5, y: h * 0.35)
                    }

                    // Subtle Apple logo seated cleanly below the touch zone in the palm area
                    Image(systemName: "apple.logo")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.13))
                        .position(x: w * 0.5, y: h * 0.82)

                    if let activePreview {
                        GestureAnimationPreview(preview: activePreview)
                            .frame(width: w, height: h)
                    }

                    // Live finger contacts (x: 0..1 left-to-right, y: 0..1 bottom-to-top)
                    ForEach(touches) { touch in
                        let posX = CGFloat(touch.x) * (w - 26) + 13
                        let posY = (1.0 - CGFloat(touch.y)) * (h - 28) + 14
                        let diameter = CGFloat(min(max(touch.size * 18 + 16, 18), 32))

                        ZStack {
                            Circle()
                                .fill(isEnabled ? Color.accentColor.opacity(0.24) : Color.secondary.opacity(0.22))
                                .frame(width: diameter + 12, height: diameter + 12)

                            Circle()
                                .fill(isEnabled ? Color.accentColor : Color.secondary)
                                .frame(width: diameter, height: diameter)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
                                )
                                .shadow(color: (isEnabled ? Color.accentColor : Color.secondary).opacity(0.4), radius: 5)
                        }
                        .position(x: posX, y: posY)
                    }
                }
                .padding(2)
                .clipShape(innerShellShape)
                .animation(.easeInOut(duration: 0.15), value: preview)
            }
            .frame(width: 138, height: 228)

            // Status pill with stable height so hover previews don't cause layout jump
            HStack(spacing: 6) {
                Circle()
                    .fill(touches.isEmpty ? (preview != nil ? Color.accentColor.opacity(0.75) : Color.secondary.opacity(0.45)) : Color.accentColor)
                    .frame(width: 6, height: 6)
                if let preview, touches.isEmpty {
                    Text(preview.title)
                        .font(.caption)
                        .foregroundStyle(.primary.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                } else if touches.isEmpty {
                    Text("Chưa chạm ngón tay")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    if touches.count == 1 {
                        Text("Đang chạm: 1 ngón")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                    } else {
                        Text("Đang chạm:")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                        Text(touches.count.formatted())
                            .font(.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(.primary)
                        Text("ngón")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(minHeight: 28)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(isDark ? 0.06 : 0.045))
            )
            .padding(.horizontal, 14)

            if let deviceName {
                HStack(spacing: 4) {
                    Image(systemName: "apple.logo")
                        .font(.caption2)
                    Text(deviceName)
                        .font(.caption2)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 14)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func sideClickZone(_ title: LocalizedStringKey) -> some View {
        VStack(spacing: 5) {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(Color.accentColor.opacity(0.85))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.accentColor.opacity(0.08))
    }
}

private struct GestureAnimationPreview: View {
    let preview: GesturePreview

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let cycleDuration = 1.6
            let progress = context.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: cycleDuration) / cycleDuration

            GeometryReader { proxy in
                ZStack {
                    if preview.fingerPositions.isEmpty {
                        let point = preview.position(ofFingerAt: 0, progress: progress)
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 14, height: 14)
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                            .shadow(color: Color.accentColor.opacity(0.4), radius: 4)
                            .position(
                                x: proxy.size.width * point.x,
                                y: proxy.size.height * point.y
                            )
                    } else {
                        ForEach(preview.fingerPositions.indices, id: \.self) { index in
                            let point = preview.position(ofFingerAt: index, progress: progress)
                            let scale = preview.fingerScale(at: progress)
                            ZStack {
                                if preview.motion == .tap || preview.motion == .press {
                                    Circle()
                                        .stroke(Color.accentColor.opacity(0.35 * (1.2 - scale)), lineWidth: 1.5)
                                        .frame(width: 28, height: 28)
                                        .scaleEffect(1.0 + (1.0 - scale) * 1.4)
                                }
                                Circle()
                                    .fill(Color.accentColor.opacity(0.24))
                                    .frame(width: 28, height: 28)
                                    .scaleEffect(scale)
                                Circle()
                                    .fill(Color.accentColor.opacity(0.92))
                                    .frame(width: 20, height: 20)
                                    .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                                    .scaleEffect(scale)
                            }
                            .position(
                                x: proxy.size.width * point.x,
                                y: proxy.size.height * point.y
                            )
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}
