import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Compact vector preview of a recorded custom gesture path (normalized or raw).
struct CustomGesturePathPreview: View {
    let points: [NormalizedTouchPoint]
    let isNormalized: Bool
    var strokeWidth: CGFloat = 2.5
    var accent: Color = .accentColor

    var body: some View {
        GeometryReader { geo in
            let mapped = mappedPoints(in: geo.size)
            ZStack {
                if mapped.count >= 2 {
                    Path { path in
                        path.move(to: mapped[0])
                        for pt in mapped.dropFirst() {
                            path.addLine(to: pt)
                        }
                    }
                    .stroke(
                        LinearGradient(
                            colors: [accent.opacity(0.45), accent],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round, lineJoin: .round)
                    )

                    // Start dot
                    Circle()
                        .fill(accent.opacity(0.55))
                        .frame(width: strokeWidth * 2.1, height: strokeWidth * 2.1)
                        .position(mapped[0])

                    // End dot
                    Circle()
                        .fill(accent)
                        .frame(width: strokeWidth * 2.5, height: strokeWidth * 2.5)
                        .position(mapped[mapped.count - 1])
                }
            }
        }
    }

    private func mappedPoints(in size: CGSize) -> [CGPoint] {
        guard !points.isEmpty else { return [] }
        let inset: CGFloat = max(strokeWidth * 2.5, 6)
        let usableW = max(size.width - inset * 2, 1)
        let usableH = max(size.height - inset * 2, 1)

        if isNormalized {
            // Normalized template is centered at (0, 0) in [-0.5, 0.5]
            let side = min(usableW, usableH)
            let originX = (size.width - side) / 2
            let originY = (size.height - side) / 2
            return points.map { pt in
                CGPoint(
                    x: originX + CGFloat(pt.x + 0.5) * side,
                    y: originY + CGFloat(0.5 - pt.y) * side
                )
            }
        } else {
            // Raw Magic Mouse surface coordinates are in [0, 1] with y upward
            return points.map { pt in
                CGPoint(
                    x: inset + CGFloat(min(max(pt.x, 0), 1)) * usableW,
                    y: inset + CGFloat(1.0 - min(max(pt.y, 0), 1)) * usableH
                )
            }
        }
    }
}

/// Standalone action picker for Custom Gestures (Built-in, Keyboard Shortcut, Open App, Open URL).
struct CustomGestureActionMenu: View {
    let action: GestureAction
    let onSelect: (GestureAction) -> Void

    @State private var isRecordingShortcut = false
    @State private var isEditingURL = false
    @State private var urlDraft: String = "https://"

    var body: some View {
        Menu {
            ForEach(BuiltInGestureAction.allCases) { builtIn in
                Button {
                    onSelect(.builtIn(builtIn))
                } label: {
                    if action == .builtIn(builtIn) {
                        Label(builtIn.title, systemImage: "checkmark")
                    } else {
                        Text(builtIn.title)
                    }
                }
            }

            Divider()

            Button {
                isRecordingShortcut = true
            } label: {
                if case .shortcut(let existing) = action {
                    Label(
                        AppLanguage.localized("Phím tắt: \(existing.displayString)…"),
                        systemImage: "keyboard"
                    )
                } else {
                    Label("Ghi phím tắt…", systemImage: "keyboard")
                }
            }

            Button {
                chooseApplication()
            } label: {
                Label("Mở ứng dụng…", systemImage: "app.badge")
            }

            Button {
                if case .openURL(let current) = action {
                    urlDraft = current
                } else {
                    urlDraft = "https://"
                }
                isEditingURL = true
            } label: {
                Label("Mở liên kết (URL)…", systemImage: "link")
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: actionSymbolName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(action.displayTitle)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.accentColor.opacity(0.12))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.30), lineWidth: 0.5)
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .popover(isPresented: $isRecordingShortcut, arrowEdge: .bottom) {
            ShortcutRecorderPopover(
                currentShortcut: {
                    if case .shortcut(let s) = action { return s }
                    return nil
                }(),
                onRecord: { shortcut in
                    onSelect(.shortcut(shortcut))
                    isRecordingShortcut = false
                },
                onCancel: {
                    isRecordingShortcut = false
                }
            )
        }
        .sheet(isPresented: $isEditingURL) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Mở liên kết (URL)")
                    .font(.headline)
                Text("Nhập địa chỉ web hoặc deep link (ví dụ https://..., notion://..., raycast://...).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("https://", text: $urlDraft)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Spacer()
                    Button("Hủy") {
                        isEditingURL = false
                    }
                    Button("Lưu") {
                        let trimmed = urlDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            onSelect(.openURL(trimmed))
                        }
                        isEditingURL = false
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(urlDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(20)
            .frame(width: 360)
        }
    }

