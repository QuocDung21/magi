import AppKit
import SwiftUI

struct MenuBarView: View {
    @ObservedObject var settings: GestureSettings
    @ObservedObject var engine: GestureEngine
    @ObservedObject var siblingMonitor: SiblingInstanceMonitor
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(settings.isEnabled ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.12))
                        .frame(width: 32, height: 32)
                    Image(systemName: settings.isEnabled ? "computermouse.fill" : "computermouse")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(settings.isEnabled ? Color.accentColor : .secondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Magi")
                            .font(.headline)
                        if let badge = AppEnvironment.current.badgeTitle {
                            Text(badge)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.orange.opacity(0.16)))
                        }
                        if !engine.connectedMagicMice.isEmpty {
                            BatteryBadgeView(level: engine.magicMouseBatteryLevel)
                        }
                    }
                    Text(statusSubtitle)
                        .font(.caption)
                        .foregroundStyle(statusColor)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                Spacer()

                Toggle("", isOn: $settings.isEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }

            // Sibling Dev/Release Conflict Warning
            if siblingMonitor.isSiblingRunning {
                VStack(alignment: .leading, spacing: 8) {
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
                )
            }

            // Accessibility Warning Banner
            if !engine.isAccessibilityGranted {
                VStack(alignment: .leading, spacing: 8) {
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
                    .controlSize(.small)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.orange.opacity(0.10))
                )
            }

            Divider()

            // Quick Gesture Category Toggles
            VStack(spacing: 8) {
                QuickCategoryToggleRow(
                    icon: "computermouse.fill",
                    title: "Nhấp giữa",
                    subtitle: "Chạm hoặc bấm 3 ngón",
                    isOn: $settings.isMiddleClickGroupEnabled
                )

                QuickCategoryToggleRow(
                    icon: "hand.tap.fill",
                    title: "Chạm để nhấp",
                    subtitle: "Chạm 1–2 ngón để nhấp",
                    isOn: $settings.isTapToClickGroupEnabled
                )

                QuickCategoryToggleRow(
                    icon: "hand.draw.fill",
                    title: "Vuốt nhiều ngón",
                    subtitle: "Desktop, Mission Control, điều hướng",
                    isOn: $settings.isSwipeGroupEnabled
                )

                QuickCategoryToggleRow(
                    icon: "arrow.up.left.and.arrow.down.right",
                    title: "Chụm và mở ngón",
                    subtitle: "Thu phóng, Launchpad, Hiện Desktop",
                    isOn: $settings.isPinchGroupEnabled
                )
            }
            .disabled(!settings.isEnabled)
            .opacity(settings.isEnabled ? 1.0 : 0.5)

            if let last = engine.lastRecognizedGesture {
                Divider()
                HStack(spacing: 6) {
                    Image(systemName: last.gesture.symbolName)
                        .font(.caption)
                        .foregroundStyle(Color.accentColor)
                    Text(LocalizedStringKey(last.gesture.rawValue))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                }
            }

            Divider()

            // Footer Actions
            HStack {
                Button {
                    onOpenSettings()
                } label: {
                    Label("Cài đặt…", systemImage: "slider.horizontal.3")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button(role: .destructive) {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Text("Thoát Magi")
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 310)
    }

    private var statusSubtitle: LocalizedStringKey {
        if !settings.isEnabled {
            return "Đang tạm dừng"
        }
        if !engine.isAccessibilityGranted {
            return "Chờ cấp quyền Trợ năng"
        }
        if let mouse = engine.connectedMagicMice.first {
            return "Đã kết nối \(mouse.name)"
        }
        if settings.allowTrackpadForTesting && !engine.connectedDevices.isEmpty {
            return "Đang thử nghiệm với trackpad"
        }
        return "Chưa tìm thấy Magic Mouse"
    }

    private var statusColor: Color {
        if !settings.isEnabled { return .secondary }
        if !engine.isAccessibilityGranted { return .orange }
        if engine.hasActiveTargetDevice { return .green }
        return .secondary
    }
}

private struct QuickCategoryToggleRow: View {
    let icon: String
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isOn ? Color.accentColor : .secondary)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }
}

#if DEBUG
#Preview("MenuBarView") {
    let settings = GestureSettings()
    MenuBarView(
        settings: settings,
        engine: GestureEngine(settings: settings),
        siblingMonitor: SiblingInstanceMonitor(),
        onOpenSettings: {}
    )
    .frame(width: 310)
}
#endif
