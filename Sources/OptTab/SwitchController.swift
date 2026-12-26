import AppKit
import OptTabCore
import os

/// Connects the hotkeys, the switch state, the panel and the Accessibility calls.
@MainActor
final class SwitchController {
    typealias ReadWindows = (
        pid_t, _ seen: inout [AXUIElement]
    ) throws -> WindowCycler.Reading
    typealias ReadFolders = @Sendable (
        _ windows: [AppWindow], _ titles: [String], _ isCancelled: () -> Bool,
        _ found: (_ index: Int, _ place: String) -> Void
    ) -> Void

    private let log = Logger(subsystem: "local.opttab", category: "switch")
    // Not private, so that the tests can start a switch without another app's windows.
    let panel = SwitcherPanel()
    var state = SwitchState<AppWindow>()
    /// The windows that earlier switches found, by process, because macOS lists only those of this Space. Only
    /// references: what a window shows is read again each time.
    private var seenWindows: [pid_t: [AXUIElement]] = [:]
    /// The reading of folders for the open panel.
    private var folderReading: FolderReading?
    private var timer: Timer?
    private var hotkeys: Hotkeys?
    private let targetApp: () -> NSRunningApplication?
    private let isAllowed: (_ bundleID: String?) -> Bool
    private let showGuide: (NSRunningApplication, _ refused: Bool) -> Void
    private let appAnswered: (NSRunningApplication) -> Void
    private let showMenu: (NSPoint) -> Void
    private let activate: @Sendable (AppWindow) -> Void
    private let readWindows: ReadWindows
    private let readFolders: ReadFolders
    private let now: () -> TimeInterval
    /// Off the main thread, so that a slow app cannot freeze the panel's fade. One serial queue for each app, so
    /// that a new switch sees the result of the last one there, but does not wait for another app that hangs.
    /// Between apps there is no order: a switch in an app that hung can take effect after a later one elsewhere.
    private var accessibility: [pid_t: DispatchQueue] = [:]

    var hotkeysRegistered: Bool { hotkeys?.isRegistered ?? false }

    /// `showGuide` gets the app that cannot be controlled, and whether the app itself refused although
    /// macOS reported access. `appAnswered` gets an app whose windows could be read. `showMenu` gets
    /// the place for the top right corner of the menu. The tests replace the ones with a default, which
    /// reach the system.
    init(
        targetApp: @escaping () -> NSRunningApplication?,
        showGuide: @escaping (NSRunningApplication, _ refused: Bool) -> Void,
        appAnswered: @escaping (NSRunningApplication) -> Void,
        showMenu: @escaping (NSPoint) -> Void,
        makeHotkeys: (@escaping (HotkeyManager.Action) -> Void) -> Hotkeys = HotkeyManager.init,
        isAllowed: @escaping (_ bundleID: String?) -> Bool = { SystemAccess.isAllowed(bundleID: $0) },
        activate: @escaping @Sendable (AppWindow) -> Void = { _ = WindowCycler.activate($0) },
        readWindows: @escaping ReadWindows = { try WindowCycler.windows(pid: $0, seen: &$1) },
        readFolders: @escaping ReadFolders = {
            WindowCycler.readFolders(of: $0, titles: $1, isCancelled: $2, found: $3)
        },
        now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.targetApp = targetApp
        self.isAllowed = isAllowed
        self.showGuide = showGuide
        self.appAnswered = appAnswered
        self.showMenu = showMenu
        self.activate = activate
        self.readWindows = readWindows
        self.readFolders = readFolders
        self.now = now
        hotkeys = makeHotkeys { [weak self] in self?.handle($0) }
        panel.onClick = { [weak self] index in
            guard let self else { return }
            perform(state.choose(index))
        }
        panel.onPointer = { [weak self] row, location in
            guard let self, state.point(at: row, location: location) else { return }
            panel.select(state.selectedIndex)
        }
        panel.onScroll = { [weak self] in self?.state.listScrolled() }
        panel.onSettings = { [weak self] corner in
            guard let self, state.openSettings() else { return }
            // The menu blocks, and a fade that a click started stands still until the menu closes.
            finish(activating: nil, fading: false)
            self.showMenu(corner)
        }
    }

    private func accessibility(of pid: pid_t) -> DispatchQueue {
        if let queue = accessibility[pid] { return queue }
        let queue = DispatchQueue(label: "local.opttab.accessibility", qos: .userInteractive)
        accessibility[pid] = queue
        return queue
    }

    private func handle(_ action: HotkeyManager.Action) {
        switch action {
        case .next, .previous:
            let direction: Direction = action == .next ? .next : .previous
            if state.isActive {
                move(direction)
                return
            }
            releaseGuideFocus()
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
        case .left, .up: move(.previous)
        case .right, .down: move(.next)
        case .cancel:
            state.cancel()
            finish(activating: nil)
        }
    }

    /// Gives up keyboard focus if the guide has it, or typing would stay there. The guide stays open.
    private func releaseGuideFocus() {
        guard let guide = NSApp.keyWindow, guide.styleMask.contains(.nonactivatingPanel) else { return }
        guide.orderOut(nil)
        guide.orderFrontRegardless()
    }

