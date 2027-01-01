import AppKit

/// Reports which window the app was asked to make key. The fixture is never active, so
/// this request is the closest observable sign that keyboard input would go there.
private final class FixtureWindow: NSWindow {
    override func makeKey() {
        print("key \(title)")
        fflush(stdout)
        super.makeKey()
    }
}

/// Four small, almost transparent windows and a utility panel. Commands on stdin:
/// "close" leaves only W1; end of input quits.
@MainActor func runFixture() {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    var windows: [NSWindow] = (1...4).map { number in
        let window = FixtureWindow(
            contentRect: NSRect(x: 20 * number, y: 20 * number, width: 120, height: 60),
            styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "W\(number)"
        return window
    }
    windows.append(NSPanel(
        contentRect: NSRect(x: 10, y: 10, width: 120, height: 60),
        styleMask: [.titled, .utilityWindow], backing: .buffered, defer: false))
    for window in windows {
        window.isReleasedWhenClosed = false
        window.alphaValue = 0.05
        window.ignoresMouseEvents = true
        window.orderBack(nil)
    }
    windows[2].miniaturize(nil)
    windows[3].miniaturize(nil)

    Thread.detachNewThread {
        while let line = readLine() {
            if line == "close" {
                DispatchQueue.main.async { windows.dropFirst().forEach { $0.close() } }
            }
        }
        exit(0)
    }
    app.run()
}

/// An ordinary app in front, with a Window menu and three windows, W2 in full screen if asked for. End of input quits.
@MainActor func runFrontFixture(fullScreen: Bool) {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let bar = NSMenu()
    for title in ["Fixture", "Window"] {
        let item = bar.addItem(withTitle: title, action: nil, keyEquivalent: "")
        item.submenu = NSMenu(title: title)
    }
    app.mainMenu = bar
    app.windowsMenu = bar.items[1].submenu
    let windows: [NSWindow] = (1...3).map { number in
        let window = NSWindow(
            contentRect: NSRect(x: 200 + 60 * number, y: 300, width: 480, height: 240),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "W\(number)"
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.collectionBehavior = .fullScreenPrimary
        window.makeKeyAndOrderFront(nil)
        return window
    }
    if fullScreen {
        // Only once the app is in front, because becoming active can give the focus to another window. A user also
        // enters full screen from the window they are on.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                MainActor.assumeIsolated {
                    guard !windows[1].styleMask.contains(.fullScreen) else { return }
                    windows[1].makeKeyAndOrderFront(nil)
                    windows[1].toggleFullScreen(nil)
                }
            }
        }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { app.activate(ignoringOtherApps: true) }
    Thread.detachNewThread {
        while readLine() != nil {}
        exit(0)
    }
    app.run()
}
