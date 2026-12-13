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
    @ObserveInjection private var forceRedraw
    @ObservedObject var settings: GestureSettings
    @ObservedObject var engine: GestureEngine
    var resourceMonitor: ResourceMonitor? = nil
    @ObservedObject var siblingMonitor: SiblingInstanceMonitor = SiblingInstanceMonitor()
    var onShowOnboarding: (() -> Void)? = nil
    @State private var selectedTab: SettingsTab = .gestures
    @State private var hoveredTab: SettingsTab?
    @State private var hoveredPreview: GesturePreview?
    @State var resourceSnapshot: ResourceMonitor.Snapshot?
    @State var resourceEvents: [ResourceMonitor.LogEvent] = []
    @State var didCopyDiagnostics: Bool = false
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

                        if settings.requiresAccessibility && !engine.isAccessibilityGranted {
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
        .environment(\.locale, settings.appLanguage.locale)
        .onAppear {
            engine.isVisualizerVisible = true
        }
        .onDisappear {
            hoveredPreview = nil
            engine.isVisualizerVisible = false
        }
        .enableInjection()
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


    func previewHoverHandler(for preview: GesturePreview) -> (Bool) -> Void {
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
