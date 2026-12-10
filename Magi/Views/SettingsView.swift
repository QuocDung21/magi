import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: GestureSettings
    @ObservedObject var engine: GestureEngine

    var body: some View {
        HStack(spacing: 0) {
            // Left Pane: Live Magic Mouse Visualizer & Status
            leftInspectorPane
                .frame(width: 280)
                .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            // Right Pane: Curated Gesture Controls & Preferences
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    headerBanner

                    if !engine.isAccessibilityGranted {
                        accessibilityCard
                    }

                    middleClickSection
                    tapToClickSection
                    multiFingerSwipeSection
                    pinchSection
                    generalSettingsSection
                }
                .padding(24)
            }
            .frame(minWidth: 500)
        }
        .frame(minWidth: 800, minHeight: 620)
    }

    // MARK: - Left Pane
    private var leftInspectorPane: some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text("Bề mặt cảm ứng trực tiếp")
                    .font(.headline)
                Text("Đặt ngón tay lên chuột để kiểm tra")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 20)

            TouchVisualizerView(
                touches: engine.liveTouches,
                showCenterZone: settings.singleFingerCenterClick,
                isEnabled: settings.isEnabled,
                deviceName: engine.activeDeviceName
            )
            .padding(.vertical, 4)

            // Connected Devices Card
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Thiết bị cảm ứng")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        engine.rescanDevices()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .help("Quét lại thiết bị")
                }

                if engine.connectedDevices.isEmpty {
                    Text("Chưa phát hiện thiết bị Multitouch")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(engine.connectedDevices) { dev in
                        HStack(spacing: 8) {
                            Image(systemName: dev.isMagicMouse ? "computermouse.fill" : "rectangle.and.hand.point.up.left.filled")
                                .font(.caption)
                                .foregroundStyle(isDeviceActive(dev) ? Color.green : Color.secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(dev.name)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                Text(deviceStatus(for: dev))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if dev.isMagicMouse {
                                Text(dev.batteryLevel.map { "Pin \($0)%" } ?? "Pin —")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .padding(.horizontal, 16)

            // Recent Gestures Log
            VStack(alignment: .leading, spacing: 8) {
                Text("Thao tác vừa nhận diện")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                if engine.recentGestures.isEmpty {
                    Text("Chưa có thao tác nào được kích hoạt.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                } else {
                    ForEach(engine.recentGestures.prefix(4)) { item in
                        HStack(spacing: 8) {
                            Image(systemName: item.gesture.symbolName)
                                .font(.caption)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 16)
                            Text(item.gesture.rawValue)
                                .font(.caption2)
                                .lineLimit(1)
                            Spacer()
                        }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .padding(.horizontal, 16)

            Spacer()
        }
    }

    private func isDeviceActive(_ dev: ConnectedTouchDevice) -> Bool {
        guard settings.isEnabled else { return false }
        return dev.isMagicMouse || settings.allowTrackpadForTesting
    }

    private func deviceStatus(for device: ConnectedTouchDevice) -> String {
        device.isMagicMouse
            ? "Magic Mouse • Đang kích hoạt"
            : (settings.allowTrackpadForTesting ? "Trackpad • Đang thử nghiệm" : "Trackpad • Bỏ qua")
    }

    // MARK: - Right Pane Sections
    private var headerBanner: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(settings.isEnabled ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.12))
                    .frame(width: 44, height: 44)
                Image(systemName: "computermouse.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(settings.isEnabled ? Color.accentColor : .secondary)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("Magi — Tăng cường thao tác Magic Mouse")
                    .font(.title3.weight(.semibold))
                Text("Bộ cử chỉ đa điểm tối ưu sẵn cho Apple Magic Mouse, bật/tắt tức thì.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Toggle("Kích hoạt", isOn: $settings.isEnabled)
                .toggleStyle(.switch)
        }
    }

    private var accessibilityCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.title2)
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 3) {
                Text("Cấp quyền Trợ năng (Accessibility) để hoạt động")
                    .font(.subheadline.weight(.semibold))
                Text("macOS yêu cầu quyền Trợ năng để Magi chuyển đổi Middle Click và gửi thao tác điều hướng hệ thống.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Mở Cài đặt Quyền…") {
                engine.requestAccessibility()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.orange.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.35), lineWidth: 1)
                )
        )
    }

    private var middleClickSection: some View {
        GestureSectionCard(
            title: "Middle Click (Chuột giữa)",
            icon: "computermouse.fill",
            description: "Mở liên kết trong tab mới, đóng nhanh tab trình duyệt hoặc kéo xoay khung nhìn (Figma, Blender, CAD)."
        ) {
            GestureToggleRow(
                title: "Chạm nhẹ 3 ngón → Middle Click",
                subtitle: "Chạm nhanh 3 ngón tay lên mặt chuột mà không cần nhấn nút vật lý.",
                isOn: $settings.threeFingerTapMiddleClick
            )
            Divider()
            GestureToggleRow(
                title: "Bấm vật lý 3 ngón → Middle Click (Hỗ trợ giữ & kéo)",
                subtitle: "Đặt 3 ngón tay lên chuột và nhấn xuống để click giữa hoặc giữ kéo chuột giữa.",
                isOn: $settings.threeFingerClickMiddleClick
            )
            Divider()
            GestureToggleRow(
                title: "Bấm 1 ngón ở rãnh giữa chuột → Middle Click",
                subtitle: "Nhấn vật lý khi đặt 1 ngón tay nằm đúng dải trung tâm của Magic Mouse (hiển thị khung nét đứt bên trái).",
                isOn: $settings.singleFingerCenterClick
            )
        }
        .disabled(!settings.isEnabled)
        .opacity(settings.isEnabled ? 1 : 0.55)
    }

    private var tapToClickSection: some View {
        GestureSectionCard(
            title: "Tap-to-Click (Chạm nhẹ để bấm)",
            icon: "hand.tap.fill",
            description: "Chạm nhẹ nhàng không gây tiếng ồn, tự động lọc chuyển động khi đang di chuột hoặc cuộn trang."
        ) {
            GestureToggleRow(
                title: "Chạm nhẹ 1 ngón → Chuột trái (Left Click)",
                subtitle: "Chạm nhanh 1 ngón tại chỗ để click trái; cần bật để dùng chế độ chia vùng.",
                isOn: $settings.singleFingerTapToClick
            )
            Divider()
            GestureToggleRow(
                title: "Chạm 1 ngón theo vùng trái/phải",
                subtitle: "Nửa trái → Left Click, nửa phải → Right Click. Thay cách chạm 1 ngón toàn bề mặt.",
                isOn: $settings.singleFingerSideClick
            )
            Divider()
            GestureToggleRow(
                title: "Chạm nhẹ 2 ngón → Chuột phải (Right Click)",
                subtitle: "Chạm đồng thời 2 ngón tay để mở menu ngữ cảnh (Context Menu).",
                isOn: $settings.twoFingerTapRightClick
            )
        }
        .disabled(!settings.isEnabled)
        .opacity(settings.isEnabled ? 1 : 0.55)
    }

    private var multiFingerSwipeSection: some View {
        GestureSectionCard(
            title: "Vuốt nhiều ngón (Multi-Finger Swipes)",
            icon: "hand.draw.fill",
            description: "Điều hướng không gian làm việc macOS và trình duyệt nhanh như trên Trackpad."
        ) {
            GestureToggleRow(
                title: "Vuốt 2 ngón Trái / Phải → Tiếp theo / Quay lại (⌘] / ⌘[)",
                subtitle: "Điều hướng lịch sử trang trên Safari, Chrome, Arc, Finder, Xcode.",
                isOn: $settings.twoFingerSwipeNavigation
            )
            Divider()
            GestureToggleRow(
                title: "Vuốt 3 ngón Trái / Phải → Chuyển Desktop (Spaces)",
                subtitle: "Chuyển đổi mượt giữa các màn hình Desktop và ứng dụng toàn màn hình.",
                isOn: $settings.threeFingerSwipeSpaces
            )
            Divider()
            GestureToggleRow(
                title: "Vuốt 3 ngón Lên → Mission Control",
                subtitle: "Xem toàn bộ cửa sổ đang mở và danh sách Desktop.",
                isOn: $settings.threeFingerSwipeUpMissionControl
            )
            Divider()
            GestureToggleRow(
                title: "Vuốt 3 ngón Xuống → App Exposé",
                subtitle: "Hiển thị tất cả cửa sổ của ứng dụng hiện tại.",
                isOn: $settings.threeFingerSwipeDownAppExpose
            )
        }
        .disabled(!settings.isEnabled)
        .opacity(settings.isEnabled ? 1 : 0.55)
    }

    private var pinchSection: some View {
        GestureSectionCard(
            title: "Chụm & Mở ngón tay (Pinch Gestures)",
            icon: "arrow.up.left.and.arrow.down.right",
            description: "Phóng to/thu nhỏ nội dung hoặc mở nhanh danh sách ứng dụng."
        ) {
            GestureToggleRow(
                title: "Chụm / Mở 2 ngón → Thu nhỏ / Phóng to (⌘- / ⌘+)",
                subtitle: "Tách 2 ngón ra để phóng to, khép 2 ngón lại để thu nhỏ trên trình duyệt, ảnh và trình soạn thảo.",
                isOn: $settings.twoFingerPinchZoom
            )
            Divider()
            GestureToggleRow(
                title: "Chụm / Mở 3 ngón → Mở Apps & Hiện Desktop",
                subtitle: "Chụm 3 ngón lại để mở Apps (Launchpad), bung 3 ngón ra để Hiện Desktop.",
                isOn: $settings.threeFingerPinchDesktopApps
            )
        }
        .disabled(!settings.isEnabled)
        .opacity(settings.isEnabled ? 1 : 0.55)
    }

    private var generalSettingsSection: some View {
        GestureSectionCard(
            title: "Độ nhạy & Hệ thống",
            icon: "gearshape.fill",
            description: "Tinh chỉnh cảm giác nhận diện và tuỳ chọn khởi động."
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Mức độ nhạy cảm ứng")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Picker("", selection: $settings.sensitivity) {
                        ForEach(SensitivityPreset.allCases) { preset in
                            Text(preset.title).tag(preset)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(width: 220)
                }
                Text(settings.sensitivity.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            GestureToggleRow(
                title: "Hướng vuốt tự nhiên (Natural Direction)",
                subtitle: "Đồng bộ chiều vuốt chuyển Desktop và Quay lại/Tiếp theo giống mặc định Trackpad của macOS.",
                isOn: $settings.naturalSwipeDirection
            )

            Divider()

            GestureToggleRow(
                title: "Cho phép thử nghiệm thao tác trên Trackpad",
                subtitle: "Mặc định Magi chỉ chạy trên Magic Mouse. Bật mục này nếu bạn muốn test thử cử chỉ ngay trên Trackpad.",
                isOn: $settings.allowTrackpadForTesting
            )

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Khởi động cùng macOS")
                        .font(.subheadline.weight(.medium))
                    Text("Tự động chạy Magi trên thanh Menu Bar khi đăng nhập máy.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle(
                    "",
                    isOn: Binding(
                        get: { settings.launchAtLogin },
                        set: { settings.setLaunchAtLogin($0) }
                    )
                )
                .toggleStyle(.switch)
                .labelsHidden()
            }

            if let error = settings.launchAtLoginError {
                Text("Không thể cập nhật mục khởi động cùng macOS: \(error)")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            VStack(alignment: .trailing, spacing: 6) {
                HStack {
                    Spacer()
                    Button("Khôi phục mặc định & tắt khởi động cùng macOS") {
                        settings.restoreRecommendedDefaults()
                        settings.setLaunchAtLogin(false)
                    }
                    .controlSize(.small)
                }

                Text("Chỉ đặt lại cài đặt Magi và mục Login Items; quyền Trợ năng cùng cài đặt macOS khác không bị thay đổi.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}

private struct GestureSectionCard<Content: View>: View {
    let title: String
    let icon: String
    let description: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Label(title, systemImage: icon)
                    .font(.headline)
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 10) {
                content
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
                    )
            )
        }
    }
}

private struct GestureToggleRow: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }
}
