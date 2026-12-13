import AppKit
import SwiftUI

struct MenuBarView: View {
    @ObserveInjection private var forceRedraw
    @ObservedObject var settings: GestureSettings
    @ObservedObject var engine: GestureEngine
    @ObservedObject var siblingMonitor: SiblingInstanceMonitor
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerSection
            deviceStatusCard

            if siblingMonitor.isSiblingRunning {
                siblingConflictBanner
            }

            if settings.requiresAccessibility && !engine.isAccessibilityGranted {
                accessibilityBanner
            }

            cursorSpeedCard

            gestureCategoriesCard

            if let last = engine.lastRecognizedGesture {
                lastGestureStrip(last.gesture)
            }

            footerSection
        }
        .padding(12)
        .frame(width: 306)
        .enableInjection()
    }

    // MARK: - Header
    private var headerSection: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        settings.isEnabled
                            ? Color.accentColor.opacity(0.18)
                            : Color.primary.opacity(0.07)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(
                                settings.isEnabled
                                    ? Color.accentColor.opacity(0.28)
                                    : Color.primary.opacity(0.08),
                                lineWidth: 0.75
                            )
                    )
                    .frame(width: 32, height: 32)

                Image(systemName: settings.isEnabled ? "computermouse.fill" : "computermouse")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(settings.isEnabled ? Color.accentColor : .secondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("Magi")
                        .font(.system(size: 14, weight: .semibold))

                    if let badge = AppEnvironment.current.badgeTitle {
                        Text(badge)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule()
                                    .fill(Color.orange.opacity(0.16))
                            )
                    }
                }

                HStack(spacing: 5) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 6, height: 6)

                    Text(headerStatusText)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            Toggle("", isOn: $settings.isEnabled)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Device & Battery Strip
    private var deviceStatusCard: some View {
        HStack(spacing: 8) {
            Image(systemName: deviceSymbolName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(engine.hasActiveTargetDevice ? .primary : .secondary)
                .frame(width: 16)

            Text(deviceTitleText)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(engine.hasActiveTargetDevice ? .primary : .secondary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 6)

            if settings.headphoneClickSoundEnabled && engine.clickSoundService.isHeadphoneOutputActive {
                Image(systemName: "headphones")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .help("Tiếng click tai nghe đang bật")
            }

            if let battery = engine.magicMouseBatteryLevel {
                BatteryBadgeView(level: battery, style: .horizontal)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                )
        )
    }

    // MARK: - Warning Banners
    private var siblingConflictBanner: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label("Đang chạy song song với \(siblingMonitor.siblingDisplayName)", systemImage: "exclamationmark.triangle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)

            Text("Chạy cùng lúc bản Dev và Release có thể gây nhân đôi thao tác chuột.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                siblingMonitor.terminateSibling()
            } label: {
                Text("Thoát \(siblingMonitor.siblingDisplayName)")
                    .font(.caption.weight(.medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.24), lineWidth: 0.5)
                )
        )
    }

    private var accessibilityBanner: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label("Cần cấp quyền Trợ năng", systemImage: "exclamationmark.shield.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)

            Text("Magi cần quyền Trợ năng để gửi thao tác nhấp giữa và phím tắt điều hướng.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                engine.requestAccessibility()
            } label: {
                Text("Mở cài đặt Trợ năng…")
                    .font(.caption.weight(.medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.24), lineWidth: 0.5)
                )
        )
    }

    // MARK: - Cursor Speed Quick Control Card
    private var cursorSpeedCard: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(settings.magicMouseCursorSpeedEnabled ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06))
                        .frame(width: 26, height: 26)

                    Image(systemName: "gauge.with.dots.needle.67percent")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(settings.magicMouseCursorSpeedEnabled ? Color.accentColor : .secondary)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("Tốc độ con trỏ")
                        .font(.system(size: 12.5, weight: .medium))
                    Text(cursorSpeedStatusSubtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Toggle(
                    "",
                    isOn: Binding(
                        get: { settings.magicMouseCursorSpeedEnabled },
                        set: { settings.setMagicMouseCursorSpeedEnabled($0) }
                    )
                )
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
            }

            if settings.magicMouseCursorSpeedEnabled {
                HStack(spacing: 8) {
                    Button {
                        settings.stepMagicMouseCursorSpeed(by: -SystemCursorSpeedController.stepIncrement)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .disabled(settings.magicMouseCursorSpeed <= SystemCursorSpeedController.range.lowerBound + 0.001)

                    Slider(
                        value: Binding(
                            get: { settings.magicMouseCursorSpeed },
                            set: { settings.setMagicMouseCursorSpeed($0, persist: false) }
                        ),
                        in: SystemCursorSpeedController.range,
                        step: SystemCursorSpeedController.stepIncrement,
                        onEditingChanged: { isEditing in
                            if !isEditing {
                                settings.setMagicMouseCursorSpeed(settings.magicMouseCursorSpeed, persist: true)
                            }
                        }
                    )
                    .controlSize(.mini)

                    Button {
                        settings.stepMagicMouseCursorSpeed(by: SystemCursorSpeedController.stepIncrement)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .disabled(settings.magicMouseCursorSpeed >= SystemCursorSpeedController.range.upperBound - 0.001)

                    Text(settings.magicMouseCursorSpeed.formatted(.number.precision(.fractionLength(1))))
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(
                            settings.magicMouseCursorSpeed > SystemCursorSpeedController.systemStandardMaxSpeed
                                ? Color.orange
                                : Color.primary
                        )
                        .frame(width: 26, alignment: .trailing)
                }
                .padding(.top, 1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                )
        )
    }

    private var cursorSpeedStatusSubtitle: LocalizedStringKey {
        guard settings.magicMouseCursorSpeedEnabled else {
            return "Tốc độ riêng, không cần quyền Trợ năng"
        }
        if settings.isMagicMouseCursorSpeedApplied {
            return "Đang áp dụng cho Magic Mouse"
        }
        if settings.isOtherMouseActive {
            return "Tạm khôi phục (đang dùng chuột khác)"
        }
        return "Chờ Magic Mouse kết nối"
    }

    // MARK: - Grouped Gesture Categories Card
    private var gestureCategoriesCard: some View {
        VStack(spacing: 0) {
            QuickCategoryToggleRow(
                icon: "computermouse.fill",
                title: "Nhấp giữa",
                subtitle: "Chạm hoặc bấm 3 ngón",
                isOn: $settings.isMiddleClickGroupEnabled
            )

            rowDivider

            QuickCategoryToggleRow(
                icon: "hand.tap.fill",
                title: "Chạm để nhấp",
                subtitle: "Chạm 1–2 ngón để nhấp",
                isOn: $settings.isTapToClickGroupEnabled
            )

            rowDivider

            QuickCategoryToggleRow(
                icon: "hand.draw.fill",
                title: "Vuốt nhiều ngón",
                subtitle: "Desktop, Mission Control, điều hướng",
                isOn: $settings.isSwipeGroupEnabled
            )

            rowDivider

            QuickCategoryToggleRow(
                icon: "arrow.up.left.and.arrow.down.right",
                title: "Chụm và mở ngón",
                subtitle: "Thu phóng, Launchpad, Hiện Desktop",
                isOn: $settings.isPinchGroupEnabled
            )
        }
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                )
        )
        .disabled(!settings.isEnabled)
        .opacity(settings.isEnabled ? 1.0 : 0.48)
    }

    private var rowDivider: some View {
        Divider()
            .opacity(0.5)
            .padding(.leading, 46)
            .padding(.trailing, 10)
    }

    // MARK: - Last Gesture Strip
    private func lastGestureStrip(_ gesture: RecognizedGesture) -> some View {
        HStack(spacing: 6) {
            Image(systemName: gesture.symbolName)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            Text(LocalizedStringKey(gesture.rawValue))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }

    // MARK: - Footer
    private var footerSection: some View {
        HStack(spacing: 8) {
            MenuBarFooterButton(
                title: "Cài đặt…",
                systemImage: "slider.horizontal.3",
                role: .normal,
                expand: true,
                action: onOpenSettings
            )

            MenuBarFooterButton(
                title: "Thoát",
                systemImage: "power",
                role: .destructive,
                expand: false
            ) {
                NSApplication.shared.terminate(nil)
            }
        }
    }

    // MARK: - Status Computed Helpers
    private var headerStatusText: LocalizedStringKey {
        if !settings.isAnyFeatureActive {
            return "Đang tạm dừng"
        }
        if settings.requiresAccessibility && !engine.isAccessibilityGranted {
            return "Chờ cấp quyền Trợ năng"
        }
        if engine.hasActiveTargetDevice || settings.isMagicMouseCursorSpeedApplied {
            return "Đang hoạt động"
        }
        return "Đang chờ kết nối"
    }

    private var statusDotColor: Color {
        if !settings.isAnyFeatureActive { return .secondary.opacity(0.6) }
        if settings.requiresAccessibility && !engine.isAccessibilityGranted { return .orange }
        if engine.hasActiveTargetDevice || settings.isMagicMouseCursorSpeedApplied { return .green }
        return .secondary.opacity(0.6)
    }

    private var deviceSymbolName: String {
        if !engine.connectedMagicMice.isEmpty {
            return "computermouse.fill"
        }
        if settings.allowTrackpadForTesting && !engine.connectedDevices.isEmpty {
            return "rectangle.and.hand.point.up.left.filled"
        }
        return "computermouse"
    }

    private var deviceTitleText: LocalizedStringKey {
        if let mouse = engine.connectedMagicMice.first {
            return "\(mouse.name)"
        }
        if settings.allowTrackpadForTesting && !engine.connectedDevices.isEmpty {
            return "Đang thử nghiệm với trackpad"
        }
        return "Chưa tìm thấy Magic Mouse"
    }
}

private struct QuickCategoryToggleRow: View {
    let icon: String
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    @Binding var isOn: Bool
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isOn ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06))
                    .frame(width: 26, height: 26)

                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isOn ? Color.accentColor : .secondary)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.045) : Color.clear)
                .padding(.horizontal, 3)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

private struct MenuBarFooterButton: View {
    enum Role {
        case normal
        case destructive
    }

    let title: LocalizedStringKey
    let systemImage: String
    let role: Role
    let expand: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(foregroundColor)
            .frame(maxWidth: expand ? .infinity : nil)
            .padding(.horizontal, 12)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(backgroundColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(borderColor, lineWidth: 0.5)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
    }

    private var foregroundColor: Color {
        if role == .destructive {
            return isHovered ? .red : .secondary
        }
        return .primary
    }

    private var backgroundColor: Color {
        if role == .destructive {
            return isHovered ? Color.red.opacity(0.12) : Color.primary.opacity(0.05)
        }
        return isHovered ? Color.primary.opacity(0.11) : Color.primary.opacity(0.06)
    }

    private var borderColor: Color {
        if role == .destructive && isHovered {
            return Color.red.opacity(0.25)
        }
        return Color.primary.opacity(0.08)
    }
}