    private var actionSymbolName: String {
        switch action {
        case .builtIn: return "sparkles"
        case .shortcut: return "keyboard"
        case .openApp: return "app.badge"
        case .openURL: return "link"
        case .disabled: return "nosign"
        }
    }

    private func chooseApplication() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url {
            let displayName = FileManager.default.displayName(atPath: url.path)
                .replacingOccurrences(of: ".app", with: "")
            onSelect(.openApp(bundlePath: url.path, displayName: displayName))
        }
    }
}

/// Interactive sheet that records a touch path directly from Magic Mouse and binds it to an action.
struct CustomGestureRecorderSheet: View {
    @ObservedObject var settings: GestureSettings
    @ObservedObject var engine: GestureEngine
    let onDismiss: () -> Void

    @State private var name: String = ""
    @State private var selectedAction: GestureAction = .builtIn(.missionControl)
    @State private var liveFingerCount: Int = 0
    @State private var livePoints: [NormalizedTouchPoint] = []
    @State private var capturedFingerCount: Int = 0
    @State private var capturedTemplate: [NormalizedTouchPoint]?
    @State private var recordError: String?
    @State private var duplicateWarning: String?
    @State private var isListening: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ghi thao tác mới")
                        .font(.title3.weight(.semibold))
                    Text("Vuốt trên bề mặt Magic Mouse để lưu hình dạng thao tác, sau đó gán chức năng.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            HStack(alignment: .top, spacing: 18) {
                // Left: Live Magic Mouse Recording Surface
                VStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(Color.primary.opacity(0.045))
                            .overlay(
                                RoundedRectangle(cornerRadius: 24, style: .continuous)
                                    .strokeBorder(
                                        isListening ? Color.accentColor.opacity(0.65) : Color.primary.opacity(0.12),
                                        lineWidth: isListening ? 1.5 : 0.75
                                    )
                            )

                        if let template = capturedTemplate {
                            CustomGesturePathPreview(
                                points: template,
                                isNormalized: true,
                                strokeWidth: 3.5,
                                accent: .green
                            )
                            .padding(18)
                        } else if !livePoints.isEmpty {
                            CustomGesturePathPreview(
                                points: livePoints,
                                isNormalized: false,
                                strokeWidth: 3.5,
                                accent: .accentColor
                            )
                            .padding(14)
                        } else {
                            VStack(spacing: 8) {
                                Image(systemName: "hand.draw.fill")
                                    .font(.system(size: 26))
                                    .foregroundStyle(Color.accentColor.opacity(0.8))
                                Text("Vuốt trên Magic Mouse")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(16)
                        }

                        // Finger badge in corner
                        let shownFingers = capturedTemplate != nil ? capturedFingerCount : liveFingerCount
                        if shownFingers > 0 {
                            VStack {
                                HStack {
                                    Spacer()
                                    Text("\(shownFingers)F")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(capturedTemplate != nil ? Color.green : Color.accentColor))
                                }
                                Spacer()
                            }
                            .padding(10)
                        }
                    }
                    .frame(width: 176, height: 220)

