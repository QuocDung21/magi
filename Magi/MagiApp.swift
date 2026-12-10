import AppKit
import SwiftUI

@MainActor
final class AppState {
    static let shared = AppState()

    let settings: GestureSettings
    let engine: GestureEngine
    private var settingsWindow: NSWindow?

    private init() {
        let gestureSettings = GestureSettings()
        self.settings = gestureSettings
        self.engine = GestureEngine(settings: gestureSettings)
    }

    func showSettingsWindow() {
        if settingsWindow == nil {
            let rootView = SettingsView(settings: settings, engine: engine)
            let hostingController = NSHostingController(rootView: rootView)
            let window = NSWindow(contentViewController: hostingController)
            window.title = "Magi — Cài đặt Magic Mouse"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.setContentSize(NSSize(width: 820, height: 650))
            window.minSize = NSSize(width: 800, height: 620)
            window.isReleasedWhenClosed = false
            window.titlebarAppearsTransparent = false
            window.center()
            settingsWindow = window
        }

        NSApplication.shared.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
        settingsWindow?.orderFrontRegardless()
    }
}

final class MagiAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let state = AppState.shared
        state.engine.start()

        // Automatically open Settings on first launch if Accessibility is not yet trusted
        if !state.engine.isAccessibilityGranted {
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
        AppState.shared.engine.stop()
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
                onOpenSettings: {
                    appState.showSettingsWindow()
                }
            )
        } label: {
            Image(systemName: settings.isEnabled ? "computermouse.fill" : "computermouse")
        }
        .menuBarExtraStyle(.window)
    }
}
