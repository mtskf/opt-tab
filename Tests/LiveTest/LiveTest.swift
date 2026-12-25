import AppKit
import OptTabCore

@MainActor private var failures = 0

@MainActor private func check(_ name: String, _ passed: Bool, _ detail: String = "") {
    print("\(passed ? "PASS" : "FAIL") \(name) \(detail)")
    if !passed { failures += 1 }
}

/// Something the next checks need. Without it they cannot run, so its absence is a failure too.
@MainActor private func require<T>(_ name: String, _ value: T?) -> T? {
    if value == nil { check(name, false) }
    return value
}

private func wait(upTo seconds: TimeInterval = 5, until condition: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
        if condition() { return true }
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    return condition()
}

@MainActor func runLiveTest() {
    guard AXIsProcessTrusted() else {
        print("FAIL this process has no Accessibility permission")
        exit(1)
    }
    WindowCycler.setMessagingTimeout()
    // A fixture that quit early must end in failed checks, not kill this process at the next write.
    signal(SIGPIPE, SIG_IGN)
    let userApp = NSWorkspace.shared.frontmostApplication?.processIdentifier

    let fixture = Process()
    fixture.executableURL = Bundle.main.executableURL
    fixture.arguments = ["--fixture"]
    let input = Pipe(), output = Pipe()
    fixture.standardInput = input
    fixture.standardOutput = output
    do { try fixture.run() } catch { print("FAIL fixture: \(error)"); exit(1) }
    defer { fixture.terminate() }
    let pid = fixture.processIdentifier

    var seen: [AXUIElement] = []
    func read() throws -> WindowCycler.Reading {
        try WindowCycler.windows(pid: pid, seen: &seen)
    }
    /// Title to minimised state, for standard windows only.
    func state() -> [String: Bool] {
        let all = (try? read())?.all ?? []
        return Dictionary(all.map { (WindowCycler.title(of: $0), $0.isMinimised) }) { a, _ in a }
    }
    func window(_ title: String) -> AppWindow? {
        (try? read())?.all.first { WindowCycler.title(of: $0) == title }
    }

    let initial = ["W1": false, "W2": false, "W3": true, "W4": true]
    check("lists standard windows only, minimised included", wait { state() == initial }, "\(state())")

    // Moving the selection through the whole list must not touch any window.
    var selection = SwitchState<AppWindow>()
    if let read = require("reading the windows to select from", try? read()) {
        let began = selection.begin(
            pid: pid, windows: read.all, focused: read.focused, isComplete: read.isComplete, direction: .next,
            includeMinimised: true, now: 0, isMinimised: \.isMinimised)
        var visited = Set<String>()
        // A switch also begins without windows, to say so.
        if !selection.windows.isEmpty {
            for _ in 0..<4 {
                visited.insert(WindowCycler.title(of: selection.windows[selection.selectedIndex]))
                selection.move(.next)
            }
        }
        check("selection reaches every window", began && visited.count == 4)
        selection.cancel()
    }
    check("moving and cancelling change nothing", state() == initial, "\(state())")

    if let target = require("finding W3", window("W3")) {
        check("activate a minimised window", WindowCycler.activate(target))
    }
    let restored = ["W1": false, "W2": false, "W3": false, "W4": true]
    check("only that window is restored", wait { state() == restored }, "\(state())")
    RunLoop.current.run(until: Date().addingTimeInterval(1))
    check("others still keep their state", state() == restored, "\(state())")
    let focusedTitle = (try? read())?.focused.map(WindowCycler.title(of:))
    check("it is the current window", focusedTitle == "W3", "focused=\(focusedTitle ?? "none")")

    if let target = require("finding W1", window("W1")) {
        check("activate a normal window", WindowCycler.activate(target))
        check("it becomes current", wait {
            (try? read())?.focused.map(WindowCycler.title(of:)) == "W1"
        })
    }

    // A stopped process is a real hung app: one time-out of about 1 second, not one per request.
    if let read = require("reading the windows before the hang", try? read()) {
        kill(pid, SIGSTOP)
        let start = ProcessInfo.processInfo.systemUptime
        let titles = WindowCycler.titles(of: read.all)
        let seconds = ProcessInfo.processInfo.systemUptime - start
        kill(pid, SIGCONT)
        check("a hung app costs one time-out",
              titles == ["", "", "", ""] && (0.9..<1.9).contains(seconds), "\(seconds) s")
        check("it answers again afterwards", wait { state() == restored }, "\(state())")
    }

    let closing = require("finding W2", window("W2"))
    try? input.fileHandleForWriting.write(contentsOf: Data("close\n".utf8))
    check("one window left", wait { state() == ["W1": false] }, "\(state())")
    if let closing {
        check("activating a closed window fails safely", !WindowCycler.activate(closing))
    }
    if let read = require("reading the last window", try? read()) {
        let began = selection.begin(
            pid: pid, windows: read.all, focused: read.focused, direction: .next,
            includeMinimised: true, now: 0, isMinimised: \.isMinimised)
        check("one window can be shown", read.all.count == 1 && began, "\(read.all.count) listed")
        check("a quick tap with one window is a no-op", selection.commit() == nil)
    }

    try? input.fileHandleForWriting.close()
    fixture.waitUntilExit()
    check("a quit app is a no-op", (try? read()) == nil)
    let requests = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        .split(separator: "\n")
    check("fixture was asked to make the chosen windows key",
          requests.contains("key W3") && requests.last == "key W1", "\(requests)")
    let userAppNow = NSWorkspace.shared.frontmostApplication?.processIdentifier
    print("INFO frontmost app unchanged: \(userApp == userAppNow)")
    // Checks only, without the prompt, so macOS asks nothing.
    print("INFO this process may control all apps: \(SystemAccess.isAllowed(bundleID: nil)),",
          "an app that does not exist: \(SystemAccess.isAllowed(bundleID: "local.opttab.none"))")
    print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
    exit(failures == 0 ? 0 : 1)
}