                    Button {
                        resetCaptureAndListen()
                    } label: {
                        Label(
                            capturedTemplate == nil ? "Đang chờ vuốt…" : "Ghi lại thao tác",
                            systemImage: "arrow.counterclockwise"
                        )
                        .font(.caption.weight(.medium))
                    }
                    .controlSize(.small)
                    .disabled(capturedTemplate == nil && isListening)
                }

                // Right: Configuration (Name + Action + Warnings)
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Tên thao tác")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        TextField("Ví dụ: Vẽ chữ L mở Notion", text: $name)
                            .textFieldStyle(.roundedBorder)
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text("Chức năng khi nhận diện")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        CustomGestureActionMenu(action: selectedAction) { newAction in
                            selectedAction = newAction
                        }
                    }

                    if let recordError {
                        Label(recordError, systemImage: "exclamationmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let duplicateWarning {
                        Label(duplicateWarning, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if capturedTemplate != nil && capturedFingerCount == 1 {
                        Label("Thao tác 1 ngón có thể đụng với cuộn mặc định. Khuyến nghị dùng 2–3 ngón.", systemImage: "info.circle")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            HStack {
                Spacer()
                Button("Hủy") {
                    stopRecordingAndDismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Lưu thao tác") {
                    saveGesture()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(capturedTemplate == nil)
            }
        }
        .padding(22)
        .frame(width: 500, height: 370)
        .onAppear {
            startListening()
        }
        .onDisappear {
            engine.stopCustomGestureRecording()
        }
    }

    private func startListening() {
        isListening = true
        recordError = nil
        engine.startCustomGestureRecording(
            onLivePath: { fingers, points in
                Task { @MainActor in
                    liveFingerCount = fingers
                    livePoints = points
                }
            },
            onCompleted: { fingers, points in
                Task { @MainActor in
                    handleCapturedPath(fingers: fingers, points: points)
                }
            }
        )
    }

    private func resetCaptureAndListen() {
        capturedTemplate = nil
        capturedFingerCount = 0
        livePoints = []
        liveFingerCount = 0
        duplicateWarning = nil
        recordError = nil
        startListening()
    }

    private func handleCapturedPath(fingers: Int, points: [NormalizedTouchPoint]) {
        guard let template = CustomGestureMatcher.makeTemplate(from: points) else {
            livePoints = []
            liveFingerCount = 0
            recordError = AppLanguage.localized("Quãng vuốt quá ngắn, hãy vuốt rõ ràng hơn trên mặt chuột.")
            return
        }

        engine.stopCustomGestureRecording()
        isListening = false
        recordError = nil
        capturedFingerCount = min(max(fingers, 1), 4)
        capturedTemplate = template

        if let dup = CustomGestureMatcher.closestDuplicate(
            template: template,
            fingerCount: capturedFingerCount,
            existing: settings.customGestures
        ) {
            duplicateWarning = AppLanguage.localized("Thao tác này khá giống \"\(dup.gesture.name)\". Bạn nên vẽ hình khác rõ ràng hơn.")
        } else {
            duplicateWarning = nil
        }

        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            name = AppLanguage.localized("Thao tác \(capturedFingerCount) ngón #\(settings.customGestures.count + 1)")
        }
    }

    private func saveGesture() {
        guard let template = capturedTemplate else { return }
        let finalName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let gesture = CustomGesture(
            name: finalName.isEmpty
                ? AppLanguage.localized("Thao tác \(capturedFingerCount) ngón")
                : finalName,
            isEnabled: true,
            fingerCount: capturedFingerCount,
            templatePoints: template,
            action: selectedAction
        )
        settings.addCustomGesture(gesture)
        stopRecordingAndDismiss()
    }

    private func stopRecordingAndDismiss() {
        engine.stopCustomGestureRecording()
        onDismiss()
    }
}