    private func begin(_ direction: Direction, in app: NSRunningApplication) -> Bool {
        guard isAllowed(app.bundleIdentifier) else {
            explainMissingAccess(to: app, refused: false)
            return false
        }
        do {
            let began = try begin(direction, pid: app.processIdentifier)
            appAnswered(app)
            return began
        } catch WindowCycler.ReadError.notAllowed {
            // The app itself refused, although macOS reported access.
            explainMissingAccess(to: app, refused: true)
        } catch {}
        return false
    }

    /// Not private, so that the tests can start a switch without access to another app.
    func begin(_ direction: Direction, pid: pid_t) throws -> Bool {
        // Counted from the key press, so that a slow answer does not also delay the panel.
        let startedAt = now()
        var seen = seenWindows[pid] ?? []
        let windows = try accessibility(of: pid).sync { try readWindows(pid, &seen) }
        seenWindows = seenWindows.filter { NSRunningApplication(processIdentifier: $0.key) != nil }
        seenWindows[pid] = seen
        return state.begin(
            pid: pid, windows: windows.all, focused: windows.focused, behind: windows.behind,
            isComplete: windows.isComplete, direction: direction,
            includeMinimised: SettingsStore.includeMinimised, now: startedAt,
            isMinimised: \.isMinimised, isFullScreen: \.isFullScreen, isOnOtherSpace: \.isOnOtherSpace)
    }

    /// Asks macOS and shows the guide. macOS 27.3 has a question for a single app, but shows it
    /// only to entitled apps. Asking still puts OptTab under Recently Requested in the settings.
    private func explainMissingAccess(to app: NSRunningApplication, refused: Bool) {
        log.error("No access to pid \(app.processIdentifier), refused by the app: \(refused)")
        if #available(macOS 27.3, *), let bundleID = app.bundleIdentifier {
            SystemAccess.ask(bundleID: bundleID)
        }
        showGuide(app, refused)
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

    /// The defaults read the system. The tests pass their own values.
    func tick(
        optionDown: Bool = CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate),
        frontmostPID: pid_t? = NSWorkspace.shared.frontmostApplication?.processIdentifier
    ) {
        perform(state.tick(
            now: now(), optionDown: optionDown, frontmostPID: frontmostPID))
    }

    private func perform(_ action: SwitchState<AppWindow>.Action) {
        switch action {
        case .none: break
        case .showPanel: showPanel()
        case .commit(let window): finish(activating: window)
        case .cancel: finish(activating: nil)
        }
    }

    /// The app that the windows of the switch are from. Not asked again from the system as the front app, which
    /// can be another one by now. Not private, for the tests.
    var switchedApp: NSRunningApplication? { NSRunningApplication(processIdentifier: state.pid) }

    private func showPanel() {
        guard let screen = NSScreen.main else { return }
        let app = switchedApp
        openPanel(
            titles: WindowCycler.titles(of: state.windows), appName: app?.localizedName ?? "",
            bundleID: app?.bundleIdentifier, icon: app?.icon, on: screen.visibleFrame)
    }

    /// Not private, so that the tests can open the panel without reading another app's titles.
    func openPanel(
        titles: [String], appName: String, bundleID: String?, icon: NSImage?, on screen: NSRect
    ) {
        let menuTitles = Set(state.windows.indices.filter { state.windows[$0].isKnownOnlyFromMenu })
        panel.prepare(
            windows: SwitcherPanel.Window.list(
                of: state,
                titles: ShortTitle.list(
                    of: titles, menuTitles: menuTitles, appName: appName, bundleID: bundleID),
                isMinimised: \.isMinimised, isFullScreen: \.isFullScreen),
            appName: appName, icon: icon, selected: state.selectedIndex, on: screen)
        state.panelOpened(pointer: panel.pointerLocation)
        panel.present()
        if bundleID == FolderPlace.finderBundleID { addFolders(titles: titles) }
    }

    /// Lets the queue below know that nobody waits for the folders any more.
    private final class FolderReading: Sendable {
        private let cancelled = OSAllocatedUnfairLock(initialState: false)
        var isCancelled: Bool { cancelled.withLock { $0 } }
        func cancel() { cancelled.withLock { $0 = true } }
    }

    /// Reads where the folders of Finder windows are, after the panel has opened, because that would delay it.
    /// The rows get them one by one.
    private func addFolders(titles: [String]) {
        let reading = FolderReading()
        folderReading = reading
        accessibility(of: state.pid).async { [weak self, readFolders, windows = state.windows] in
            readFolders(windows, titles, { reading.isCancelled }) { index, place in
                DispatchQueue.main.async {
                    // Checked here too: the panel can be closed, or show another switch, by now.
                    guard !reading.isCancelled else { return }
                    self?.panel.showFolder(place, at: index)
                }
            }
        }
    }

    private func finish(activating window: AppWindow?, fading: Bool = true) {
        timer?.invalidate()
        timer = nil
        hotkeys?.setPanelKeysEnabled(false)
        panel.dismiss(animated: fading)
        // The switch below waits in the same queue.
        folderReading?.cancel()
        folderReading = nil
        if let window { accessibility(of: state.pid).async { [activate] in activate(window) } }
    }
}
