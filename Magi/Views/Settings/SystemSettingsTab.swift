import AppKit
import SwiftUI

extension SettingsView {
    // MARK: - Tab 3: System
    var systemTabContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            languageSettingsSection
            updateSettingsSection
            systemStatusSection
            resourceDiagnosticsSection
            startupSettingsSection
        }
        .onAppear {
            refreshResourceDiagnostics()
        }
    }

    private var languageSettingsSection: some View {
        SettingsSection(
            title: "Ngôn ngữ",
            description: "Chọn ngôn ngữ hiển thị cho Magi, áp dụng ngay lập tức không cần khởi động lại."
        ) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ngôn ngữ giao diện")
                        .font(.subheadline.weight(.medium))
                    Text("Hỗ trợ Tiếng Việt, English hoặc tự động theo ngôn ngữ macOS.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Picker("", selection: $settings.appLanguage) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.title).tag(language)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: 170)
            }
        }
    }

    private var updateSettingsSection: some View {
        SettingsSection(
            title: "Cập nhật ứng dụng",
            description: "Kiểm tra và tải phiên bản mới của Magi từ GitHub Releases."
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Phiên bản hiện tại: \(AppEnvironment.current.versionSummary)")
                            .font(.subheadline.weight(.medium))
                        updateStatusLabel
                    }

                    Spacer()

                    Button {
                        updateChecker.checkForUpdates(userInitiated: true)
                    } label: {
                        if case .checking = updateChecker.status {
                            HStack(spacing: 6) {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Đang kiểm tra…")
                            }
                        } else {
                            Label("Kiểm tra cập nhật", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    .controlSize(.small)
                    .disabled(updateChecker.status == .checking)
                }

                if case .available(let info) = updateChecker.status {
                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.circle.fill")
                                .foregroundStyle(Color.accentColor)
                            Text("Có phiên bản mới: \(info.releaseName)")
                                .font(.subheadline.weight(.semibold))
                        }

                        if !info.releaseNotes.isEmpty {
                            Text(info.releaseNotes)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(4)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        HStack(spacing: 8) {
                            Button {
                                updateChecker.openDownloadPage()
                            } label: {
                                Label("Tải bản cập nhật…", systemImage: "arrow.down.to.line")
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)

                            Button("Xem ghi chú phát hành") {
                                updateChecker.openReleaseNotesPage()
                            }
                            .controlSize(.small)
                        }
                    }
                }

                Divider()

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tự kiểm tra cập nhật khi mở Magi")
                            .font(.subheadline.weight(.medium))
                        Text("Kiểm tra nhẹ tối đa 1 lần mỗi 24 giờ và thông báo trên thanh menu khi có bản mới.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: $updateChecker.autoCheckEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            }
        }
    }

    @ViewBuilder
    private var updateStatusLabel: some View {
        switch updateChecker.status {
        case .idle:
            Text("Nhấn \"Kiểm tra cập nhật\" để kiểm tra bản mới trên GitHub.")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .checking:
            Text("Đang kết nối GitHub Releases…")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .upToDate(let latest):
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(.green)
                Text("Bạn đang dùng phiên bản mới nhất (\(latest)).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .available(let info):
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.caption2)
                    .foregroundStyle(Color.accentColor)
                Text("Đã có bản cập nhật \(info.versionTag).")
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
            }
        case .failed(let message):
            Text(message)
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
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
                HStack(spacing: 8) {
                    Button("Khôi phục mặc định") {
                        settings.restoreRecommendedDefaults()
                        settings.setLaunchAtLogin(false)
                    }
                    .controlSize(.small)

                    if let onShowOnboarding {
                        Button("Xem lại hướng dẫn…") {
                            onShowOnboarding()
                        }
                        .controlSize(.small)
                    }
                }

                Text("Đặt lại toàn bộ cử chỉ, phím tắt đã gán và tắt mở cùng macOS. Tốc độ con trỏ và quyền Trợ năng không thay đổi.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
