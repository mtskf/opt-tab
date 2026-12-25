import AppKit
import OptTabCore
import os

/// Connects the hotkeys, the switch state, the panel and the Accessibility calls.
@MainActor
final class SwitchController {
    private let log = Logger(subsystem: "local.opttab", category: "switch")
    private let panel = SwitcherPanel()
    private var state = SwitchState<AppWindow>()
    private var timer: Timer?
    private var hotkeys: HotkeyManager?
    private let onMissingPermission: () -> Void
    /// Off the main thread, so that a slow app cannot freeze the panel's fade.
    /// Serial, so that a new switch sees the result of the last one.
    private let accessibility = DispatchQueue(label: "local.opttab.accessibility", qos: .userInteractive)

    var hotkeysRegistered: Bool { hotkeys?.isRegistered ?? false }

    init(onMissingPermission: @escaping () -> Void) {
        self.onMissingPermission = onMissingPermission
        hotkeys = HotkeyManager { [weak self] in self?.handle($0) }
        panel.onClick = { [weak self] index in
            guard let self, let window = state.choose(index) else { return }
            finish(activating: window)
        }
    }

    /// Switches without the panel. Used by the menu, where Option is not held.
    func switchNow(_ direction: Direction, in app: NSRunningApplication?) {
        guard let app, begin(direction, in: app), let window = state.commit() else { return }
        finish(activating: window)
    }

    private func handle(_ action: HotkeyManager.Action) {
        switch action {
        case .next, .previous:
            let direction: Direction = action == .next ? .next : .previous
            if state.isActive {
                move(direction)
            } else if let app = NSWorkspace.shared.frontmostApplication, begin(direction, in: app) {
                hotkeys?.setPanelKeysEnabled(true)
                startTimer()
                tick()
            }
        case .left: move(.previous)
        case .right: move(.next)
        case .cancel:
            state.cancel()
            finish(activating: nil)
        }
    }

    private func begin(_ direction: Direction, in app: NSRunningApplication) -> Bool {
        guard AXIsProcessTrusted() else {
            log.error("Accessibility permission is missing")
            onMissingPermission()
            return false
        }
        let pid = app.processIdentifier
        guard pid != ProcessInfo.processInfo.processIdentifier,
              let (windows, focused) = accessibility.sync(execute: { WindowCycler.windows(pid: pid) })
        else { return false }
        return state.begin(
            pid: pid, windows: windows, focused: focused, direction: direction,
            includeMinimised: SettingsStore.includeMinimised,
            now: ProcessInfo.processInfo.systemUptime, isMinimised: \.isMinimised)
    }

    private func move(_ direction: Direction) {
        state.move(direction)
        if panel.isOpen { panel.select(state.selectedIndex) }
    }

    /// Reads the modifier state instead of listening for events, and only during a switch.
    /// A release can therefore not be missed, and no key events are monitored.
    private func startTimer() {
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        let action = state.tick(
            now: ProcessInfo.processInfo.systemUptime,
            optionDown: CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate),
            frontmostPID: NSWorkspace.shared.frontmostApplication?.processIdentifier)
        switch action {
        case .none: break
        case .showPanel: showPanel()
        case .commit(let window): finish(activating: window)
        case .cancel: finish(activating: nil)
        }
    }

    private func showPanel() {
        guard let screen = NSScreen.main else { return }
        panel.prepare(
            windows: state.windows.map {
                .init(title: WindowCycler.title(of: $0), isMinimised: $0.isMinimised)
            },
            icon: NSWorkspace.shared.frontmostApplication?.icon,
            selected: state.selectedIndex, on: screen.visibleFrame)
        panel.present()
    }

    private func finish(activating window: AppWindow?) {
        timer?.invalidate()
        timer = nil
        hotkeys?.setPanelKeysEnabled(false)
        panel.dismiss()
        if let window { accessibility.async { WindowCycler.activate(window) } }
    }
}
