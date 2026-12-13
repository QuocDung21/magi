import SwiftUI

extension SettingsView {
    /// Isolated Settings section for Custom Recorded Gestures.
    var customGesturesSection: some View {
        CustomGesturesSectionContainer(settings: settings, engine: engine)
    }
}

private struct CustomGesturesSectionContainer: View {
    @ObservedObject var settings: GestureSettings
    @ObservedObject var engine: GestureEngine
    @State private var isShowingRecorder = false

    var body: some View {
        SettingsSection(
            title: "Thao tác tùy chỉnh",
            description: "Tự ghi thao tác cảm ứng trên mặt Magic Mouse rồi gán phím tắt, mở ứng dụng hoặc liên kết. Không làm thay đổi các cử chỉ mặc định."
        ) {
            VStack(alignment: .leading, spacing: 10) {
                if settings.customGestures.isEmpty {
                    HStack(spacing: 12) {
                        Image(systemName: "hand.draw.fill")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Chưa có thao tác tùy chỉnh nào")
                                .font(.subheadline.weight(.medium))
                            Text("Bấm \"Ghi thao tác mới\" để vẽ mẫu 2–3 ngón trên chuột và gán chức năng riêng.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            isShowingRecorder = true
                        } label: {
                            Label("Ghi thao tác mới…", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                } else {
                    ForEach(Array(settings.customGestures.enumerated()), id: \.element.id) { index, gesture in
                        if index > 0 {
                            Divider()
                        }
                        CustomGestureRow(
                            gesture: gesture,
                            onToggle: { enabled in
                                settings.toggleCustomGesture(id: gesture.id, isEnabled: enabled)
                            },
                            onChangeAction: { action in
                                settings.setCustomGestureAction(action, for: gesture.id)
                            },
                            onDelete: {
                                settings.deleteCustomGesture(id: gesture.id)
                            }
                        )
                    }

                    Divider()

                    HStack {
                        Button {
                            isShowingRecorder = true
                        } label: {
                            Label("Ghi thao tác mới…", systemImage: "plus")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Spacer()
                    }
                }
            }
        }
        .disabled(!settings.isEnabled)
        .opacity(settings.isEnabled ? 1 : 0.55)
        .sheet(isPresented: $isShowingRecorder) {
            CustomGestureRecorderSheet(
                settings: settings,
                engine: engine,
                onDismiss: {
                    isShowingRecorder = false
                }
            )
            .environment(\.locale, settings.appLanguage.locale)
        }
    }
}

private struct CustomGestureRow: View {
    let gesture: CustomGesture
    let onToggle: (Bool) -> Void
    let onChangeAction: (GestureAction) -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            // Mini vector preview of the recorded path
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                    )
                CustomGesturePathPreview(
                    points: gesture.templatePoints,
                    isNormalized: true,
                    strokeWidth: 2.0,
                    accent: gesture.isEnabled ? .accentColor : .secondary
                )
                .padding(5)
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(gesture.name)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)

                    Text(gesture.fingerBadgeText)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                }

                CustomGestureActionMenu(action: gesture.action, onSelect: onChangeAction)
            }

            Spacer(minLength: 8)

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Xóa thao tác")

            Toggle(
                "",
                isOn: Binding(
                    get: { gesture.isEnabled },
                    set: { onToggle($0) }
                )
            )
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
        }
        .opacity(gesture.isEnabled ? 1.0 : 0.6)
    }
}
