import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    // The delegate is a weak reference; keep it alive while the app runs.
    withExtendedLifetime(delegate) { app.run() }
}
