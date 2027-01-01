import AppKit
import Carbon
import OptTabCore

/// Tests a built app as a user would: real keys and a real click, and only what can be seen from outside.
@MainActor func runKeysTest(app path: String?) {
    func refuse(_ reason: String) -> Never {
        print("FAIL \(reason)")
        exit(1)
    }
    guard let path else { refuse("usage: LiveTest --keys <OptTab.app>") }
    guard let app = Bundle(path: path), let bundleID = app.bundleIdentifier, bundleID == "local.opttab",
          let executable = app.executableURL
    else { refuse("no OptTab at \(path)") }
    guard NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    else { refuse("OptTab is already running: quit it first") }
    // For all apps, because the fixture has no bundle identifier that could be allowed by itself.
    guard SystemAccess.isAllowed(bundleID: nil), CGPreflightPostEventAccess()
    else { refuse("this process has no Accessibility permission for all apps") }
    guard let test = KeysTest() else { refuse("the key events could not be made") }
    test.run(executable)
}

/// Ends the test early, because going on could send events to the wrong place or would test nothing.
private struct Stop: Error {
    let reason: String
}

/// The events go to whatever is in front, on a Mac that somebody uses. So each one is sent only after a check
/// that the fixture is in front, and every way out goes through `cleanUp`, which releases Option.
@MainActor private final class KeysTest {
    private struct Overlay {
        let number: Int
        let bounds: CGRect
        let alpha: Double
    }

    private static let modifiers: CGEventFlags = [.maskAlternate, .maskShift, .maskControl, .maskCommand]

    private let source: CGEventSource
    /// Made before Option is pressed, so that releasing it cannot fail.
    private let optionUp: CGEvent
    private var holdsOption = false
    private var hasPressedOption = false
    /// Stays true when the fixture comes back to the front, because the user may still be at work.
    private var hasLostFront = false
    private var pointerBefore: CGPoint?
    private let userApp = NSWorkspace.shared.frontmostApplication
    private let optTab = Process()
    private let fixture = Process()
    /// The fixture quits when this closes, so also if this process dies.
    private let fixtureInput = Pipe()
    private var signals: [DispatchSourceSignal] = []
    private var isCleaningUp = false
    private var seen: [AXUIElement] = []
    /// The numbers of all panels and menus that were on the screen during a `pause`.
    private var overlaysSeen = Set<Int>()

