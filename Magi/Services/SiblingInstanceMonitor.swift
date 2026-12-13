import AppKit
import Combine
import Foundation
import SwiftUI

/// Event-driven detector that warns when both Magi Release and Magi Dev run simultaneously,
/// avoiding duplicate CGEventTap / MultitouchSupport gesture execution.
@MainActor
final class SiblingInstanceMonitor: ObservableObject {
    @Published private(set) var isSiblingRunning: Bool = false

    let siblingBundleIdentifier: String
    let siblingDisplayName: String

    private var launchObserver: NSObjectProtocol?
    private var terminateObserver: NSObjectProtocol?
    private var conflictWindow: NSWindow?

    init(
        siblingBundleIdentifier: String = AppEnvironment.current.siblingBundleIdentifier,
        siblingDisplayName: String = AppEnvironment.current.siblingDisplayName
    ) {
        self.siblingBundleIdentifier = siblingBundleIdentifier
        self.siblingDisplayName = siblingDisplayName
    }

    deinit {
        if let launchObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(launchObserver)
        }
        if let terminateObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(terminateObserver)
        }
    }

    func start() {
        refresh()
        guard launchObserver == nil else { return }

        let center = NSWorkspace.shared.notificationCenter
        launchObserver = center.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
        terminateObserver = center.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    func stop() {
        dismissConflictAlert()
        let center = NSWorkspace.shared.notificationCenter
        if let launchObserver {
            center.removeObserver(launchObserver)
            self.launchObserver = nil
        }
        if let terminateObserver {
            center.removeObserver(terminateObserver)
            self.terminateObserver = nil
        }
    }

    func refresh() {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: siblingBundleIdentifier)
        let active = running.contains { !$0.isTerminated }
        if isSiblingRunning != active {
            isSiblingRunning = active
            if active {
                presentConflictAlert()
            } else {
                dismissConflictAlert()
            }
        }
    }

    private func presentConflictAlert() {
        if let existing = conflictWindow {
            NSApplication.shared.activate()
            existing.makeKeyAndOrderFront(nil)
            existing.orderFrontRegardless()
            return
        }

        let currentAppName = AppEnvironment.current.displayName
        let modalView = SiblingConflictModalView(
            currentDisplayName: currentAppName,
            siblingDisplayName: siblingDisplayName,
            onQuitSibling: { [weak self] in
                self?.dismissConflictAlert()
                self?.terminateSibling()
            },
            onContinue: { [weak self] in
                self?.dismissConflictAlert()
            }
        )
        .environment(\.locale, AppLanguage.activeLocale)

        let hostingController = NSHostingController(rootView: modalView)
        let window = NSWindow(contentViewController: hostingController)
        window.title = ""
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.setContentSize(NSSize(width: 440, height: 290))
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.level = .floating
        window.center()

        conflictWindow = window
        NSApplication.shared.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func dismissConflictAlert() {
        conflictWindow?.close()
        conflictWindow = nil
    }

    func terminateSibling() {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: siblingBundleIdentifier)
        for app in running where !app.isTerminated {
            _ = app.terminate()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.refresh()
        }
    }
}

private struct SiblingConflictModalView: View {
    let currentDisplayName: String
    let siblingDisplayName: String
    let onQuitSibling: () -> Void
    let onContinue: () -> Void

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
                .ignoresSafeArea()

            RadialGradient(
                colors: [
                    Color.orange.opacity(0.16),
                    Color.orange.opacity(0.03),
                    Color.clear
                ],
                center: UnitPoint(x: 0.5, y: 0.08),
                startRadius: 16,
                endRadius: 260
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                // Warning icon badge
                ZStack {
                    Circle()
                        .fill(Color.orange.opacity(0.15))
                        .frame(width: 56, height: 56)

                    Circle()
                        .strokeBorder(Color.orange.opacity(0.32), lineWidth: 1.25)
                        .frame(width: 56, height: 56)

                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(.orange)
                }

                // Title & explanation
                VStack(spacing: 6) {
                    Text(AppLanguage.localized("Đang chạy song song với \(siblingDisplayName)"))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)

                    Text(AppLanguage.localized("Chạy cùng lúc bản Dev và Release có thể gây nhân đôi thao tác chuột. Bạn nên thoát \(siblingDisplayName) trước khi tiếp tục."))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // Active instances pill strip
                HStack(spacing: 8) {
                    instanceChip(name: currentDisplayName, tint: .green)
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                    instanceChip(name: siblingDisplayName, tint: .orange)
                }

                // Action buttons
                HStack(spacing: 10) {
                    Button {
                        onContinue()
                    } label: {
                        Text(AppLanguage.localized("Tiếp tục"))
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)

                    Button {
                        onQuitSibling()
                    } label: {
                        Text(AppLanguage.localized("Thoát \(siblingDisplayName)"))
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .controlSize(.large)
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 28)
            .padding(.top, 30)
            .padding(.bottom, 22)
        }
        .frame(width: 440, height: 290)
    }

    private func instanceChip(name: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(tint)
                .frame(width: 6.5, height: 6.5)
            Text(name)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(Color.primary.opacity(0.055))
                .overlay(
                    Capsule()
                        .strokeBorder(tint.opacity(0.28), lineWidth: 0.75)
                )
        )
    }
}
