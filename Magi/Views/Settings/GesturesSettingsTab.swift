import SwiftUI

extension SettingsView {
    // MARK: - Tab 1: Gestures & Action Mapping
    var gesturesTabContent: some View {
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
            customGesturesSection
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
                subtitle: "Chuyển Desktop khi toàn màn hình hoặc đổi ứng dụng (⌘Tab) khi cửa sổ thường. Vuốt 1 ngón vẫn dùng Quay lại / Tiến tới mặc định của macOS.",
                preview: .twoFingerNavigation,
                onPreviewHover: previewHoverHandler(for: .twoFingerNavigation),
                isOn: $settings.twoFingerSwipeNavigation
            ) {
                VStack(alignment: .leading, spacing: 8) {
                    let isSmartDesktopMode =
                        settings.action(for: .swipe2FBack) == .builtIn(.smartSpaceLeft) &&
                        settings.action(for: .swipe2FForward) == .builtIn(.smartSpaceRight)
                    let isAlwaysSpaceMode =
                        settings.action(for: .swipe2FBack) == .builtIn(.spaceLeft) &&
                        settings.action(for: .swipe2FForward) == .builtIn(.spaceRight)

                    HStack(spacing: 8) {
                        Button {
                            settings.setAction(.builtIn(.smartSpaceLeft), for: .swipe2FBack)
                            settings.setAction(.builtIn(.smartSpaceRight), for: .swipe2FForward)
                        } label: {
                            Text("Desktop / ⌘Tab thông minh")
                                .font(.caption.weight(isSmartDesktopMode ? .semibold : .regular))
                        }
                        .buttonStyle(.bordered)
                        .tint(isSmartDesktopMode ? .accentColor : .secondary)
                        .controlSize(.small)

                        Button {
                            settings.setAction(.builtIn(.spaceLeft), for: .swipe2FBack)
                            settings.setAction(.builtIn(.spaceRight), for: .swipe2FForward)
                        } label: {
                            Text("Luôn chuyển Desktop")
                                .font(.caption.weight(isAlwaysSpaceMode ? .semibold : .regular))
                        }
                        .buttonStyle(.bordered)
                        .tint(isAlwaysSpaceMode ? .accentColor : .secondary)
                        .controlSize(.small)
                    }

                    if isSmartDesktopMode {
                        Text("Khi cửa sổ đang toàn màn hình sẽ chuyển Desktop; khi cửa sổ thường sẽ đổi ứng dụng như ⌘Tab / ⌘⇧Tab.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 12) {
                        GestureActionMenu(label: "Trái:", gesture: .swipe2FBack, settings: settings)
                        GestureActionMenu(label: "Phải:", gesture: .swipe2FForward, settings: settings)
                    }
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

}
