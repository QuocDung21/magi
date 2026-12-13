import AppKit
import SwiftUI

struct GestureActionMenu: View {
    let label: LocalizedStringKey?
    let gesture: RecognizedGesture
    @ObservedObject var settings: GestureSettings
    @State private var isRecordingShortcut = false

    private var currentAction: GestureAction {
        settings.action(for: gesture)
    }

    private var isCustomized: Bool {
        settings.isActionCustomized(for: gesture)
    }

    var body: some View {
        HStack(spacing: 6) {
            if let label {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Menu {
                ForEach(BuiltInGestureAction.allCases) { builtIn in
                    Button {
                        settings.setAction(.builtIn(builtIn), for: gesture)
                    } label: {
                        if currentAction == .builtIn(builtIn) {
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
                    if case .shortcut(let existing) = currentAction {
                        Label(
                            AppLanguage.localized("Phím tắt: \(existing.displayString)…"),
                            systemImage: "keyboard"
                        )
                    } else {
                        Label("Ghi phím tắt…", systemImage: "keyboard")
                    }
                }

                Button {
                    settings.setAction(.disabled, for: gesture)
                } label: {
                    if currentAction == .disabled {
                        Label("Không làm gì", systemImage: "checkmark")
                    } else {
                        Text("Không làm gì")
                    }
                }

                if isCustomized {
                    Divider()
                    Button("Đặt lại mặc định") {
                        settings.resetAction(for: gesture)
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    if case .shortcut = currentAction {
                        Image(systemName: "keyboard")
                            .font(.caption2)
                    }
                    Text(currentAction.displayTitle)
                        .font(.caption.weight(isCustomized ? .semibold : .regular))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isCustomized ? Color.accentColor.opacity(0.14) : Color(nsColor: .quaternaryLabelColor).opacity(0.28))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(isCustomized ? Color.accentColor.opacity(0.4) : Color.clear, lineWidth: 1)
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .popover(isPresented: $isRecordingShortcut, arrowEdge: .bottom) {
                ShortcutRecorderPopover(
                    currentShortcut: {
                        if case .shortcut(let s) = currentAction { return s }
                        return nil
                    }(),
                    onRecord: { shortcut in
                        settings.setAction(.shortcut(shortcut), for: gesture)
                        isRecordingShortcut = false
                    },
                    onCancel: {
                        isRecordingShortcut = false
                    }
                )
            }
        }
    }
}

private struct ShortcutRecorderPopover: View {
    let currentShortcut: CustomShortcut?
    let onRecord: (CustomShortcut) -> Void
    let onCancel: () -> Void

    @State private var monitor: Any?
    @State private var hintMessage: LocalizedStringKey = "Nhấn tổ hợp phím muốn gán (VD: ⌘W, ⌃⇥)…"

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "keyboard.badge.ellipsis")
                    .foregroundStyle(Color.accentColor)
                Text("Ghi phím tắt tùy chỉnh")
                    .font(.subheadline.weight(.semibold))
            }

            Text(currentShortcut?.displayString ?? "Đang chờ phím…")
                .font(.title3.monospaced().weight(.semibold))
                .foregroundStyle(currentShortcut == nil ? .secondary : .primary)
                .frame(minWidth: 160)
                .padding(.vertical, 8)
                .padding(.horizontal, 14)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 1.5)
                )

            Text(hintMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            HStack {
                Button("Hủy (Esc)") {
                    onCancel()
                }
                .controlSize(.small)
            }
        }
        .padding(16)
        .frame(width: 260)
        .onAppear {
            startListening()
        }
        .onDisappear {
            stopListening()
        }
    }

    private func startListening() {
        stopListening()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 && event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                onCancel()
                return nil
            }
            if let shortcut = CustomShortcut.from(event: event) {
                onRecord(shortcut)
                return nil
            }
            hintMessage = "Hãy giữ ít nhất một phím bổ trợ (⌘, ⌥, ⌃, ⇧) hoặc phím F1–F12."
            return nil
        }
    }

    private func stopListening() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}
