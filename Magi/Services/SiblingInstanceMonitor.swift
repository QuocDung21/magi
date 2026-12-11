import AppKit
import Combine
import Foundation

/// Event-driven detector that warns when both Magi Release and Magi Dev run simultaneously,
/// avoiding duplicate CGEventTap / MultitouchSupport gesture execution.
@MainActor
final class SiblingInstanceMonitor: ObservableObject {
    @Published private(set) var isSiblingRunning: Bool = false

    let siblingBundleIdentifier: String
    let siblingDisplayName: String

    private var launchObserver: NSObjectProtocol?
    private var terminateObserver: NSObjectProtocol?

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
        }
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