/// Goes from a full screen window to another one and back, twice: first as after a fresh start of OptTab, then
/// with windows that were seen before. Takes over the screen for about 20 seconds.
@MainActor func runFullScreenTest() {
    guard AXIsProcessTrusted() else {
        print("FAIL this process has no Accessibility permission")
        exit(1)
    }
    WindowCycler.setMessagingTimeout()
    signal(SIGPIPE, SIG_IGN)
    let userApp = NSWorkspace.shared.frontmostApplication
    let fixture = Process()
    fixture.executableURL = Bundle.main.executableURL
    fixture.arguments = ["--full-screen-fixture"]
    let input = Pipe()
    fixture.standardInput = input
    do { try fixture.run() } catch { print("FAIL fixture: \(error)"); exit(1) }

    var seen: [AXUIElement] = []
    /// The list of a switch: "*" for the current window, "+" for full screen, "@" for another Space.
    func list() -> (rows: [String], windows: [AppWindow]) {
        guard let read = try? WindowCycler.windows(pid: fixture.processIdentifier, seen: &seen) else { return ([], []) }
        var state = SwitchState<AppWindow>()
        _ = state.begin(
            pid: 1, windows: read.all, focused: read.focused, behind: read.behind, direction: .next,
            includeMinimised: true, now: 0, isMinimised: \.isMinimised, isFullScreen: \.isFullScreen,
            isOnOtherSpace: \.isOnOtherSpace)
        let rows = state.windows.enumerated().map { index, window in
            (state.hasCurrent && index == 0 ? "*" : "") + (window.isFullScreen ? "+" : "")
                + (window.isOnOtherSpace ? "@" : "") + WindowCycler.title(of: window)
        }
        return (rows, state.windows)
    }
    func expect(_ name: String, _ rows: Set<String>, first: String) {
        // Later than the change itself, because a switch of the Space is animated.
        let passed = wait(upTo: 10) { list().rows.first == first && Set(list().rows) == rows }
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        let focused = (try? WindowCycler.windows(pid: fixture.processIdentifier, seen: &seen))?.focused
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier == fixture.processIdentifier
        check(name, passed && Set(list().rows) == rows,
              "\(list().rows) focused=\(focused.map(WindowCycler.title(of:)) ?? "none") in front=\(front)")
    }
    func go(to title: String) {
        guard let window = require("finding \(title)", list().windows.first { WindowCycler.title(of: $0) == title })
        else { return }
        check("switch to \(title)", WindowCycler.activate(window))
    }

    expect("in full screen, the others are listed", ["*+W2", "@W1", "@W3"], first: "*+W2")
    seen = []
    go(to: "W1")
    expect("on W1, W3 is here and W2 elsewhere", ["*W1", "W3", "+@W2"], first: "*W1")
    go(to: "W2")
    expect("back in full screen", ["*+W2", "@W1", "@W3"], first: "*+W2")
    go(to: "W3")
    expect("on W3", ["*W3", "W1", "+@W2"], first: "*W3")
    go(to: "W2")
    expect("back again", ["*+W2", "@W1", "@W3"], first: "*+W2")
    check("the test app is still in front",
          NSWorkspace.shared.frontmostApplication?.processIdentifier == fixture.processIdentifier)

    try? input.fileHandleForWriting.close()
    fixture.waitUntilExit()
    userApp?.activate()
    RunLoop.current.run(until: Date().addingTimeInterval(0.5))
    print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
    exit(failures == 0 ? 0 : 1)
}
