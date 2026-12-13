import AppKit
import SwiftUI

struct OnboardingView: View {
    enum Step: Int, CaseIterable {
        case welcome = 0
        case accessibility = 1
        case tryIt = 2
    }

    @ObserveInjection private var forceRedraw
    @ObservedObject var settings: GestureSettings
    @ObservedObject var engine: GestureEngine
    let onFinish: (_ openSettings: Bool) -> Void

    @State private var currentStep: Step = .welcome
    @State private var hoveredTryPreview: GesturePreview?
    @State private var triedGestures: Set<String> = []

    var body: some View {
        ZStack {
            // Subtle ambient backdrop (macOS native vibrancy + soft radial highlight)
            Color(nsColor: .windowBackgroundColor)
                .ignoresSafeArea()

            RadialGradient(
                colors: [
                    ambientAccentColor.opacity(0.14),
                    ambientAccentColor.opacity(0.03),
                    Color.clear
                ],
                center: UnitPoint(x: 0.5, y: 0.08),
                startRadius: 20,
                endRadius: 340
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.35), value: currentStep)
            .animation(.easeInOut(duration: 0.35), value: engine.isAccessibilityGranted)

            VStack(spacing: 0) {
                // Main content area (generous top margin clears traffic lights)
                Group {
                    switch currentStep {
                    case .welcome:
                        welcomeStep
                    case .accessibility:
                        accessibilityStep
                    case .tryIt:
                        tryItStep
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 36)
                .padding(.top, 38)
                .padding(.bottom, 16)

                // Clean floating footer (no heavy opaque bar)
                footerBar
                    .padding(.horizontal, 28)
                    .padding(.bottom, 20)
                    .padding(.top, 8)
            }
        }
        .frame(width: 620, height: 460)
        .environment(\.locale, settings.appLanguage.locale)
        .onAppear {
            engine.isVisualizerVisible = true
        }
        .onChange(of: engine.lastRecognizedGesture?.id) { _, _ in
            guard let gesture = engine.lastRecognizedGesture?.gesture else { return }
            switch gesture {
            case .tapLeftClick, .sideClickLeft:
                triedGestures.insert("tap1")
            case .tapRightClick, .sideClickRight:
                triedGestures.insert("tap2")
            case .tapMiddleClick, .clickThreeFingerMiddle, .clickCenterMiddle:
                triedGestures.insert("tap3")
            case .swipe2FBack, .swipe2FForward, .swipe3FSpaceLeft, .swipe3FSpaceRight,
                 .swipe3FMissionControl, .swipe3FAppExpose:
                triedGestures.insert("swipe")
            default:
                break
            }
        }
        .enableInjection()
    }

    private var ambientAccentColor: Color {
        switch currentStep {
        case .welcome:
            return .accentColor
        case .accessibility:
            return engine.isAccessibilityGranted ? .green : .orange
        case .tryIt:
            return .accentColor
        }
    }

    // MARK: - Step 1: Welcome (Spacious Hero + 3 Side-by-Side Glass Tiles)
    private var welcomeStep: some View {
        VStack(spacing: 26) {
            Spacer(minLength: 0)

            // Hero icon + title
            VStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.accentColor.opacity(0.95),
                                    Color.accentColor.opacity(0.70)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 68, height: 68)
                        .shadow(color: Color.accentColor.opacity(0.32), radius: 16, x: 0, y: 8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                        )

                    Image(systemName: "computermouse.fill")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(.white)
                }

