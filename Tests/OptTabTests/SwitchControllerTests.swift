import AppKit
import Carbon
import os
import Testing
@testable import OptTab
@testable import OptTabCore

/// What a press in the panel does, through the real controller and panel. The hotkeys and the switch
/// to a window are recorded instead of done, and the panel opens far outside every screen.
@MainActor
final class SwitchControllerTests {
    private final class RecordedHotkeys: Hotkeys {
        let isRegistered = true
        var panelKeys: [Bool] = []
        var press: (HotkeyManager.Action) -> Void = { _ in }
        func setPanelKeysEnabled(_ enabled: Bool) { panelKeys.append(enabled) }
    }

    private let hotkeys = RecordedHotkeys()
    private let activated = OSAllocatedUnfairLock(initialState: [AppWindow]())
    private var menus: [NSPoint] = []
    /// Whether the panel was still on the screen when each menu was asked for.
    private var panelWasVisible: [Bool] = []
    private var target: NSRunningApplication?
    private lazy var controller: SwitchController = SwitchController(
        targetApp: { [weak self] in self?.target }, showGuide: { _, _ in }, appAnswered: { _ in },
        showMenu: { [weak self] in
            guard let self else { return }
            menus.append($0)
            panelWasVisible.append(controller.panel.isVisible)
        },
        makeHotkeys: { [hotkeys] in hotkeys.press = $0; return hotkeys },
        isAllowed: { _ in true },
        activate: { [activated, hang] window in
            hang.wait(for: window)
            activated.withLock { $0.append(window) }
            hang.switched.signal()
        },
        readWindows: { [reads] pid, seen in try reads.read(pid, &seen) },
        readFolders: { [folders] in folders.read($0, $1, $2, $3) }, now: { [reads] in reads.time })

    /// Answers for the apps. Its clock moves only while a read runs.
    private final class Reads: @unchecked Sendable {
        var time: TimeInterval = 100
        var duration: TimeInterval = 0
        var windows: [AppWindow] = []
        var isComplete = true
        var error: WindowCycler.ReadError?
        /// Runs at the start of each read.
        var onRead: () -> Void = {}
        /// What each read was given.
        var seen: [[AXUIElement]] = []

        func read(
            _ pid: pid_t, _ seen: inout [AXUIElement]
        ) throws -> WindowCycler.Reading {
            onRead()
            self.seen.append(seen)
            time += duration
            // A reference that tells the apps and the reads apart.
            seen.append(AXUIElementCreateApplication(pid * 1000 + pid_t(self.seen.count)))
            if let error { throw error }
            return (windows, windows.first, nil, isComplete)
        }
    }

    private let reads = Reads()

    /// Holds up the switch to one window until the test lets it end, as an app that hangs does.
    private final class Hang: @unchecked Sendable {
        var window: AppWindow?
        let began = DispatchSemaphore(value: 0), end = DispatchSemaphore(value: 0)
        /// Signalled after each switch, to any window.
        let switched = DispatchSemaphore(value: 0)

        func wait(for window: AppWindow) {
            guard window == self.window else { return }
            began.signal()
            // The limit only keeps a failing test from waiting for ever.
            _ = end.wait(timeout: .now() + 5)
        }
    }

    private let hang = Hang()

    /// Stands in for reading Finder's path bars. Holds its answers back while the test says so.
    private final class Folders: Sendable {
        /// The titles that each read was given.
        let titles = OSAllocatedUnfairLock(initialState: [[String]]())
        let wasCancelled = OSAllocatedUnfairLock(initialState: false)
        let gate = DispatchSemaphore(value: 0)

        func read(
            _ windows: [AppWindow], _ titles: [String], _ isCancelled: () -> Bool, _ found: (Int, String) -> Void
        ) {
            #expect(!Thread.isMainThread)
            self.titles.withLock { $0.append(titles) }
            gate.wait()
            wasCancelled.withLock { $0 = isCancelled() }
            for index in windows.indices { found(index, "~/Folder \(index)") }
        }
    }

    private let folders = Folders()

    /// The app that the user came from, while OptTab is in front.
    private final class AppBehind: NSRunningApplication, @unchecked Sendable {
        var activations = 0
        override var processIdentifier: pid_t { 1 }
        override var bundleIdentifier: String? { nil }
        override var isActive: Bool { false }
        override func activate(options: NSApplication.ActivationOptions = []) -> Bool {
            activations += 1
            return true
        }
    }

