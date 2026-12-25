import AppKit
import OptTabCore

@MainActor private var failures = 0

@MainActor private func check(_ name: String, _ passed: Bool, _ detail: String = "") {
    print("\(passed ? "PASS" : "FAIL") \(name) \(detail)")
    if !passed { failures += 1 }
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

    /// Title to minimised state, for standard windows only.
    func state() -> [String: Bool] {
        let all = WindowCycler.windows(pid: pid)?.all ?? []
        return Dictionary(all.map { (WindowCycler.title(of: $0), $0.isMinimised) }) { a, _ in a }
    }
    func window(_ title: String) -> AppWindow? {
        WindowCycler.windows(pid: pid)?.all.first { WindowCycler.title(of: $0) == title }
    }

    let initial = ["W1": false, "W2": false, "W3": true, "W4": true]
    check("lists standard windows only, minimised included", wait { state() == initial }, "\(state())")

    // Moving the selection through the whole list must not touch any window.
    var selection = SwitchState<AppWindow>()
    if let read = WindowCycler.windows(pid: pid) {
        let began = selection.begin(
            pid: pid, windows: read.all, focused: read.focused, direction: .next,
            includeMinimised: true, now: 0, isMinimised: \.isMinimised)
        var visited = Set<String>()
        for _ in 0..<4 {
            visited.insert(WindowCycler.title(of: selection.windows[selection.selectedIndex]))
            selection.move(.next)
        }
        check("selection reaches every window", began && visited.count == 4)
        selection.cancel()
    }
    check("moving and cancelling change nothing", state() == initial, "\(state())")

    if let target = window("W3") {
        check("activate a minimised window", WindowCycler.activate(target))
    }
    let restored = ["W1": false, "W2": false, "W3": false, "W4": true]
    check("only that window is restored", wait { state() == restored }, "\(state())")
    RunLoop.current.run(until: Date().addingTimeInterval(1))
    check("others still keep their state", state() == restored, "\(state())")
    let focusedTitle = WindowCycler.windows(pid: pid)?.focused.map(WindowCycler.title(of:))
    check("it is the current window", focusedTitle == "W3", "focused=\(focusedTitle ?? "none")")

    if let target = window("W1") {
        check("activate a normal window", WindowCycler.activate(target))
        check("it becomes current", wait {
            WindowCycler.windows(pid: pid)?.focused.map(WindowCycler.title(of:)) == "W1"
        })
    }

    let closing = window("W2")
    input.fileHandleForWriting.write(Data("close\n".utf8))
    check("one window left", wait { state() == ["W1": false] }, "\(state())")
    if let closing {
        check("activating a closed window fails safely", !WindowCycler.activate(closing))
    }
    if let read = WindowCycler.windows(pid: pid) {
        let began = selection.begin(
            pid: pid, windows: read.all, focused: read.focused, direction: .next,
            includeMinimised: true, now: 0, isMinimised: \.isMinimised)
        check("one window is a no-op", !began)
    }

    try? input.fileHandleForWriting.close()
    fixture.waitUntilExit()
    check("a quit app is a no-op", WindowCycler.windows(pid: pid) == nil)
    let requests = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        .split(separator: "\n")
    check("fixture was asked to make the chosen windows key",
          requests.contains("key W3") && requests.last == "key W1", "\(requests)")
    let userAppNow = NSWorkspace.shared.frontmostApplication?.processIdentifier
    print("INFO frontmost app unchanged: \(userApp == userAppNow)")
    print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
    exit(failures == 0 ? 0 : 1)
}

@MainActor func renderPanel(to directory: String) {
    NSApplication.shared.setActivationPolicy(.prohibited)
    let icon = NSWorkspace.shared.icon(for: .folder)
    let long = "A very long made-up document title that cannot possibly fit into one row of the list - project - Editor"
    let few = [("Quarterly plan", false), (long, true), ("", false), ("Notes", true)]
    let many = (1...40).map { ("Window \($0)", $0 % 5 == 0) }
    let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
    for (name, rows, selected, appearance) in [
        ("light", few, 1, NSAppearance.Name.aqua), ("dark", few, 1, .darkAqua),
        ("many", many, 30, .aqua),
    ] {
        let panel = SwitcherPanel()
        panel.appearance = NSAppearance(named: appearance)
        panel.prepare(
            rows: rows.map { .init(title: $0.0, isMinimised: $0.1) }, icon: icon,
            selected: selected, on: screen)
        guard let view = panel.contentView else { continue }
        view.layoutSubtreeIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let url = URL(fileURLWithPath: directory).appendingPathComponent("panel-\(name).png")
        do { try bitmap.representation(using: .png, properties: [:])?.write(to: url) } catch { print(error) }
        print("\(url.path) \(panel.frame.size) visible=\(panel.isVisible)")
    }
}
