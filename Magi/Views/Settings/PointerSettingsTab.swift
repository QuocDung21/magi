import SwiftUI

extension SettingsView {
    // MARK: - Tab 2: Pointer & Behavior
    var pointerTabContent: some View {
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
                                .fill(
                                    settings.isMagicMouseCursorSpeedApplied
                                        ? Color.green
                                        : (settings.isOtherMouseActive ? Color.orange : Color.secondary.opacity(0.5))
                                )
                                .frame(width: 7, height: 7)
                            Text(
                                settings.isMagicMouseCursorSpeedApplied
                                    ? "Đang áp dụng cho Magic Mouse."
                                    : (
                                        settings.isOtherMouseActive
                                            ? "Tạm khôi phục tốc độ macOS khi dùng chuột khác."
                                            : "Sẽ tự áp dụng khi bạn kết nối hoặc di chuyển Magic Mouse."
                                    )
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

            HeadphoneClickSoundRow(
                settings: settings,
                clickSoundService: engine.clickSoundService
            )

            Divider()

            GestureToggleRow(
                title: "Dùng Trackpad để thử nghiệm cử chỉ",
                subtitle: "Cho phép thử nghiệm cử chỉ bằng Trackpad tích hợp khi chưa kết nối Magic Mouse.",
                isOn: $settings.allowTrackpadForTesting
            )
        }
    }

}
