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