                HStack(spacing: 8) {
                    Text("Chào mừng đến với Magi")
                        .font(.system(size: 24, weight: .bold, design: .rounded))

                    if let badge = AppEnvironment.current.badgeTitle {
                        Text(badge)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.orange.opacity(0.16)))
                    }
                }

                Text("Mở khóa cử chỉ đa điểm, tốc độ con trỏ và hiển thị pin cho Apple Magic Mouse.")
                    .font(.system(size: 13.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }

            // 3 compact side-by-side feature tiles
            HStack(spacing: 12) {
                OnboardingHighlightTile(
                    icon: "hand.tap.fill",
                    tint: .blue,
                    title: "Cử chỉ đa điểm",
                    detail: "Chạm 1–3 ngón, vuốt Spaces & thu phóng"
                )

                OnboardingHighlightTile(
                    icon: "gauge.with.dots.needle.67percent",
                    tint: .purple,
                    title: "Con trỏ & Pin",
                    detail: "Tốc độ riêng & xem % pin trực tiếp"
                )

                OnboardingHighlightTile(
                    icon: "headphones",
                    tint: .green,
                    title: "Click tai nghe",
                    detail: "Tiếng click êm, tự tắt khi dùng loa ngoài"
                )
            }

            // Lightweight inline launch-at-login toggle
            Toggle(
                "Tự mở Magi khi đăng nhập macOS",
                isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { settings.setLaunchAtLogin($0) }
                )
            )
            .toggleStyle(.checkbox)
            .font(.system(size: 12.5))
            .foregroundStyle(.secondary)

            Spacer(minLength: 0)
        }
    }

    // MARK: - Step 2: Accessibility (Focused, High-Trust, Balanced)
    private var accessibilityStep: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 0)

            ZStack {
                Circle()
                    .fill(
                        (engine.isAccessibilityGranted ? Color.green : Color.orange)
                            .opacity(0.15)
                    )
                    .frame(width: 76, height: 76)

                Circle()
                    .strokeBorder(
                        (engine.isAccessibilityGranted ? Color.green : Color.orange)
                            .opacity(0.32),
                        lineWidth: 1.5
                    )
                    .frame(width: 76, height: 76)

                Image(
                    systemName: engine.isAccessibilityGranted
                        ? "checkmark.shield.fill"
                        : "hand.raised.shield.fill"
                )
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(engine.isAccessibilityGranted ? .green : .orange)
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: engine.isAccessibilityGranted)

            VStack(spacing: 8) {
                Text(engine.isAccessibilityGranted ? "Đã cấp quyền Trợ năng" : "Cấp quyền Trợ năng")
                    .font(.system(size: 22, weight: .bold, design: .rounded))

                if engine.isAccessibilityGranted {
                    Text("Magi đã sẵn sàng nhận diện cử chỉ đa điểm và gửi thao tác chuột trên máy Mac của bạn.")
                        .font(.system(size: 13.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                } else {
                    Text("Magi cần quyền Trợ năng để gửi nhấp giữa, phím tắt điều hướng và tránh xung đột giữa chạm và thu phóng.")
                        .font(.system(size: 13.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 440)
                }
            }

            if engine.isAccessibilityGranted {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Trạng thái: Đang hoạt động")
                        .font(.system(size: 13, weight: .medium))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(
                    Capsule()
                        .fill(Color.green.opacity(0.12))
                        .overlay(Capsule().strokeBorder(Color.green.opacity(0.28), lineWidth: 0.75))
                )
            } else {
                VStack(spacing: 14) {
                    Button {
                        engine.requestAccessibility()
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "gearshape.fill")
                            Text("Mở Cài đặt Trợ năng…")
                                .fontWeight(.medium)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    // Compact 2-step guide pill
                    HStack(spacing: 10) {
                        stepBadge(number: "1", text: "Bấm nút trên")
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.tertiary)
                        stepBadge(number: "2", text: "Bật \(AppEnvironment.current.displayName)")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(Color.primary.opacity(0.045))
                    )
                }
            }

            HStack(spacing: 5) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10))
                Text("Hoàn toàn cục bộ trên máy Mac — không thu thập hay gửi dữ liệu.")
                    .font(.system(size: 11.5))
            }
            .foregroundStyle(.tertiary)
            .padding(.top, 4)

            Spacer(minLength: 0)
        }
    }

    private func stepBadge(number: String, text: LocalizedStringKey) -> some View {
        HStack(spacing: 5) {
            Text(number)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 16, height: 16)
                .background(Circle().fill(Color.accentColor.opacity(0.85)))
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Step 3: Live Magic Mouse Playground (1:1 Stage + Interactive Checklist)
    private var tryItStep: some View {
        HStack(spacing: 28) {
            // Left: Crisp 1:1 Magic Mouse Stage (zero clipping)
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                    )

                TouchVisualizerView(
                    model: engine.visualizerModel,
                    showCenterZone: settings.singleFingerCenterClick,
                    showSideClickZones: settings.singleFingerSideClick,
                    sideClickSplitRatio: CGFloat(settings.sideClickSplit.rawValue),
                    isEnabled: settings.isEnabled,
                    preview: hoveredTryPreview
                )
                .padding(.vertical, 14)
            }
            .frame(width: 226)

            // Right: Device Status + Interactive Gesture Checklist
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Thử ngay trên chuột")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                    Text("Đặt ngón tay lên mặt chuột hoặc rê vào từng mục để xem minh họa.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // Device + Battery strip
                HStack(spacing: 8) {
                    Circle()
                        .fill(engine.hasActiveTargetDevice ? Color.green : Color.secondary.opacity(0.45))
                        .frame(width: 7, height: 7)

                    Text(connectedDeviceTitle)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 4)

                    if let battery = engine.magicMouseBatteryLevel {
                        BatteryBadgeView(level: battery, style: .horizontal)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )

                // Interactive try-it checklist (lights up when performed, previews on hover)
                VStack(spacing: 6) {
                    OnboardingTryRow(
                        title: "Chạm 1 ngón",
                        actionText: "Nhấp trái",
                        isCompleted: triedGestures.contains("tap1"),
                        onHover: { hoveredTryPreview = $0 ? .oneFingerLeftClick : nil }
                    )
                    OnboardingTryRow(
                        title: "Chạm 2 ngón",
                        actionText: "Nhấp phải",
                        isCompleted: triedGestures.contains("tap2"),
                        onHover: { hoveredTryPreview = $0 ? .twoFingerRightClick : nil }
                    )
                    OnboardingTryRow(
                        title: "Chạm / bấm 3 ngón",
                        actionText: "Nhấp giữa",
                        isCompleted: triedGestures.contains("tap3"),
                        onHover: { hoveredTryPreview = $0 ? .threeFingerMiddleTap : nil }
                    )
                    OnboardingTryRow(
                        title: "Vuốt 3 ngón",
                        actionText: "Đổi Desktop",
                        isCompleted: triedGestures.contains("swipe"),
                        onHover: { hoveredTryPreview = $0 ? .threeFingerSpaces : nil }
                    )
                }

                if engine.connectedMagicMice.isEmpty {
                    Toggle("Thử tạm bằng Trackpad tích hợp", isOn: $settings.allowTrackpadForTesting)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Floating Footer Bar
    private var footerBar: some View {
        HStack {
            if currentStep == .welcome {
                Button("Bỏ qua") {
                    completeOnboarding(openSettings: false)
                }
                .buttonStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
            } else {
                Button {
                    if let prev = Step(rawValue: currentStep.rawValue - 1) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            currentStep = prev
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Quay lại")
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
            }

            Spacer()

            // Minimal step indicator dots
            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.rawValue) { step in
                    Capsule()
                        .fill(step == currentStep ? Color.accentColor : Color.primary.opacity(0.16))
                        .frame(width: step == currentStep ? 20 : 6, height: 6)
                        .animation(.spring(response: 0.3, dampingFraction: 0.78), value: currentStep)
                }
            }

            Spacer()

            switch currentStep {
            case .welcome:
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        currentStep = .accessibility
                    }
                } label: {
                    Text("Tiếp tục")
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)

            case .accessibility:
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        currentStep = .tryIt
                    }
                } label: {
                    Text(engine.isAccessibilityGranted ? "Tiếp tục" : "Để sau")
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)

            case .tryIt:
                HStack(spacing: 8) {
                    Button("Cài đặt") {
                        completeOnboarding(openSettings: true)
                    }
                    .controlSize(.regular)

                    Button {
                        completeOnboarding(openSettings: false)
                    } label: {
                        Text("Hoàn tất")
                            .padding(.horizontal, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
                }
            }
        }
    }

    private func completeOnboarding(openSettings: Bool) {
        settings.hasCompletedOnboarding = true
        onFinish(openSettings)
    }

    private var connectedDeviceTitle: LocalizedStringKey {
        if let mouse = engine.connectedMagicMice.first {
            return "\(mouse.name)"
        }
        if settings.allowTrackpadForTesting && !engine.connectedDevices.isEmpty {
            return "Đang thử với Trackpad"
        }
        return "Chưa phát hiện Magic Mouse"
    }
}

private struct OnboardingHighlightTile: View {
    let icon: String
    let tint: Color
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(tint.opacity(0.14))
                    .frame(width: 32, height: 32)

                Image(systemName: icon)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(tint)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.6)
                )
        )
    }
}

private struct OnboardingTryRow: View {
    let title: LocalizedStringKey
    let actionText: LocalizedStringKey
    let isCompleted: Bool
    let onHover: (Bool) -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(isCompleted ? .green : .secondary.opacity(0.5))

            Text(title)
                .font(.system(size: 12.5, weight: .medium))

            Spacer()

            Text(actionText)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7.5)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(
                    isCompleted
                        ? Color.green.opacity(0.09)
                        : (isHovered ? Color.primary.opacity(0.06) : Color.primary.opacity(0.03))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(
                            isCompleted ? Color.green.opacity(0.25) : Color.primary.opacity(0.05),
                            lineWidth: 0.5
                        )
                )
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
            onHover(hovering)
        }
        .animation(.easeInOut(duration: 0.16), value: isCompleted)
    }
}


