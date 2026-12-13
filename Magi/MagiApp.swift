import AppKit
import SwiftUI

@MainActor
final class AppState {
    static let shared = AppState()

    let settings: GestureSettings
    let engine: GestureEngine
    let resourceMonitor = ResourceMonitor()
    let siblingMonitor = SiblingInstanceMonitor()
    let updateChecker = UpdateChecker()
    private var settingsWindow: NSWindow?
    private var settingsWindowCloseObserver: NSObjectProtocol?
    private var onboardingWindow: NSWindow?
    private var onboardingWindowCloseObserver: NSObjectProtocol?

    private init() {
        let gestureSettings = GestureSettings()
        let gestureEngine = GestureEngine(settings: gestureSettings)
        self.settings = gestureSettings
        self.engine = gestureEngine
        self.settings.onLanguageChanged = { [weak self] in
            self?.updateSettingsWindowTitle()
        }
        self.resourceMonitor.setContextProvider { [weak gestureEngine] in
            gestureEngine?.diagnosticContext() ?? ResourceMonitor.DiagnosticContext()
        }
    }

    func startResourceMonitoring() {
        resourceMonitor.start()
    }

    func stopResourceMonitoring() {
        resourceMonitor.stop()
    }

    func showSettingsWindow() {
        if settingsWindow == nil {
            let rootView = SettingsView(
                settings: settings,
                engine: engine,
                resourceMonitor: resourceMonitor,
                updateChecker: updateChecker,
                onShowOnboarding: { [weak self] in
                    self?.showOnboardingWindow()
                }
            )
            let hostingController = NSHostingController(rootView: rootView)
            let window = NSWindow(contentViewController: hostingController)
            window.title = currentSettingsWindowTitle()
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.setContentSize(NSSize(width: 860, height: 680))
            window.minSize = NSSize(width: 840, height: 650)
            window.isReleasedWhenClosed = false
            window.titlebarAppearsTransparent = false
            window.center()
            settingsWindow = window
            settingsWindowCloseObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.updateVisualizerVisibility(closing: window)
                }
            }
        }

        engine.isVisualizerVisible = true
        NSApplication.shared.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
        settingsWindow?.orderFrontRegardless()

        // Absorb one-time SwiftUI/Metal window allocation into RAM baseline
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.resourceMonitor.noteFirstSettingsWindowOpen()
        }
    }

    func showOnboardingWindow() {
        if onboardingWindow == nil {
            let rootView = OnboardingView(
                settings: settings,
                engine: engine,
                onFinish: { [weak self] openSettings in
                    self?.closeOnboardingWindow()
                    if openSettings {
                        self?.showSettingsWindow()
                    }
                }
            )
            let hostingController = NSHostingController(rootView: rootView)
            let window = NSWindow(contentViewController: hostingController)
            window.title = ""
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.setContentSize(NSSize(width: 620, height: 460))
            window.isReleasedWhenClosed = false
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.center()
            onboardingWindow = window
            onboardingWindowCloseObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.updateVisualizerVisibility(closing: window)
                }
            }
        }

        engine.isVisualizerVisible = true
        NSApplication.shared.activate()
        onboardingWindow?.makeKeyAndOrderFront(nil)
        onboardingWindow?.orderFrontRegardless()
    }

    func closeOnboardingWindow() {
        onboardingWindow?.close()
    }

    private func currentSettingsWindowTitle() -> String {
        AppEnvironment.current.isDev
            ? AppLanguage.localized("Magi Dev — Cài đặt Magic Mouse")
            : AppLanguage.localized("Magi — Cài đặt Magic Mouse")
    }

    private func updateSettingsWindowTitle() {
        settingsWindow?.title = currentSettingsWindowTitle()
    }

    private func updateVisualizerVisibility(closing closingWindow: NSWindow) {
        let settingsVisible = (settingsWindow != closingWindow) && (settingsWindow?.isVisible == true)
        let onboardingVisible = (onboardingWindow != closingWindow) && (onboardingWindow?.isVisible == true)
        engine.isVisualizerVisible = settingsVisible || onboardingVisible
    }
}

final class MagiAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        HotReloadSupport.loadIfAvailable()
        let state = AppState.shared
        _ = AppSwitcherHUDController.shared
        state.engine.start()
        state.settings.startCursorSpeedManagement()
        state.startResourceMonitoring()
        state.siblingMonitor.start()

        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            state.updateChecker.checkOnLaunchIfNeeded()
        }

        // First launch: show interactive Onboarding; subsequent launches open Settings only if Accessibility is needed and missing
        if !state.settings.hasCompletedOnboarding {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                state.showOnboardingWindow()
            }
        } else if state.settings.requiresAccessibility && !state.engine.isAccessibilityGranted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                state.showSettingsWindow()
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        AppState.shared.showSettingsWindow()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppSwitcherHUDController.shared.forceReleaseOnTermination()
        AppState.shared.settings.stopCursorSpeedManagement()
        AppState.shared.engine.stop()
        AppState.shared.stopResourceMonitoring()
        AppState.shared.siblingMonitor.stop()
    }
}

@main
struct MagiApp: App {
    @NSApplicationDelegateAdaptor(MagiAppDelegate.self) private var appDelegate
    private let appState = AppState.shared
    @ObservedObject private var settings = AppState.shared.settings

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(
                settings: settings,
                engine: appState.engine,
                updateChecker: appState.updateChecker,
                onOpenSettings: {
                    appState.showSettingsWindow()
                }
            )
            .environment(\.locale, settings.appLanguage.locale)
        } label: {
            if AppEnvironment.current.isDev {
                Image(nsImage: MenuBarDevIcon.image(isEnabled: settings.isAnyFeatureActive))
            } else {
                Image(systemName: settings.isAnyFeatureActive ? "computermouse.fill" : "computermouse")
            }
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
private enum MenuBarDevIcon {
    private static let enabledImage = render(symbolName: "computermouse.fill")
    private static let disabledImage = render(symbolName: "computermouse")

    static func image(isEnabled: Bool) -> NSImage {
        isEnabled ? enabledImage : disabledImage
    }

    private static func render(symbolName: String) -> NSImage {
        let size = NSSize(width: 42, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            // 1. Draw the Magic Mouse SF Symbol on the left
            let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
            if let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Magi Dev")?
                .withSymbolConfiguration(config) {
                let symSize = symbol.size
                let symOrigin = NSPoint(
                    x: 1,
                    y: (rect.height - symSize.height) / 2
                )
                symbol.draw(
                    in: NSRect(origin: symOrigin, size: symSize),
                    from: .zero,
                    operation: .sourceOver,
                    fraction: 1.0
                )
            }

            // 2. Draw a compact template "DEV" pill badge on the right (solid pill with punched-out text)
            let badgeRect = NSRect(x: 17, y: 3.5, width: 24, height: 11)
            let badgePath = NSBezierPath(roundedRect: badgeRect, xRadius: 3, yRadius: 3)
            NSColor.black.setFill()
            badgePath.fill()

            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 7.5, weight: .heavy),
                .foregroundColor: NSColor.black
            ]
            let text = NSString(string: "DEV")
            let textSize = text.size(withAttributes: attrs)
            let textOrigin = NSPoint(
                x: badgeRect.midX - textSize.width / 2,
                y: badgeRect.midY - textSize.height / 2 + 0.3
            )

            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            text.draw(at: textOrigin, withAttributes: attrs)
            NSGraphicsContext.restoreGraphicsState()

            return true
        }
        image.isTemplate = true
        return image
    }
}
