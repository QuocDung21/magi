import AppKit
import Combine
import SwiftUI
import os

struct SwitcherAppItem: Identifiable, Equatable {
    let pid: pid_t
    let name: String
    let icon: NSImage
    let bundleIdentifier: String?
    let isFrontmost: Bool

    var id: pid_t { pid }

    static func == (lhs: SwitcherAppItem, rhs: SwitcherAppItem) -> Bool {
        lhs.pid == rhs.pid && lhs.name == rhs.name && lhs.isFrontmost == rhs.isFrontmost
    }
}

@MainActor
final class AppSwitcherHUDModel: ObservableObject {
    @Published var apps: [SwitcherAppItem] = []
    @Published var selectedIndex: Int = 0
    @Published var isHoveringPanel: Bool = false
    @Published var isPresented: Bool = false

    var selectedApp: SwitcherAppItem? {
        guard apps.indices.contains(selectedIndex) else { return nil }
        return apps[selectedIndex]
    }
}

/// Native-styled, zero-glitch App Switcher HUD (never holds virtual ⌘ modifier keys).
/// Supports 2-finger swipe to open/step, 1-finger swipe to browse, hover/click or brief pause to switch.
@MainActor
final class AppSwitcherHUDController {
    static let shared = AppSwitcherHUDController()

    private nonisolated static let visibilityLock = OSAllocatedUnfairLock<Bool>(initialState: false)
    nonisolated static var isHUDVisible: Bool {
        visibilityLock.withLock { $0 }
    }

    private let model = AppSwitcherHUDModel()
    private var panel: NSPanel?
    private var mruPIDs: [pid_t] = []
    private var workspaceObserver: NSObjectProtocol?
    private var autoCommitWorkItem: DispatchWorkItem?
    private var outsideClickMonitor: Any?
    private var keyMonitor: Any?
    private(set) var isVisible: Bool = false {
        didSet {
            let visible = isVisible
            Self.visibilityLock.withLock { $0 = visible }
        }
    }

    static let autoCommitDelay: TimeInterval = 1.25

    private init() {
        if let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier {
            mruPIDs = [frontPID]
        }
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.activationPolicy == .regular
            else { return }
            let pid = app.processIdentifier
            Task { @MainActor [weak self] in
                self?.recordActivatedPID(pid)
            }
        }
    }

    deinit {
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
    }

    nonisolated static func sortPIDsByMRU(_ runningPIDs: [pid_t], mruOrder: [pid_t]) -> [pid_t] {
        let mruRank = Dictionary(uniqueKeysWithValues: mruOrder.enumerated().map { ($1, $0) })
        return runningPIDs.sorted { lhs, rhs in
            let lRank = mruRank[lhs] ?? Int.max
            let rRank = mruRank[rhs] ?? Int.max
            if lRank != rRank {
                return lRank < rRank
            }
            return lhs < rhs
        }
    }

    nonisolated static func nextIndex(current: Int, count: Int, reverse: Bool) -> Int {
        guard count > 0 else { return 0 }
        let delta = reverse ? -1 : 1
        return (current + delta + count) % count
    }

    func step(reverse: Bool) {
        if !isVisible {
            let items = currentRunningRegularApps()
            guard !items.isEmpty else { return }
            model.apps = items
            model.isHoveringPanel = false
            if items.count == 1 {
                model.selectedIndex = 0
            } else {
                model.selectedIndex = reverse ? (items.count - 1) : 1
            }
            showPanel()
        } else {
            guard !model.apps.isEmpty else {
                dismiss()
                return
            }
            model.selectedIndex = Self.nextIndex(
                current: model.selectedIndex,
                count: model.apps.count,
                reverse: reverse
            )
        }

        scheduleAutoCommit()
    }

    func selectAndActivate(index: Int) {
        guard model.apps.indices.contains(index) else {
            dismiss()
            return
        }
        let targetPID = model.apps[index].pid
        dismiss()
        activateApplication(pid: targetPID)
    }

    func commitCurrentSelection() {
        guard isVisible, let selected = model.selectedApp else {
            dismiss()
            return
        }
        let targetPID = selected.pid
        dismiss()
        activateApplication(pid: targetPID)
    }

    func dismiss() {
        cancelAutoCommit()
        removeInteractionMonitors()
        isVisible = false
        model.isPresented = false
        model.isHoveringPanel = false
        panel?.orderOut(nil)
    }

    func forceReleaseOnTermination() {
        dismiss()
    }

    private func recordActivatedPID(_ pid: pid_t) {
        mruPIDs.removeAll { $0 == pid }
        mruPIDs.insert(pid, at: 0)
        if mruPIDs.count > 64 {
            mruPIDs.removeLast(mruPIDs.count - 64)
        }
    }

    private func currentRunningRegularApps() -> [SwitcherAppItem] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if let frontPID, frontPID != ownPID {
            recordActivatedPID(frontPID)
        }

        let running = NSWorkspace.shared.runningApplications.filter { app in
            app.activationPolicy == .regular &&
            !app.isTerminated &&
            app.processIdentifier != ownPID
        }

        let byPID = Dictionary(uniqueKeysWithValues: running.map { ($0.processIdentifier, $0) })
        let sortedPIDs = Self.sortPIDsByMRU(Array(byPID.keys), mruOrder: mruPIDs)

        return sortedPIDs.compactMap { pid in
            guard let app = byPID[pid] else { return nil }
            let name = app.localizedName ?? app.bundleIdentifier ?? "App"
            let icon = app.icon ?? NSWorkspace.shared.icon(forFile: "/System/Applications/Finder.app")
            return SwitcherAppItem(
                pid: pid,
                name: name,
                icon: icon,
                bundleIdentifier: app.bundleIdentifier,
                isFrontmost: pid == frontPID
            )
        }
    }

    private func activateApplication(pid: pid_t) {
        guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { return }
        if app.isHidden {
            app.unhide()
        }
        app.activate(options: [.activateAllWindows])
        recordActivatedPID(pid)
    }

    private func ensurePanel() -> NSPanel {
        if let panel {
            return panel
        }

        let hudView = AppSwitcherHUDView(
            model: model,
            onHoverChanged: { [weak self] hovering in
                self?.handleHoverChanged(hovering)
            },
            onSelectIndex: { [weak self] index in
                self?.selectAndActivate(index: index)
            },
            onHighlightIndex: { [weak self] index in
                self?.model.selectedIndex = index
            }
        )

        let hosting = NSHostingView(rootView: hudView)
        let newPanel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 196),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = false
        newPanel.level = .floating
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        newPanel.hidesOnDeactivate = false
        newPanel.isMovableByWindowBackground = false
        newPanel.contentView = hosting
        self.panel = newPanel
        return newPanel
    }

    private func showPanel() {
        let panel = ensurePanel()
        let visibleCount = min(max(model.apps.count, 1), 8)
        let cardWidth = CGFloat(visibleCount) * 124 + 36
        let shadowPaddingX: CGFloat = 56
        let contentHeight: CGFloat = 204
        let targetScreen = NSScreen.screens.first {
            NSMouseInRect(NSEvent.mouseLocation, $0.frame, false)
        } ?? NSScreen.main

        if let screenFrame = targetScreen?.visibleFrame {
            let maxWidth = max(240, screenFrame.width - 64)
            let width = min(cardWidth + shadowPaddingX, maxWidth)
            let originX = screenFrame.midX - width / 2
            let originY = screenFrame.midY - contentHeight / 2
            panel.setFrame(NSRect(x: originX, y: originY, width: width, height: contentHeight), display: true)
        }

        model.isPresented = false
        panel.orderFrontRegardless()
        isVisible = true
        installInteractionMonitors()

        withAnimation(.spring(response: 0.20, dampingFraction: 0.84)) {
            model.isPresented = true
        }
    }

    private func handleHoverChanged(_ hovering: Bool) {
        model.isHoveringPanel = hovering
        if hovering {
            cancelAutoCommit()
        } else if isVisible {
            scheduleAutoCommit()
        }
    }

    private func scheduleAutoCommit() {
        cancelAutoCommit()
        guard !model.isHoveringPanel else { return }
        let item = DispatchWorkItem { [weak self] in
            self?.commitCurrentSelection()
        }
        autoCommitWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.autoCommitDelay, execute: item)
    }

    private func cancelAutoCommit() {
        autoCommitWorkItem?.cancel()
        autoCommitWorkItem = nil
    }

    private func installInteractionMonitors() {
        removeInteractionMonitors()

        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isVisible, let panel = self.panel else { return }
                let clickLocation = NSEvent.mouseLocation
                if !panel.frame.contains(clickLocation) {
                    self.dismiss()
                }
            }
        }

        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            Task { @MainActor [weak self] in
                guard let self, self.isVisible else { return }
                switch event.keyCode {
                case 53: // Escape
                    self.dismiss()
                case 36, 76, 49: // Return, Enter, Space
                    self.commitCurrentSelection()
                case 123: // Left arrow
                    self.step(reverse: true)
                case 124: // Right arrow
                    self.step(reverse: false)
                default:
                    break
                }
            }
        }
    }

    private func removeInteractionMonitors() {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}

