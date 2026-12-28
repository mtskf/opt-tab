import AppKit
import OptTabCore

/// An ordinary app with a Window menu and `count` windows. Quits when it is killed.
@MainActor func runPlainFixture(name: String, count: Int) {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let bar = NSMenu()
    for title in [name, "Window"] {
        let item = bar.addItem(withTitle: title, action: nil, keyEquivalent: "")
        item.submenu = NSMenu(title: title)
    }
    app.mainMenu = bar
    app.windowsMenu = bar.items[1].submenu
    var windows: [NSWindow] = []
    for number in 1...count {
        let window = NSWindow(
            contentRect: NSRect(x: 150 + 60 * number, y: 300, width: 480, height: 240),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "\(name)\(number)"
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.collectionBehavior = .fullScreenPrimary
        window.makeKeyAndOrderFront(nil)
        windows.append(window)
    }
    withExtendedLifetime(windows) { app.run() }
}

private func copy(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(element, name as CFString, &value)
    return value
}
private func pause(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
private func frontPID() -> pid_t { NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0 }
@discardableResult private func bringToFront(_ pid: pid_t) -> AXError {
    AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
}
private func onScreen(_ pid: pid_t) -> Int {
    let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    return all.filter { $0[kCGWindowOwnerPID as String] as? pid_t == pid && $0[kCGWindowLayer as String] as? Int == 0 }.count
}

/// `a` is the app that is switched, `b` the neighbour in full screen.
@MainActor func runSpacesExperiment(a: pid_t, b: pid_t, method: String, interval: Double, rounds: Int, recent: Bool) {
    guard AXIsProcessTrusted() else { print("NOT TRUSTED"); exit(1) }
    WindowCycler.setMessagingTimeout()
    func enterFullScreen(_ pid: pid_t) {
        print("front error", bringToFront(pid).rawValue); pause(1)
        let windows = copy(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement] ?? []
        if windows.contains(where: { copy($0, "AXFullScreen") as? Bool == true }) { return }
        guard let window = windows.first(where: { copy($0, kAXSubroleAttribute) as? String == kAXStandardWindowSubrole })
        else { print("no window of \(pid)"); return }
        let error = AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanTrue)
        pause(3)
        print("full screen \(pid):", error.rawValue, copy(window, "AXFullScreen") as? Bool ?? false)
    }
    var seen: [AXUIElement] = []
    _ = try? WindowCycler.windows(pid: a, seen: &seen)
    enterFullScreen(b)
    enterFullScreen(a)
    var toFull = 0, toDesk = 0, wrong = 0, transient = 0, notReached = 0
    for round in 1...rounds {
        if recent { bringToFront(b); pause(1.5); bringToFront(a); pause(1.5) }
        guard let read = try? WindowCycler.windows(pid: a, seen: &seen) else { print("read failed"); continue }
        var state = SwitchState<AppWindow>()
        _ = state.begin(pid: a, windows: read.all, focused: read.focused, behind: read.behind, direction: .next,
                        includeMinimised: false, now: 0, isMinimised: \.isMinimised, isFullScreen: \.isFullScreen,
                        isOnOtherSpace: \.isOnOtherSpace)
        // Always across the Spaces.
        // `focused` itself lacks the full screen mark.
        let isFull = read.all.first { $0 == read.focused }?.isFullScreen ?? false
        guard let target = state.windows.first(where: { isFull ? !$0.isFullScreen : $0.isFullScreen || $0.isOnOtherSpace })
        else { print("round \(round): no target in \(state.windows.count) windows"); pause(1); continue }
        if target.isFullScreen { toFull += 1 } else { toDesk += 1 }
        if method == "first" { bringToFront(a) }
        let done = WindowCycler.activate(target)
        if method == "after" { bringToFront(a) }
        var timeline: [String] = [], last: pid_t = -1
        let start = Date()
        while Date().timeIntervalSince(start) < interval {
            let front = frontPID()
            if front != last {
                last = front
                let name = front == a ? "A" : front == b ? "B" : "other(\(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?"))"
                timeline.append("\(name)@\(Int(Date().timeIntervalSince(start) * 1000))")
            }
            pause(0.01)
        }
        let after = (try? WindowCycler.windows(pid: a, seen: &seen))?.focused
        let reached = after == target
        if last != a { wrong += 1 } else if timeline.count > 1 { transient += 1 }
        if !reached { notReached += 1 }
        if last != a || timeline.count > 1 || !reached || round <= 4 {
            print("round \(round) to \(target.isFullScreen ? "full" : "desk") menu=\(target.isKnownOnlyFromMenu) done=\(done)",
                  "front=\(timeline) reached=\(reached) onscreen A=\(onScreen(a)) B=\(onScreen(b))")
        }
        if last != a { bringToFront(a); pause(1.5) }
    }
    print("RESULT method=\(method) interval=\(interval) recent=\(recent): wrong \(wrong), transient \(transient), notReached \(notReached) of \(rounds), to full \(toFull), to desk \(toDesk)")
    exit(0)
}