    init?() {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let optionUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Option), keyDown: false)
        else { return nil }
        optionUp.flags = []
        self.source = source
        self.optionUp = optionUp
    }

    func run(_ executable: URL) -> Never {
        WindowCycler.setMessagingTimeout()
        cleanUpOnSignals()
        do {
            try start(executable)
            try quickTap()
            try selectWithPanel()
            try cancelWithEsc()
            try openMenu()
            try requireFixtureInFront()
        } catch {
            check("the test ran to its end", false, (error as? Stop)?.reason ?? "\(error)")
        }
        // A crash also takes the panel and the menu off the screen, which the scenarios would accept.
        if optTab.processIdentifier != 0 {
            check("OptTab is still running at the end", optTab.isRunning, optTab.isRunning ? "" : """
                it ended with \(optTab.terminationReason == .exit ? "exit status" : "signal") \(optTab.terminationStatus)
                """)
        }
        cleanUp()
        reportAndExit()
    }

    // MARK: Scenarios

    private func quickTap() throws {
        let before = try threeWindows()
        overlaysSeen = []
        try holdOption()
        try press(kVK_Tab, flags: .maskAlternate)
        releaseOption()
        // Without reading windows, which takes time, so that a short flash of the panel is not missed.
        pause(0.6)
        let switched = wait { pause(0); return order().first == before[1] }
        pause(0.5)
        check("a quick tap focuses the next window", switched && order().first == before[1],
              "\(before) -> \(order())")
        check("the panel never appears during a quick tap", overlaysSeen.isEmpty)
    }

    private func selectWithPanel() throws {
        let before = try threeWindows()
        let panel = try openPanel()
        try press(kVK_Tab, flags: .maskAlternate)
        check("no window changes while Option is held",
              stays(0.7) { order() == before && isOnScreen(panel) }, "\(before) -> \(order())")
        releaseOption()
        check("releasing Option focuses the selected window", wait { order().first == before[2] },
              "\(before) -> \(order())")
        check("the panel goes away after the switch", wait { !isOnScreen(panel) })
    }

    private func cancelWithEsc() throws {
        let before = try threeWindows()
        let panel = try openPanel()
        try press(kVK_Escape, flags: .maskAlternate)
        check("Esc closes the panel while Option is held", wait { !isOnScreen(panel) })
        releaseOption()
        check("no window changes after Esc", stays(0.7) { order() == before }, "\(before) -> \(order())")
    }

    private func openMenu() throws {
        let before = try threeWindows()
        let panel = try openPanel()
        try clickGear(of: panel)
        func menuIsOpen() -> Bool { overlays().contains { $0.number != panel } }
        guard wait(until: menuIsOpen) else { throw Stop(reason: "the gear opened no menu") }
        // The panel used to stay until the menu closed, so the menu must still be there when it is gone.
        check("the panel is off the screen while the menu is open",
              wait(upTo: 0.5) { !isOnScreen(panel) } && stays(0.3) { menuIsOpen() && !isOnScreen(panel) })
        releaseOption()
        check("the menu stays open, and the front app and its window stay the same",
              stays(0.7) { menuIsOpen() && isFixtureInFront() && order() == before }, "\(before) -> \(order())")
        guard menuIsOpen() else { throw Stop(reason: "the menu closed before Esc") }
        try press(kVK_Escape)
        check("Esc closes the menu", wait { overlays().isEmpty })
        check("the front app and its window are the same after the menu",
              stays(0.5) { isFixtureInFront() && order() == before }, "\(before) -> \(order())")
    }

    /// Holds Option and presses Tab. Returns the window number of the panel once it has faded in.
    private func openPanel() throws -> Int {
        guard overlays().isEmpty else { throw Stop(reason: "a panel or menu is already open") }
        let before = order()
        try holdOption()
        try press(kVK_Tab, flags: .maskAlternate)
        let appeared = wait { overlays().count == 1 && overlays().first?.alpha == 1 }
        guard appeared, let panel = overlays().first else {
            try requireFixtureInFront()
            // A new order means that OptTab took this for a quick tap.
            throw Stop(reason: """
                the panel did not appear: \(before) -> \(order()), modifiers \(heldModifiers().rawValue)
                """)
        }
        check("the panel appears while Option is held", true)
        return panel.number
    }

    // MARK: Events

    private func holdOption() throws {
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Option), keyDown: true)
        else { throw Stop(reason: "a key event could not be made") }
        // The release of the scenario before can take a moment to arrive.
        guard wait(upTo: 1, until: { heldModifiers().isEmpty }) else { throw Stop(reason: "a modifier key is held") }
        down.flags = .maskAlternate
        try requireFixtureInFront()
        holdsOption = true
        hasPressedOption = true
        down.post(tap: .cghidEventTap)
        // It takes some milliseconds to arrive. OptTab would take a Tab before that for a quick tap.
        let end = Date().addingTimeInterval(1)
        while !heldModifiers().contains(.maskAlternate) {
            guard Date() < end else { throw Stop(reason: "Option did not arrive") }
            pause(0.002)
        }
    }

    /// Without a check of the front app: a key that stays down is worse than a release in the wrong place.
    private func releaseOption() {
        guard holdsOption else { return }
        optionUp.post(tap: .cghidEventTap)
        holdsOption = false
    }

    private func press(_ key: Int, flags: CGEventFlags = []) throws {
        let events = [true, false].compactMap {
            CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: $0)
        }
        guard events.count == 2 else { throw Stop(reason: "a key event could not be made") }
        events.forEach { $0.flags = flags }
        try requireFixtureInFront()
        events.forEach { $0.post(tap: .cghidEventTap) }
        pause(0.01)
    }

    private func clickGear(of panel: Int) throws {
        guard let bounds = overlays().first(where: { $0.number == panel })?.bounds
        else { throw Stop(reason: "the panel closed before the click") }
        // The centre of the gear, from the sizes in Design. The check below finds out if they have changed.
        let point = CGPoint(x: bounds.maxX - 38, y: bounds.minY + 28)
        let events = [CGEventType.leftMouseDown, .leftMouseUp].compactMap {
            CGEvent(mouseEventSource: source, mouseType: $0, mouseCursorPosition: point, mouseButton: .left)
        }
        guard events.count == 2, let pointer = CGEvent(source: nil)?.location
        else { throw Stop(reason: "a click could not be made") }
        for event in events {
            event.flags = .maskAlternate
            event.setIntegerValueField(.mouseEventClickState, value: 1)
        }
        guard overlays().contains(where: { $0.number == panel && $0.bounds.contains(point) }), isGear(at: point)
        else { throw Stop(reason: "the gear is not where the click would go") }
        // Last, because looking for the gear takes time.
        try requireFixtureInFront()
        pointerBefore = pointer
        events.forEach { $0.post(tap: .cghidEventTap) }
        pause(0.01)
    }

    /// Asks macOS what is at this place of the screen, so a window above the panel would be found instead.
    private func isGear(at point: CGPoint) -> Bool {
        var element: AXUIElement?
        var pid: pid_t = 0
        guard AXUIElementCopyElementAtPosition(
            AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &element) == .success,
            let element, AXUIElementGetPid(element, &pid) == .success, pid == optTab.processIdentifier
        else { return false }
        return attribute(element, kAXDescriptionAttribute) as? String == "Settings"
    }

    private func requireFixtureInFront() throws {
        // In this order, because the first one also lets the news of another app arrive.
        guard isFixtureInFront(), !hasLostFront
        else { throw Stop(reason: "another app came to the front, so nothing more was sent") }
    }

    // MARK: What can be seen from outside

    /// Asks two sources: NSWorkspace learns of a change only through the run loop, the fixture knows it at once.
    private func isFixtureInFront() -> Bool {
        RunLoop.current.run(until: Date())
        let app = AXUIElementCreateApplication(fixture.processIdentifier)
        return NSWorkspace.shared.frontmostApplication?.processIdentifier == fixture.processIdentifier
            && attribute(app, kAXFrontmostAttribute) as? Bool == true
    }

    private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    /// The titles of the fixture's windows, the focused one first. Empty if they cannot be read.
    private func order() -> [String] {
        guard let read = try? WindowCycler.windows(pid: fixture.processIdentifier, seen: &seen),
              let focused = read.focused else { return [] }
        return WindowCycler.titles(of: [focused] + read.all.filter { $0 != focused })
    }

    private func threeWindows() throws -> [String] {
        try requireFixtureInFront()
        let titles = order()
        guard Set(titles) == ["W1", "W2", "W3"], titles.count == 3
        else { throw Stop(reason: "the test windows are not as expected: \(titles)") }
        return titles
    }

    private func heldModifiers() -> CGEventFlags {
        CGEventSource.flagsState(.combinedSessionState).intersection(Self.modifiers)
    }

    /// The windows of the started OptTab on the screen. Their place and level need no permission.
    private func windowsOnScreen() -> [(level: Int, window: Overlay)] {
        guard let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]]
        else {
            check("reading the windows on the screen", false)
            return []
        }
        return all.compactMap { info in
            guard info[kCGWindowOwnerPID] as? pid_t == optTab.processIdentifier,
                  let level = info[kCGWindowLayer] as? Int, let number = info[kCGWindowNumber] as? Int,
                  let alpha = info[kCGWindowAlpha] as? Double, let box = info[kCGWindowBounds] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: box) else { return nil }
            return (level, Overlay(number: number, bounds: bounds, alpha: alpha))
        }
    }

    /// The panel and open menus, which share a level. The same check finds the panel in every scenario, so the
    /// ones that wait for it prove that the quick tap would see it.
    private func overlays() -> [Overlay] {
        windowsOnScreen().filter { $0.level == Int(CGWindowLevelForKey(.popUpMenuWindow)) }.map(\.window)
    }

    private func isOnScreen(_ panel: Int) -> Bool { overlays().contains { $0.number == panel } }

    /// Lets time pass, and remembers every panel and menu that is on the screen meanwhile.
    private func pause(_ seconds: TimeInterval) {
        let end = Date().addingTimeInterval(seconds)
        repeat {
            overlaysSeen.formUnion(overlays().map(\.number))
            RunLoop.current.run(until: Date().addingTimeInterval(min(seconds, 0.005)))
        } while Date() < end
    }

    private func stays(_ seconds: TimeInterval, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        repeat {
            guard condition() else { return false }
            pause(0.02)
        } while Date() < end
        return condition()
    }

    // MARK: Start and end

    private func start(_ executable: URL) throws {
        guard heldModifiers().isEmpty else { throw Stop(reason: "a modifier key is held") }
        optTab.executableURL = executable
        // Arguments go before the stored settings and are not stored. The name of the gear depends on the language.
        optTab.arguments = ["-includeMinimised", "<true/>", "-AppleLanguages", "(en)"]
        try optTab.run()
        let app = AXUIElementCreateApplication(optTab.processIdentifier)
        // macOS reports the end of the launch just before the app registers its keys. The app answers after that.
        guard wait(upTo: 10, until: {
            NSRunningApplication(processIdentifier: optTab.processIdentifier)?.isFinishedLaunching == true
                && attribute(app, kAXRoleAttribute) != nil
        }) else { throw Stop(reason: "OptTab did not start") }
        pause(0.3)
        // Only the guide is this large. The menu bar icon can be a window of the app too.
        guard !windowsOnScreen().contains(where: { $0.window.bounds.height > 100 })
        else { throw Stop(reason: "OptTab shows its guide, so it did not get this terminal's permission") }

        fixture.executableURL = Bundle.main.executableURL
        fixture.arguments = ["--front-fixture"]
        fixture.standardInput = fixtureInput
        try fixture.run()
        guard wait(upTo: 10, until: { isFixtureInFront() && order().count == 3 })
        else { throw Stop(reason: "the test app did not come to the front") }
        let first = try threeWindows()
        guard stays(0.5, { isFixtureInFront() && order() == first })
        else { throw Stop(reason: "the test windows did not settle") }
        watchForOtherApps()
    }

    /// Ends the test when another app comes to the front. Releases Option at once, because what the user types
    /// there must not come with it.
    private func watchForOtherApps() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                guard let self, app?.processIdentifier != self.fixture.processIdentifier else { return }
                self.hasLostFront = true
                self.releaseOption()
            }
        }
    }

    private func cleanUpOnSignals() {
        for number in [SIGINT, SIGTERM, SIGHUP] {
            // Not SIG_IGN, which the started apps would inherit: they could not be terminated then.
            signal(number) { _ in }
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated {
                    check("the test was not interrupted", false)
                    guard let self, !self.isCleaningUp else { return }
                    self.cleanUp()
                    reportAndExit()
                }
            }
            source.resume()
            signals.append(source)
        }
    }

    private func cleanUp() {
        isCleaningUp = true
        releaseOption()
        if let pointerBefore { CGWarpMouseCursorPosition(pointerBefore) }
        for process in [optTab, fixture] where process.isRunning {
            process.terminate()
            if !wait(upTo: 3, until: { !process.isRunning }) { kill(process.processIdentifier, SIGKILL) }
        }
        if hasPressedOption {
            check("Option is released", wait(upTo: 1) { !heldModifiers().contains(.maskAlternate) })
        }
        userApp?.activate()
        let isBack = wait(upTo: 2) { NSWorkspace.shared.frontmostApplication == userApp }
        print("INFO the app from before is in front again: \(isBack)")
    }
}