    /// The app that the switch is in, whatever is really in front.
    private let app = pid_t(1)
    /// Made-up windows: the elements are only compared.
    private let windows = [pid_t(1), 2].map {
        AppWindow(element: AXUIElementCreateApplication($0), pid: 1, isMinimised: false)
    }

    /// A switch in `app`, with its panel open and the pointer at `pointer` on the screen.
    private func openPanel(
        _ windows: [AppWindow]? = nil, titles: [String]? = nil, appName: String = "Editor", bundleID: String? = nil,
        pointer: NSPoint = .zero
    ) throws {
        let windows = windows ?? self.windows
        let began = controller.state.begin(
            pid: app, windows: windows, focused: windows[0], direction: .next,
            includeMinimised: true, now: 0, isMinimised: \.isMinimised)
        #expect(began)
        let shown = controller.state.tick(
            now: 1, optionDown: true, frontmostPID: app)
        #expect(shown == .showPanel)
        controller.panel.mouseLocation = { pointer }
        let made = ["Plan", "Budget"] + (3...20).map { "Window \($0)" }
        controller.openPanel(
            titles: titles ?? Array(made.prefix(windows.count)), appName: appName, bundleID: bundleID, icon: nil,
            on: NSRect(x: -30000, y: -30000, width: 1000, height: 800))
    }

    /// The middle of the row in the panel, whose place does not depend on the pointer.
    private func middle(of label: String) throws -> NSPoint {
        let row = try view(label)
        let frame = row.convert(row.bounds, to: nil)
        return NSPoint(x: frame.midX, y: frame.midY)
    }