private struct AppSwitcherHUDView: View {
    @ObservedObject var model: AppSwitcherHUDModel
    let onHoverChanged: (Bool) -> Void
    let onSelectIndex: (Int) -> Void
    let onHighlightIndex: (Int) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(model.apps.enumerated()), id: \.element.id) { index, app in
                        AppSwitcherTile(
                            app: app,
                            isSelected: index == model.selectedIndex,
                            onSelect: { onSelectIndex(index) },
                            onHover: { onHighlightIndex(index) }
                        )
                        .id(app.id)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .onChange(of: model.selectedIndex) { _, newIndex in
                if model.apps.indices.contains(newIndex) {
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo(model.apps[newIndex].id, anchor: .center)
                    }
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.28),
                                    Color.primary.opacity(0.10)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )
                .shadow(color: Color.black.opacity(0.30), radius: 22, x: 0, y: 12)
        )
        .padding(.horizontal, 26)
        .padding(.vertical, 20)
        .scaleEffect(model.isPresented ? 1.0 : 0.94)
        .opacity(model.isPresented ? 1.0 : 0.0)
        .onHover { hovering in
            onHoverChanged(hovering)
        }
    }
}

private struct AppSwitcherTile: View {
    let app: SwitcherAppItem
    let isSelected: Bool
    let onSelect: () -> Void
    let onHover: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 6) {
                Image(nsImage: app.icon)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 84, height: 84)
                    .shadow(
                        color: Color.black.opacity(isSelected ? 0.28 : 0.14),
                        radius: isSelected ? 10 : 5,
                        x: 0,
                        y: isSelected ? 5 : 2
                    )
                    .scaleEffect(isSelected ? 1.07 : 0.96)
                    .offset(y: isSelected ? -2 : 0)

                Text(app.name)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(width: 98)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 10)
            .frame(width: 112, height: 130)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.22) : Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(
                                isSelected ? Color.accentColor.opacity(0.68) : Color.clear,
                                lineWidth: 1.5
                            )
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                onHover()
            }
        }
        .animation(.spring(response: 0.18, dampingFraction: 0.78), value: isSelected)
    }
}
