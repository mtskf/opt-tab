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
    private let targetApp: () -> NSRunningApplication?
    private let showGuide: () -> Void
    private var gate = AccessGate()
    /// Off the main thread, so that a slow app cannot freeze the panel's fade.
    /// Serial, so that a new switch sees the result of the last one.
    private let accessibility = DispatchQueue(label: "local.opttab.accessibility", qos: .userInteractive)

    var hotkeysRegistered: Bool { hotkeys?.isRegistered ?? false }

    /// `showGuide` must not take keyboard focus: a macOS question may be open.
    init(targetApp: @escaping () -> NSRunningApplication?, showGuide: @escaping () -> Void) {
        self.targetApp = targetApp
        self.showGuide = showGuide
        hotkeys = HotkeyManager { [weak self] in self?.handle($0) }
        panel.onClick = { [weak self] index in
            guard let self, let window = state.choose(index) else { return }
            finish(activating: window)
        }
    }

    /// Switches without the panel. Used by the menu, where Option is not held.
    func switchNow(_ direction: Direction) {
        guard let app = targetApp(), begin(direction, in: app), let window = state.commit() else { return }
        finish(activating: window)
    }

    private func handle(_ action: HotkeyManager.Action) {
        switch action {
        case .next, .previous:
            let direction: Direction = action == .next ? .next : .previous
            if state.isActive {
                move(direction)
                return
            }
            // Give up keyboard focus if the guide has it, or typing would stay there.
            if let guide = NSApp.keyWindow, guide.styleMask.contains(.nonactivatingPanel) {
                guide.orderOut(nil)
                guide.orderFrontRegardless()
            }
            if let app = targetApp(), begin(direction, in: app) {
                guard app.isActive else {
                    // OptTab itself is in front, for example just after it was opened. Hand
                    // over to the app the user came from; the next press switches there.
                    state.cancel()
                    app.activate()
                    return
                }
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
        guard hasAccess(to: app) else { return false }
        let pid = app.processIdentifier
        let windows: (all: [AppWindow], focused: AppWindow?)
        do {
            windows = try accessibility.sync { try WindowCycler.windows(pid: pid) }
        } catch WindowCycler.ReadError.notAllowed {
            // The app itself refused, although macOS reported access.
            requestAccess(to: app, isAllowed: false)
            return false
        } catch {
            return false
        }
        return state.begin(
            pid: pid, windows: windows.all, focused: windows.focused, direction: direction,
            includeMinimised: SettingsStore.includeMinimised,
            now: ProcessInfo.processInfo.systemUptime, isMinimised: \.isMinimised)
    }

    private func hasAccess(to app: NSRunningApplication) -> Bool {
        requestAccess(to: app, isAllowed: SystemAccess.isAllowed(bundleID: app.bundleIdentifier))
    }

    /// Returns true if access exists. Otherwise the user is led on: to the macOS question for
    /// this app where there is one, or else to the guide.
    @discardableResult
    private func requestAccess(to app: NSRunningApplication, isAllowed: Bool) -> Bool {
        guard #available(macOS 27.3, *) else {
            if !isAllowed {
                log.error("Accessibility permission is missing")
                showGuide()
            }
            return isAllowed
        }
        let decision = gate.decide(
            bundleID: app.bundleIdentifier, canAsk: app.activationPolicy == .regular,
            isAllowed: isAllowed, now: ProcessInfo.processInfo.systemUptime)
        switch decision {
        case .allowed: return true
        case .ask(let bundleID, let again):
            log.info("Asking for access to \(bundleID, privacy: .public)")
            SystemAccess.ask(bundleID: bundleID)
            // macOS may stay silent, for example after a refusal, so offer the way to Settings.
            if again { showGuide() }
        case .wait: break
        case .unavailable:
            log.error("Cannot ask for access to pid \(app.processIdentifier): no bundle identifier, or not a regular app")
            showGuide()
        }
        return false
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