    /// Sends the event that the panel's tracking area would send.
    private func movePointer(to point: NSPoint) throws {
        controller.panel.mouseMoved(with: try #require(NSEvent.mouseEvent(
            with: .mouseMoved, location: point, modifierFlags: .option, timestamp: 0,
            windowNumber: controller.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 0,
            pressure: 0)))
    }

    private func close() {
        controller.state.cancel()
        controller.panel.dismiss()
    }

    private func view(_ label: String) throws -> NSView { try #require(find(label)) }

    private func find(_ label: String) -> NSView? {
        func find(in view: NSView?) -> NSView? {
            for child in view?.subviews ?? [] {
                if child.accessibilityLabel() == label { return child }
                if let found = find(in: child) { return found }
            }
            return nil
        }
        return find(in: controller.panel.contentView)
    }

    private func press(_ label: String) throws {
        #expect(try view(label).accessibilityPerformPress())
    }

    /// The switch to a window runs on another queue.
    private func activations() async throws -> [AppWindow] {
        try await Task.sleep(for: .milliseconds(200))
        return activated.withLock { $0 }
    }

    @Test func theGearCancelsTheSwitchAndAsksForOneMenu() async throws {
        try openPanel()
        try press("Settings")
        try press("Settings")
        controller.tick(optionDown: false, frontmostPID: app)
        #expect(menus.count == 1)
        #expect(!controller.panel.isOpen)
        #expect(!controller.state.isActive)
        #expect(hotkeys.panelKeys == [false])
        #expect(try await activations().isEmpty)
    }

    /// A fade would stand still behind the menu until that closes.
    @Test func thePanelIsGoneBeforeTheGearAsksForTheMenu() throws {
        try openPanel()
        #expect(controller.panel.isVisible)
        try press("Settings")
        #expect(panelWasVisible == [false])
        #expect(find("Budget") == nil)
    }

    /// Without the gear the panel fades, so it is still there just after it was closed.
    @Test func escapeAndARowLetThePanelFade() throws {
        try openPanel()
        hotkeys.press(.cancel)
        #expect(!controller.panel.isOpen)
        #expect(controller.panel.isVisible)
        try openPanel()
        try press("Budget")
        #expect(!controller.panel.isOpen)
        #expect(controller.panel.isVisible)
    }

    @Test(arguments: [true, false])
    func aSwitchRightAfterwardsKeepsItsPanelAndHasOnlyItsOwnRows(afterTheGear: Bool) async throws {
        try openPanel()
        if afterTheGear { try press("Settings") } else { hotkeys.press(.cancel) }
        try openPanel(titles: ["Letter", "Notes"])
        // Longer than the fade of the first panel.
        try await settle()
        #expect(controller.panel.isOpen)
        #expect(controller.panel.isVisible)
        _ = try view("Letter, current window")
        _ = try view("Notes")
        #expect(find("Budget") == nil)
        close()
    }

    /// Shows that the gear's test would notice a switch.
    @Test func aRowSwitchesToItsWindowAndAsksForNoMenu() async throws {
        try openPanel()
        try press("Budget")
        #expect(menus.isEmpty)
        #expect(!controller.panel.isOpen)
        #expect(try await activations() == [windows[1]])
    }

    @Test func thePanelShowsShortTitlesAndTheRowsStillStandForTheirWindows() async throws {
        try openPanel(
            titles: ["Plan - Google Chrome – Me", "Budget - Google Chrome – Work"], appName: "Google Chrome",
            bundleID: "com.google.Chrome")
        _ = try view("Plan – Me, current window")
        try press("Budget – Work")
        #expect(try await activations() == [windows[1]])
    }

    /// In the menu, Chrome does not add its mark, so these words can be from the page.
    @Test func aTitleFromTheWindowMenuGetsNoIconForAPrivateWindow() throws {
        var fromMenu = windows[1]
        fromMenu.menuTitle = "Page - Google Chrome (Incognito)"
        try openPanel(
            [windows[0], fromMenu], titles: ["Page - Google Chrome (Incognito)", "Page - Google Chrome (Incognito)"],
            appName: "Google Chrome", bundleID: "com.google.Chrome")
        func texts(_ row: NSView) -> [String] { row.subviews.compactMap { ($0 as? NSTextField)?.stringValue } }
        func icons(_ row: NSView) -> Int { row.subviews.filter { $0 is NSImageView }.count }
        let window = try view("Page (Incognito), current window"), item = try view("Page (Incognito)")
        #expect(texts(window) == ["Page"])
        #expect(icons(window) == 2) // With the dot.
        #expect(texts(item) == ["Page", "(Incognito)"])
        #expect(icons(item) == 0)
        close()
    }

    /// The switch must end for the controller too, or its timer and hotkeys would stay.
    @Test func theOnlyCurrentWindowClosesThePanelAndSwitchesNowhere() async throws {
        try openPanel([windows[0]])
        try press("Plan, current window")
        #expect(!controller.panel.isOpen)
        #expect(hotkeys.panelKeys == [false])
        #expect(try await activations().isEmpty)
    }

    @Test func releasingOnTheOnlyCurrentWindowClosesThePanelAndSwitchesNowhere() async throws {
        try openPanel([windows[0]])
        controller.tick(optionDown: true, frontmostPID: app)
        #expect(controller.panel.isOpen)
        controller.tick(optionDown: false, frontmostPID: app)
        #expect(!controller.panel.isOpen)
        #expect(hotkeys.panelKeys == [false])
        #expect(try await activations().isEmpty)
    }

    // MARK: Reading the windows

    /// The time that the read took counts, so a slow app does not delay the panel twice.
    @Test(arguments: [(0.05, false), (0.2, true)])
    func thePanelDelayCountsFromTheKeyPress(duration: TimeInterval, showsAtOnce: Bool) throws {
        reads.windows = windows
        reads.duration = duration
        #expect(try controller.begin(.next, pid: app))
        #expect(controller.state.tick(now: reads.time, optionDown: true, frontmostPID: app)
            == (showsAtOnce ? .showPanel : .none))
        #expect(controller.state.tick(now: 100.16, optionDown: true, frontmostPID: app)
            == (showsAtOnce ? .none : .showPanel))
        close()
    }

    @Test func aQuickTapStaysAQuickTapHoweverSlowTheReadWas() async throws {
        reads.windows = windows
        reads.duration = 0.2
        #expect(try controller.begin(.next, pid: app))
        controller.tick(optionDown: false, frontmostPID: app)
        #expect(!controller.panel.isOpen)
        #expect(try await activations() == [windows[1]])
    }

    /// Without this, a window on another Space is lost in an app that has no Window menu.
    @Test func eachSwitchGetsTheWindowsThatEarlierOnesSawInTheSameApp() throws {
        reads.windows = windows
        // Running ones, because the windows of apps that quit are dropped.
        let pids = NSWorkspace.shared.runningApplications.map(\.processIdentifier).filter { $0 > 0 }.prefix(2)
        let (one, two) = (try #require(pids.first), try #require(pids.last))
        for pid in [one, two, one, two] {
            _ = try controller.begin(.next, pid: pid)
            close()
        }
        let first = [AXUIElementCreateApplication(one * 1000 + 1)], second = [AXUIElementCreateApplication(two * 1000 + 2)]
        #expect(reads.seen == [[], [], first, second])
    }

    private func hangInASwitch() throws {
        reads.windows = windows
        hang.window = windows[1]
        #expect(try controller.begin(.next, pid: app))
        controller.tick(optionDown: false, frontmostPID: app)
        try #require(hang.began.wait(timeout: .now() + 2) == .success)
    }

    /// The first switch hangs until the other app's windows were read and its window was switched to.
    @Test func aSwitchDoesNotWaitForTheLastOneInAnotherApp() throws {
        try hangInASwitch()
        defer { hang.end.signal() }
        let others = [pid_t(3), 4].map { AppWindow(element: AXUIElementCreateApplication($0), pid: 1, isMinimised: false) }
        reads.windows = others
        #expect(try controller.begin(.next, pid: app + 1))
        controller.tick(optionDown: false, frontmostPID: app + 1)
        #expect(hang.switched.wait(timeout: .now() + 10) == .success)
        #expect(activated.withLock { $0 } == [others[1]])
    }

    @Test func aSwitchSeesTheResultOfTheLastOneInTheSameApp() throws {
        try hangInASwitch()
        var before: [AppWindow] = []
        reads.onRead = { [activated] in before = activated.withLock { $0 } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { [hang] in hang.end.signal() }
        #expect(try controller.begin(.next, pid: app))
        #expect(before == [windows[1]])
        close()
    }

    // MARK: Folders of Finder windows

    private func openFinderPanel() throws {
        try openPanel(titles: ["Plan", "Plan"], appName: "Finder", bundleID: "com.apple.finder")
    }

    /// The folders are read on another queue and shown on the main one.
    private func settle() async throws { try await Task.sleep(for: .milliseconds(200)) }

    @Test func finderRowsGetTheirFoldersAfterThePanelOpenedAndTheSelectionStays() async throws {
        try openFinderPanel()
        #expect(controller.panel.isOpen)
        let place = try middle(of: "Plan")
        _ = try view("Plan, current window")
        folders.gate.signal()
        try await settle()
        _ = try view("Plan, in ~/Folder 0, current window")
        #expect(try view("Plan, in ~/Folder 1").isAccessibilitySelected())
        #expect(try middle(of: "Plan, in ~/Folder 1") == place)
        #expect(controller.state.selectedIndex == 1)
        #expect(folders.titles.withLock { $0 } == [["Plan", "Plan"]])
        close()
    }

    @Test(arguments: ["com.google.Chrome", nil]) func onlyFindersFoldersAreRead(bundleID: String?) async throws {
        folders.gate.signal()
        try openPanel(bundleID: bundleID)
        try await settle()
        #expect(folders.titles.withLock { $0 }.isEmpty)
        close()
    }

    /// Another app can come to the front just before the panel opens. The panel still belongs to the app that the
    /// windows are from, or a Finder in front would have the windows of the other app read.
    @Test func thePanelIsAboutTheAppOfTheSwitchWhateverIsInFront() throws {
        let behind = try #require(NSWorkspace.shared.runningApplications.first {
            !$0.isActive && $0.processIdentifier > 0 && $0.bundleIdentifier != nil
        })
        reads.windows = windows
        #expect(try controller.begin(.next, pid: behind.processIdentifier))
        #expect(controller.switchedApp?.processIdentifier == behind.processIdentifier)
        close()
    }

    /// The panel can already show another switch then.
    @Test func foldersThatArriveAfterTheSwitchAreDropped() async throws {
        try openFinderPanel()
        try await settle()
        hotkeys.press(.cancel)
        try openPanel(titles: ["Budget", "Notes"])
        folders.gate.signal()
        try await settle()
        #expect(folders.wasCancelled.withLock { $0 })
        _ = try view("Budget, current window")
        _ = try view("Notes")
        close()
    }

    // MARK: No window

    /// The message in `app` after a quick tap: the panel is open and Option is already up.
    private func openMessage() throws {
        #expect(try controller.begin(.next, pid: app))
        #expect(controller.state.tick(now: reads.time, optionDown: false, frontmostPID: app) == .showPanel)
        controller.openPanel(
            titles: [], appName: "Editor", bundleID: nil, icon: nil,
            on: NSRect(x: -30000, y: -30000, width: 1000, height: 800))
    }

    @Test func theMessageStaysForAMomentAndPressingAgainChangesNothing() async throws {
        try openMessage()
        for action in [HotkeyManager.Action.next, .previous, .up, .down] { hotkeys.press(action) }
        controller.tick(optionDown: false, frontmostPID: app)
        #expect(controller.panel.isOpen)
        #expect(reads.seen.count == 1)
        #expect(hotkeys.panelKeys.isEmpty)
        reads.time += Design.Panel.noWindowsDuration
        controller.tick(optionDown: false, frontmostPID: app)
        #expect(!controller.panel.isOpen)
        #expect(hotkeys.panelKeys == [false])
        #expect(try await activations().isEmpty)
    }

    @Test func escapeAndAnotherAppCloseTheMessageAtOnce() throws {
        try openMessage()
        hotkeys.press(.cancel)
        #expect(!controller.panel.isOpen)
        try openMessage()
        controller.tick(optionDown: true, frontmostPID: app + 1)
        #expect(!controller.panel.isOpen)
    }

    /// Option is already up while the message of a quick tap shows. The arrows keep to Option: only Esc has a use.
    @Test func escapeAloneIsTakenWithoutOption() {
        let alone = HotkeyManager.panelKeys.filter { $0.modifiers == 0 }
        #expect(alone.map(\.action) == [.cancel])
        #expect(alone.map(\.keyCode) == [kVK_Escape])
    }

    /// OptTab is in front: the first press only goes back to the other app, whether or not that has windows.
    @Test(arguments: [true, false])
    func theFirstPressInOptTabGoesBackToTheOtherAppWithoutAPanel(hasWindows: Bool) {
        _ = NSApplication.shared
        let behind = AppBehind()
        target = behind
        reads.windows = hasWindows ? windows : []
        _ = controller
        hotkeys.press(.next)
        #expect(behind.activations == 1)
        #expect(!controller.state.isActive)
        #expect(!controller.panel.isOpen)
        #expect(hotkeys.panelKeys.isEmpty)
    }

    /// Nothing is known about the windows then, so nothing happens.
    @Test func theFirstPressInOptTabStaysThereAfterAnIncompleteRead() {
        _ = NSApplication.shared
        let behind = AppBehind()
        target = behind
        reads.isComplete = false
        _ = controller
        hotkeys.press(.next)
        #expect(behind.activations == 0)
        #expect(!controller.state.isActive)
    }

    @Test func theGearOpensTheMenuFromTheMessage() throws {
        try openMessage()
        try press("Settings")
        #expect(menus.count == 1)
        #expect(!controller.panel.isOpen)
    }

    @Test(arguments: [WindowCycler.ReadError.failed, .notAllowed])
    func windowsThatCouldNotBeReadAreNotSaidToBeMissing(error: WindowCycler.ReadError) throws {
        reads.error = error
        #expect(throws: WindowCycler.ReadError.self) { try self.controller.begin(.next, pid: self.app) }
        #expect(!controller.state.isActive)
        reads.error = nil
        reads.isComplete = false
        #expect(try !controller.begin(.next, pid: app))
        #expect(!controller.state.isActive)
    }

    @Test func thePointerSelectsTheRowItOpenedOverOnlyAfterItMoved() throws {
        // Opened once only to learn where the row is.
        try openPanel()
        let row = try middle(of: "Plan, current window")
        let onScreen = controller.panel.convertPoint(toScreen: row)
        close()

        try openPanel(pointer: onScreen)
        try movePointer(to: row)
        try movePointer(to: NSPoint(x: row.x + Design.Panel.pointerSlop, y: row.y))
        #expect(controller.state.selectedIndex == 1)
        try movePointer(to: NSPoint(x: row.x + Design.Panel.pointerSlop + 1, y: row.y))
        #expect(controller.state.selectedIndex == 0)
        #expect(try view("Plan, current window").isAccessibilitySelected())
        #expect(controller.panel.isOpen)
        close()
    }

    @Test func scrollingUnderTheRestingPointerSelectsNothing() throws {
        try openPanel((1...20).map {
            AppWindow(element: AXUIElementCreateApplication(pid_t($0)), pid: 1, isMinimised: false)
        })
        let point = try middle(of: "Window 3")
        try movePointer(to: point)
        #expect(controller.state.selectedIndex == 2)

        let list = try #require(try view("Window 3").enclosingScrollView)
        list.contentView.scroll(to: NSPoint(x: 0, y: 3 * Design.Panel.rowHeight))
        #expect(try middle(of: "Window 6") == point)
        try movePointer(to: NSPoint(x: point.x + Design.Panel.pointerSlop, y: point.y))
        #expect(controller.state.selectedIndex == 2)
        try movePointer(to: NSPoint(x: point.x + Design.Panel.pointerSlop + 1, y: point.y))
        #expect(controller.state.selectedIndex == 5)
        close()
    }
}
