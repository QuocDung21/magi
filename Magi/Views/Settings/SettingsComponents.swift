import SwiftUI

struct DiagnosticMetricBadge: View {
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

struct StatusDiagnosticRow: View {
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

struct SettingsSection<Content: View>: View {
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

struct GestureToggleRow<ActionAccessory: View>: View {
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

extension GestureToggleRow where ActionAccessory == EmptyView {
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

struct HeadphoneClickSoundRow: View {
    @ObserveInjection private var forceRedraw
    @ObservedObject var settings: GestureSettings
    @ObservedObject var clickSoundService: ClickSoundService

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GestureToggleRow(
                title: "Phát tiếng click khi đeo tai nghe",
                subtitle: "Phát tiếng click nhẹ khi chạm (Tap-to-Click) trong lúc đang kết nối tai nghe, tự động tắt khi dùng loa ngoài.",
                isOn: $settings.headphoneClickSoundEnabled
            )

            if settings.headphoneClickSoundEnabled {
                VStack(alignment: .leading, spacing: 10) {
                    // Live headphone connection status
                    HStack(spacing: 6) {
                        Image(systemName: clickSoundService.currentRoute.isHeadphones ? "headphones" : "speaker.wave.2")
                            .font(.caption)
                            .foregroundStyle(clickSoundService.currentRoute.isHeadphones ? .green : .secondary)

                        if clickSoundService.currentRoute.isHeadphones {
                            if let name = clickSoundService.currentRoute.deviceName, !name.isEmpty {
                                Text("Đang kết nối tai nghe: \(name)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("Đang kết nối tai nghe — tiếng click đang bật.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Text("Chưa kết nối tai nghe — tiếng click đang tạm tắt.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    // Sound style picker + preview button
                    HStack(spacing: 10) {
                        Text("Kiểu âm thanh")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)

                        Spacer()

                        Picker("", selection: $settings.headphoneClickSoundStyle) {
                            ForEach(ClickSoundStyle.allCases) { style in
                                Text(style.title).tag(style)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .frame(width: 190)

                        Button {
                            clickSoundService.playPreviewClick(
                                style: settings.headphoneClickSoundStyle,
                                volume: settings.headphoneClickSoundVolume
                            )
                        } label: {
                            Label("Nghe thử", systemImage: "speaker.wave.2.fill")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    // Volume slider
                    HStack(spacing: 10) {
                        Text("Âm lượng")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)

                        Image(systemName: "speaker.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        Slider(
                            value: $settings.headphoneClickSoundVolume,
                            in: ClickSoundService.volumeRange,
                            step: 0.05
                        )

                        Image(systemName: "speaker.wave.3.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        Text(settings.headphoneClickSoundVolume, format: .percent.precision(.fractionLength(0)))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 36, alignment: .trailing)
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.035))
                )
            }
        }
        .enableInjection()
    }
}
