import AppKit
import SwiftUI

private enum SettingsTab: String, CaseIterable, Identifiable {
    case gestures
    case pointer
    case system

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .gestures: return "Cử chỉ"
        case .pointer: return "Con trỏ"
        case .system: return "Hệ thống"
        }
    }

    var symbolName: String {
        switch self {
        case .gestures: return "hand.tap.fill"
        case .pointer: return "cursorarrow.motionlines"
        case .system: return "gearshape.fill"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var settings: GestureSettings
    @ObservedObject var engine: GestureEngine
    var resourceMonitor: ResourceMonitor? = nil
    @ObservedObject var siblingMonitor: SiblingInstanceMonitor = SiblingInstanceMonitor()
    @State private var selectedTab: SettingsTab = .gestures
    @State private var hoveredTab: SettingsTab?
    @State private var hoveredPreview: GesturePreview?
    @State private var resourceSnapshot: ResourceMonitor.Snapshot?
    @State private var resourceEvents: [ResourceMonitor.LogEvent] = []
    @State private var didCopyDiagnostics: Bool = false
    @Namespace private var tabNamespace

    var body: some View {
        HStack(spacing: 0) {
            // Left Pane: Live Magic Mouse Visualizer & Status
            leftInspectorPane
                .frame(width: 292)
                .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            // Right Pane: Header + Tabbed Preferences
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 14) {
                    headerBanner
                    tabBar
                }
                .padding(.horizontal, 24)
                .padding(.top, 18)
                .padding(.bottom, 12)

                Divider()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if siblingMonitor.isSiblingRunning {
                            siblingConflictCard
                        }

                        if !engine.isAccessibilityGranted {
                            accessibilityCard
                        }

                        switch selectedTab {
                        case .gestures:
                            gesturesTabContent
                        case .pointer:
                            pointerTabContent
                        case .system:
                            systemTabContent
                        }
                    }
                    .padding(22)
                }
            }
            .frame(minWidth: 530)
        }
        .frame(minWidth: 840, minHeight: 650)
        .onAppear {
            engine.isVisualizerVisible = true
        }
        .onDisappear {
            hoveredPreview = nil
            engine.isVisualizerVisible = false
        }
    }

    // MARK: - Left Pane
    private var leftInspectorPane: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text("Bề mặt cảm ứng")
                        .font(.headline)
                    Text("Đặt ngón tay lên chuột hoặc rê lên cử chỉ để xem minh họa.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 18)

                TouchVisualizerView(
                    model: engine.visualizerModel,
                    showCenterZone: settings.singleFingerCenterClick,
                    showSideClickZones: settings.singleFingerSideClick,
                    sideClickSplitRatio: CGFloat(settings.sideClickSplit.rawValue),
                    isEnabled: settings.isEnabled,
                    preview: settings.gesturePreviewEnabled ? hoveredPreview : nil
                )
                .padding(.vertical, 2)

                // Detected devices card
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Thiết bị được nhận diện")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            engine.rescanDevices()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Quét lại thiết bị.")
                    }

                    if engine.connectedDevices.isEmpty {
                        Text("Chưa tìm thấy thiết bị cảm ứng tương thích.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        ForEach(engine.connectedDevices) { dev in
                            HStack(spacing: 8) {
                                Image(systemName: dev.isMagicMouse ? "computermouse.fill" : "rectangle.and.hand.point.up.left.filled")
                                    .font(.caption)
                                    .foregroundStyle(isDeviceActive(dev) ? Color.green : Color.secondary)
                                    .frame(width: 16)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(dev.name)
                                        .font(.caption.weight(.medium))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Text(deviceStatus(for: dev))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                if dev.isMagicMouse {
                                    BatteryBadgeView(level: dev.batteryLevel)
                                }
                            }
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor).opacity(0.85))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75)
                        )
                )
                .padding(.horizontal, 14)

                // Recent gestures card
                VStack(alignment: .leading, spacing: 8) {
                    Text("Cử chỉ vừa nhận diện")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    if engine.recentGestures.isEmpty {
                        Text("Chưa nhận diện cử chỉ nào.")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 2)
                    } else {
                        ForEach(engine.recentGestures.prefix(4)) { item in
                            HStack(spacing: 8) {
                                Image(systemName: item.gesture.symbolName)
                                    .font(.caption)
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 16)
                                Text(LocalizedStringKey(item.gesture.rawValue))
                                    .font(.caption2)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Spacer()
                            }
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor).opacity(0.85))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75)
                        )
                )
                .padding(.horizontal, 14)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        }
        .scrollIndicators(.automatic)
        .frame(maxHeight: .infinity)
    }

    private func isDeviceActive(_ dev: ConnectedTouchDevice) -> Bool {
        guard settings.isEnabled else { return false }
        return dev.isMagicMouse || settings.allowTrackpadForTesting
    }

    private func deviceStatus(for device: ConnectedTouchDevice) -> LocalizedStringKey {
        device.isMagicMouse
            ? "Magic Mouse • Đang hoạt động"
            : (settings.allowTrackpadForTesting ? "Trackpad • Đang thử nghiệm" : "Trackpad • Không hoạt động")
    }

    // MARK: - Right Pane Header & Tabs
    private var headerBanner: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("Magi")
                        .font(.title2.weight(.semibold))
                    if let badge = AppEnvironment.current.badgeTitle {
                        Text(badge)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.orange.opacity(0.16)))
                    }
                    Text(settings.isEnabled ? "Đang bật" : "Tạm dừng")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(settings.isEnabled ? Color.green : Color.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(settings.isEnabled ? Color.green.opacity(0.14) : Color.secondary.opacity(0.14))
                        )
                }
                Text("Điều khiển Magic Mouse bằng cử chỉ chạm, vuốt, chụm và gán phím tắt.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Toggle("Kích hoạt", isOn: $settings.isEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(SettingsTab.allCases) { tab in
                let isSelected = (selectedTab == tab)
                let isHovered = (hoveredTab == tab)

                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.symbolName)
                            .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                        Text(tab.title)
                            .font(.subheadline.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor))
                                .shadow(color: Color.black.opacity(0.08), radius: 2, x: 0, y: 1)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                                )
                                .matchedGeometryEffect(id: "settingsActiveTab", in: tabNamespace)
                        } else if isHovered {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.05))
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    hoveredTab = hovering ? tab : (hoveredTab == tab ? nil : hoveredTab)
                }
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
    }

    private var siblingConflictCard: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 3) {
                Text("Đang chạy song song với \(siblingMonitor.siblingDisplayName)")
                    .font(.subheadline.weight(.semibold))
                Text("Chạy cùng lúc bản Dev và Release có thể gây nhân đôi thao tác chuột.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            Button("Thoát \(siblingMonitor.siblingDisplayName)") {
                siblingMonitor.terminateSibling()
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.orange.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.30), lineWidth: 0.75)
                )
        )
    }

    private var accessibilityCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .foregroundStyle(.orange)
                Text("Cấp quyền Trợ năng để Magi hoạt động")
                    .font(.subheadline.weight(.semibold))
            }

            Text("macOS cần quyền Trợ năng để Magi gửi thao tác nhấp giữa và các phím tắt điều hướng.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button("Mở cài đặt Trợ năng…") {
                engine.requestAccessibility()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.orange.opacity(0.10))
        )
    }

    // MARK: - Tab 1: Gestures & Action Mapping
    private var gesturesTabContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center) {
                Text("Nhấn vào nhãn hành động ở mỗi cử chỉ để đổi hành động hoặc ghi phím tắt tùy chỉnh.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if settings.hasAnyCustomAction {
                    Button("Đặt lại tất cả gán") {
                        settings.resetAllActions()
                    }
                    .controlSize(.small)
                }
            }

            tapToClickSection
            middleClickSection
            multiFingerSwipeSection
            pinchSection
        }
    }

    private var tapToClickSection: some View {
        SettingsSection(
            title: "Chạm & Kéo",
            description: "Chỉ dùng được một chế độ chạm 1 ngón. Chia vùng trái/phải sẽ thay chế độ nhấp trái toàn bề mặt."
        ) {
            GestureToggleRow(
                title: "Chạm 1 ngón",
                subtitle: "Chạm nhanh tại chỗ trên bề mặt chuột.",
                preview: .oneFingerLeftClick,
                onPreviewHover: previewHoverHandler(for: .oneFingerLeftClick),
                isOn: $settings.singleFingerTapToClick
            ) {
                GestureActionMenu(label: nil, gesture: .tapLeftClick, settings: settings)
            }
            Divider()
            GestureToggleRow(
                title: "Chạm 1 ngón theo vùng trái/phải",
                subtitle: "Nửa trái nhấp trái, nửa phải nhấp phải (hỗ trợ gõ khi ngón kia đặt nghỉ). Bật mục này sẽ tắt chạm 1 ngón phía trên.",
                preview: .sideClickZones,
                onPreviewHover: previewHoverHandler(for: .sideClickZones),
                isOn: $settings.singleFingerSideClick
            ) {
                HStack(spacing: 8) {
                    Text("Tỉ lệ Trái / Phải:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(SideClickSplitPreset.allCases) { preset in
                        let isSelected = settings.sideClickSplit == preset
                        Button(preset.title) {
                            settings.sideClickSplit = preset
                        }
                        .buttonStyle(.plain)
                        .font(.caption.monospacedDigit().weight(isSelected ? .semibold : .regular))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(isSelected ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
                        )
                    }
                }
            }
            Divider()
            GestureToggleRow(
                title: "Chạm 2 ngón",
                subtitle: "Chạm đồng thời 2 ngón lên bề mặt chuột.",
                preview: .twoFingerRightClick,
                onPreviewHover: previewHoverHandler(for: .twoFingerRightClick),
                isOn: $settings.twoFingerTapRightClick
            ) {
                GestureActionMenu(label: nil, gesture: .tapRightClick, settings: settings)
            }
            Divider()
            GestureToggleRow(
                title: "Giữ 2 ngón → Kéo chuột trái",
                subtitle: "Giữ yên 2 ngón rồi di chuyển chuột để kéo thư mục, cửa sổ hoặc chọn văn bản không cần nhấn nút; nhấc ngón để thả.",
                preview: .twoFingerLeftDrag,
                onPreviewHover: previewHoverHandler(for: .twoFingerLeftDrag),
                isOn: $settings.twoFingerLeftDrag
            )
        }
        .disabled(!settings.isEnabled)
        .opacity(settings.isEnabled ? 1 : 0.55)
    }

    private var middleClickSection: some View {
        SettingsSection(
            title: "Nhấp giữa (Middle Click)",
            description: "Mở liên kết trong tab mới, đóng tab hoặc kéo khung nhìn trong các ứng dụng như Figma, Blender và CAD."
        ) {
            GestureToggleRow(
                title: "Chạm 3 ngón",
                subtitle: "Chạm nhanh 3 ngón lên bề mặt chuột, không cần nhấn nút.",
                preview: .threeFingerMiddleTap,
                onPreviewHover: previewHoverHandler(for: .threeFingerMiddleTap),
                isOn: $settings.threeFingerTapMiddleClick
            ) {
                GestureActionMenu(label: nil, gesture: .tapMiddleClick, settings: settings)
            }
            Divider()
            GestureToggleRow(
                title: "Bấm 3 ngón → Nhấp giữa (giữ và kéo)",
                subtitle: "Đặt 3 ngón lên chuột rồi nhấn để nhấp giữa hoặc giữ và kéo.",
                preview: .threeFingerMiddlePress,
                onPreviewHover: previewHoverHandler(for: .threeFingerMiddlePress),
                isOn: $settings.threeFingerClickMiddleClick
            )
            Divider()
            GestureToggleRow(
                title: "Bấm 1 ngón ở vùng giữa → Nhấp giữa",
                subtitle: "Nhấn chuột khi đặt 1 ngón trong vùng giữa Magic Mouse (được đánh dấu bằng khung nét đứt).",
                preview: .centerMiddleClick,
                onPreviewHover: previewHoverHandler(for: .centerMiddleClick),
                isOn: $settings.singleFingerCenterClick
            )
        }
        .disabled(!settings.isEnabled)
        .opacity(settings.isEnabled ? 1 : 0.55)
    }

    private var multiFingerSwipeSection: some View {
        SettingsSection(
            title: "Vuốt nhiều ngón",
            description: "Điều hướng trình duyệt, chuyển Desktop hoặc gán phím tắt bất kỳ cho thao tác vuốt."
        ) {
            GestureToggleRow(
                title: "Vuốt 2 ngón trái/phải",
                subtitle: "Điều hướng lịch sử trong Safari, Chrome, Arc, Finder và Xcode hoặc gán phím tắt riêng.",
                preview: .twoFingerNavigation,
                onPreviewHover: previewHoverHandler(for: .twoFingerNavigation),
                isOn: $settings.twoFingerSwipeNavigation
            ) {
                HStack(spacing: 12) {
                    GestureActionMenu(label: "Trái:", gesture: .swipe2FBack, settings: settings)
                    GestureActionMenu(label: "Phải:", gesture: .swipe2FForward, settings: settings)
                }
            }
            Divider()
            GestureToggleRow(
                title: "Vuốt 3 ngón trái/phải",
                subtitle: "Chuyển giữa các Desktop và ứng dụng toàn màn hình.",
                preview: .threeFingerSpaces,
                onPreviewHover: previewHoverHandler(for: .threeFingerSpaces),
                isOn: $settings.threeFingerSwipeSpaces
            ) {
                HStack(spacing: 12) {
                    GestureActionMenu(label: "Trái:", gesture: .swipe3FSpaceLeft, settings: settings)
                    GestureActionMenu(label: "Phải:", gesture: .swipe3FSpaceRight, settings: settings)
                }
            }
            Divider()
            GestureToggleRow(
                title: "Vuốt 3 ngón lên",
                subtitle: "Mặc định mở Mission Control xem các cửa sổ và Desktop.",
                preview: .missionControl,
                onPreviewHover: previewHoverHandler(for: .missionControl),
                isOn: $settings.threeFingerSwipeUpMissionControl
            ) {
                GestureActionMenu(label: nil, gesture: .swipe3FMissionControl, settings: settings)
            }
            Divider()
            GestureToggleRow(
                title: "Vuốt 3 ngón xuống",
                subtitle: "Mặc định mở App Exposé xem cửa sổ của ứng dụng đang mở.",
                preview: .appExpose,
                onPreviewHover: previewHoverHandler(for: .appExpose),
                isOn: $settings.threeFingerSwipeDownAppExpose
            ) {
                GestureActionMenu(label: nil, gesture: .swipe3FAppExpose, settings: settings)
            }
        }
        .disabled(!settings.isEnabled)
        .opacity(settings.isEnabled ? 1 : 0.55)
    }

    private var pinchSection: some View {
        SettingsSection(
            title: "Chụm & Mở",
            description: "Phóng to/thu nhỏ nội dung, mở Launchpad, hiện Desktop hoặc gán hành động riêng."
        ) {
            GestureToggleRow(
                title: "Chụm/mở 2 ngón",
                subtitle: "Mở rộng 2 ngón để phóng to, chụm lại để thu nhỏ.",
                preview: .twoFingerZoom,
                onPreviewHover: previewHoverHandler(for: .twoFingerZoom),
                isOn: $settings.twoFingerPinchZoom
            ) {
                HStack(spacing: 12) {
                    GestureActionMenu(label: "Mở:", gesture: .pinch2FZoomIn, settings: settings)
                    GestureActionMenu(label: "Chụm:", gesture: .pinch2FZoomOut, settings: settings)
                }
            }
            Divider()
            GestureToggleRow(
                title: "Chụm/mở 3 ngón",
                subtitle: "Chụm để mở Launchpad, mở rộng để hiển thị Desktop.",
                preview: .threeFingerDesktop,
                onPreviewHover: previewHoverHandler(for: .threeFingerDesktop),
                isOn: $settings.threeFingerPinchDesktopApps
            ) {
                HStack(spacing: 12) {
                    GestureActionMenu(label: "Chụm:", gesture: .pinch3FLaunchpad, settings: settings)
                    GestureActionMenu(label: "Mở:", gesture: .pinch3FShowDesktop, settings: settings)
                }
            }
        }
        .disabled(!settings.isEnabled)
        .opacity(settings.isEnabled ? 1 : 0.55)
    }

    // MARK: - Tab 2: Pointer & Behavior
    private var pointerTabContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            cursorSettingsSection
            gestureBehaviorSettingsSection
        }
    }

    private var cursorSettingsSection: some View {
        SettingsSection(
            title: "Con trỏ Magic Mouse",
            description: "Tốc độ con trỏ riêng cho Magic Mouse, tự khôi phục khi dùng chuột khác hoặc thoát Magi."
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Bật tốc độ riêng cho Magic Mouse")
                            .font(.subheadline.weight(.medium))
                        Text("Hỗ trợ tăng vượt giới hạn mặc định 3.0 của macOS mà không ghi đè cài đặt hệ thống.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { settings.magicMouseCursorSpeedEnabled },
                            set: { settings.setMagicMouseCursorSpeedEnabled($0) }
                        )
                    )
                    .toggleStyle(.switch)
                    .labelsHidden()
                }

                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Tốc độ con trỏ")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        HStack(spacing: 6) {
                            if settings.magicMouseCursorSpeed > SystemCursorSpeedController.systemStandardMaxSpeed {
                                Text("Vượt mức macOS")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.orange.opacity(0.14), in: Capsule())
                            }
                            Text(settings.magicMouseCursorSpeed.formatted(.number.precision(.fractionLength(1))))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack(spacing: 8) {
                        Button {
                            settings.stepMagicMouseCursorSpeed(by: -0.1)
                        } label: {
                            Image(systemName: "minus")
                                .frame(width: 12, height: 12)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Giảm tốc độ con trỏ (-0.1)")
                        .accessibilityLabel("Giảm tốc độ con trỏ")
                        .disabled(settings.magicMouseCursorSpeed <= SystemCursorSpeedController.range.lowerBound + 0.001)

                        Slider(
                            value: Binding(
                                get: { settings.magicMouseCursorSpeed },
                                set: { settings.setMagicMouseCursorSpeed($0, persist: false) }
                            ),
                            in: SystemCursorSpeedController.range,
                            step: 0.1,
                            onEditingChanged: { isEditing in
                                if !isEditing {
                                    settings.setMagicMouseCursorSpeed(settings.magicMouseCursorSpeed, persist: true)
                                }
                            }
                        )
                        .accessibilityLabel("Tốc độ con trỏ Magic Mouse")
                        .onHover(perform: previewHoverHandler(for: .pointerMovement))

                        Button {
                            settings.stepMagicMouseCursorSpeed(by: 0.1)
                        } label: {
                            Image(systemName: "plus")
                                .frame(width: 12, height: 12)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Tăng tốc độ con trỏ (+0.1)")
                        .accessibilityLabel("Tăng tốc độ con trỏ")
                        .disabled(settings.magicMouseCursorSpeed >= SystemCursorSpeedController.range.upperBound - 0.001)

                        Button {
                            settings.resetMagicMouseCursorSpeed()
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .frame(width: 12, height: 12)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Đặt lại tốc độ con trỏ Magic Mouse về mặc định (3.0)")
                        .accessibilityLabel("Đặt lại tốc độ con trỏ Magic Mouse")
                        .disabled(abs(settings.magicMouseCursorSpeed - SystemCursorSpeedController.defaultSpeed) < 0.05)
                    }

                    if settings.magicMouseCursorSpeedEnabled {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(settings.isMagicMouseCursorSpeedApplied ? Color.green : Color.secondary.opacity(0.5))
                                .frame(width: 7, height: 7)
                            Text(
                                settings.isMagicMouseCursorSpeedApplied
                                    ? "Đang áp dụng cho Magic Mouse."
                                    : "Sẽ tự áp dụng khi bạn di chuyển Magic Mouse."
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    } else {
                        Text("Mốc 3.0 là giới hạn tối đa mặc định của macOS.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(!settings.magicMouseCursorSpeedEnabled)
                .opacity(settings.magicMouseCursorSpeedEnabled ? 1 : 0.55)

                if let error = settings.cursorTrackingSpeedError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var gestureBehaviorSettingsSection: some View {
        SettingsSection(
            title: "Hành vi cử chỉ",
            description: "Độ nhạy, hướng vuốt và thiết bị nhận cử chỉ."
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Độ nhạy cử chỉ")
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
                title: "Hướng vuốt tự nhiên",
                subtitle: "Vuốt theo cùng chiều với cài đặt trackpad của macOS khi chuyển Desktop hoặc điều hướng.",
                preview: .threeFingerSpaces,
                onPreviewHover: previewHoverHandler(for: .threeFingerSpaces),
                isOn: $settings.naturalSwipeDirection
            )

            Divider()

            GestureToggleRow(
                title: "Hiển thị minh họa cử chỉ khi rê chuột",
                subtitle: "Rê chuột lên từng tùy chọn để xem mô phỏng thao tác trên bề mặt Magic Mouse.",
                isOn: $settings.gesturePreviewEnabled
            )

            Divider()

            GestureToggleRow(
                title: "Dùng Trackpad để thử nghiệm cử chỉ",
                subtitle: "Cho phép thử nghiệm cử chỉ bằng Trackpad tích hợp khi chưa kết nối Magic Mouse.",
                isOn: $settings.allowTrackpadForTesting
            )
        }
    }

    // MARK: - Tab 3: System
    private var systemTabContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            systemStatusSection
            resourceDiagnosticsSection
            startupSettingsSection
        }
        .onAppear {
            refreshResourceDiagnostics()
        }
    }

    private var resourceDiagnosticsSection: some View {
        SettingsSection(
            title: "Giám sát RAM & Chẩn đoán",
            description: "Theo dõi bộ nhớ thực (phys_footprint), phát hiện tăng RAM lũy tiến và xuất báo cáo chẩn đoán."
        ) {
            if let snapshot = resourceSnapshot {
                HStack(spacing: 12) {
                    DiagnosticMetricBadge(
                        title: "RAM thực",
                        value: String(format: "%.1f MB", snapshot.physFootprintMB)
                    )
                    DiagnosticMetricBadge(
                        title: "CPU",
                        value: String(format: "%.1f%%", snapshot.cpuPercent)
                    )
                    DiagnosticMetricBadge(
                        title: "Luồng",
                        value: "\(snapshot.threadCount)"
                    )
                    DiagnosticMetricBadge(
                        title: "Cảnh báo",
                        value: "\(resourceEvents.count)"
                    )
                }
            }

            if resourceEvents.isEmpty {
                Text("Chưa ghi nhận bất thường về RAM/CPU trong phiên chạy này.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(resourceEvents.prefix(5)) { event in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                                .padding(.top, 2)
                            Text(event.summary)
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            Divider()

            HStack(spacing: 8) {
                Button {
                    refreshResourceDiagnostics()
                } label: {
                    Label("Làm mới", systemImage: "arrow.clockwise")
                }
                .controlSize(.small)

                Button {
                    copyDiagnosticReport()
                } label: {
                    Label(
                        didCopyDiagnostics ? "Đã sao chép báo cáo" : "Sao chép báo cáo chẩn đoán",
                        systemImage: didCopyDiagnostics ? "checkmark" : "doc.on.doc"
                    )
                }
                .controlSize(.small)

                Spacer()

                if !resourceEvents.isEmpty {
                    Button("Xóa nhật ký") {
                        resourceMonitor?.clearRecentEvents()
                        refreshResourceDiagnostics()
                    }
                    .controlSize(.small)
                }
            }
        }
    }

    private func refreshResourceDiagnostics() {
        guard let resourceMonitor else { return }
        resourceSnapshot = resourceMonitor.captureSnapshot()
        resourceEvents = resourceMonitor.recentEvents()
    }

    private func copyDiagnosticReport() {
        guard let resourceMonitor else { return }
        let report = resourceMonitor.generateDiagnosticReport()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        didCopyDiagnostics = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            didCopyDiagnostics = false
        }
    }

    private var systemStatusSection: some View {
        SettingsSection(
            title: "Trạng thái hệ thống",
            description: "Kiểm tra nhanh quyền Trợ năng, Event Tap và cảm biến cảm ứng đa điểm."
        ) {
            StatusDiagnosticRow(
                title: "Quyền Trợ năng (Accessibility)",
                isReady: engine.isAccessibilityGranted,
                readyText: "Đã cấp quyền",
                notReadyText: "Chưa cấp quyền"
            )
            Divider()
            StatusDiagnosticRow(
                title: "Event Tap hệ thống",
                isReady: engine.isEventTapRunning,
                readyText: "Đang hoạt động",
                notReadyText: "Chưa chạy"
            )
            Divider()
            StatusDiagnosticRow(
                title: "Cảm ứng đa điểm (Multitouch)",
                isReady: engine.isMultitouchAvailable,
                readyText: "Khả dụng",
                notReadyText: "Không khả dụng"
            )
            Divider()
            HStack {
                Text("Môi trường & Phiên bản")
                    .font(.subheadline)
                Spacer()
                Text("\(AppEnvironment.current.versionSummary) • \(AppEnvironment.current.bundleIdentifier)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var startupSettingsSection: some View {
        SettingsSection(
            title: "Khởi động & Đặt lại",
            description: "Tùy chọn khởi chạy cùng macOS và đặt lại cài đặt Magi."
        ) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mở Magi khi đăng nhập")
                        .font(.subheadline.weight(.medium))
                    Text("Tự động mở Magi trên thanh menu khi bạn đăng nhập.")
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
                VStack(alignment: .leading, spacing: 2) {
                    Text("Không thể cập nhật mục khởi động cùng macOS.")
                    Text(error)
                }
                .font(.caption)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Button("Khôi phục mặc định") {
                    settings.restoreRecommendedDefaults()
                    settings.setLaunchAtLogin(false)
                }
                .controlSize(.small)

                Text("Đặt lại toàn bộ cử chỉ, phím tắt đã gán và tắt mở cùng macOS. Tốc độ con trỏ và quyền Trợ năng không thay đổi.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func previewHoverHandler(for preview: GesturePreview) -> (Bool) -> Void {
        { isHovering in
            guard settings.gesturePreviewEnabled else {
                hoveredPreview = nil
                return
            }
            if isHovering {
                hoveredPreview = preview
            } else if hoveredPreview == preview {
                hoveredPreview = nil
            }
        }
    }
}

private struct DiagnosticMetricBadge: View {
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
    }
}

private struct StatusDiagnosticRow: View {
    let title: LocalizedStringKey
    let isReady: Bool
    let readyText: LocalizedStringKey
    let notReadyText: LocalizedStringKey

    var body: some View {
        HStack {
            Text(title)
                .font(.subheadline)
            Spacer()
            HStack(spacing: 6) {
                Circle()
                    .fill(isReady ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                Text(isReady ? readyText : notReadyText)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isReady ? Color.secondary : Color.orange)
            }
        }
    }
}

private struct SettingsSection<Content: View>: View {
    let title: LocalizedStringKey
    let description: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 10) {
                content
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75)
                )
        )
    }
}

private struct GestureToggleRow<ActionAccessory: View>: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    var preview: GesturePreview? = nil
    var onPreviewHover: ((Bool) -> Void)? = nil
    @Binding var isOn: Bool
    @ViewBuilder var actionAccessory: () -> ActionAccessory
    @State private var isHoveringRow: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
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

            if ActionAccessory.self != EmptyView.self {
                actionAccessory()
                    .disabled(!isOn)
                    .opacity(isOn ? 1 : 0.45)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHoveringRow && preview != nil ? Color.primary.opacity(0.04) : Color.clear)
        )
        .padding(.horizontal, -6)
        .padding(.vertical, -4)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHoveringRow = hovering
            guard preview != nil else { return }
            onPreviewHover?(hovering)
        }
    }
}

private extension GestureToggleRow where ActionAccessory == EmptyView {
    init(
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        preview: GesturePreview? = nil,
        onPreviewHover: ((Bool) -> Void)? = nil,
        isOn: Binding<Bool>
    ) {
        self.title = title
        self.subtitle = subtitle
        self.preview = preview
        self.onPreviewHover = onPreviewHover
        self._isOn = isOn
        self.actionAccessory = { EmptyView() }
    }
}
