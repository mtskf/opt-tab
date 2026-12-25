import AppKit
@testable import OptTabCore

/// Draws the interface into PNG files with made-up titles. Nothing is shown on screen.
/// Appearance and language are forced here only; the app follows the system.
@MainActor func renderReviewImages(to directory: String, resources: String) {
    NSApplication.shared.setActivationPolicy(.prohibited)
    var failures = 0
    func check(_ name: String, _ passed: Bool, _ detail: String = "") {
        print("\(passed ? "PASS" : "FAIL") \(name) \(detail)")
        if !passed { failures += 1 }
    }
    func save(_ name: String, _ data: Data?) {
        let url = URL(fileURLWithPath: directory).appendingPathComponent("\(name).png")
        do { try data?.write(to: url); print(url.path) } catch { check(name, false, "\(error)") }
    }
    func useLanguage(_ code: String) {
        guard let bundle = Bundle(path: "\(resources)/\(code).lproj") else {
            return check("\(code) strings load", false)
        }
        L10n.bundle = bundle
    }
    let modes = [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)]
    /// Sets the mode of this test app, as a system switch would, and lets AppKit apply it.
    func setMode(_ name: NSAppearance.Name?) {
        NSApp.appearance = name.flatMap(NSAppearance.init(named:))
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
    }

    let icon = NSWorkspace.shared.icon(forFile: "/System/Library/CoreServices/Finder.app")
    let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
    func panel(_ windows: [(String, Bool)], selected: Int) -> SwitcherPanel {
        let panel = SwitcherPanel()
        panel.prepare(
            windows: windows.map { .init(title: $0.0, isMinimised: $0.1) }, icon: icon,
            selected: selected, on: screen)
        return panel
    }
    let four = [
        ("Quarterly plan", false),
        ("A long made-up document title that does not fit under one tile - project - Editor", true),
        ("", false), ("Notes", true),
    ]
    let fifteen = (1...15).map {
        ("架空の資料 第\($0)号 とても長い日本語のウィンドウ名で一行には収まらないもの - 下書き\($0).md", $0 % 4 == 0)
    }

    useLanguage("en")
    let fourPanel = panel(four, selected: 1)
    check("no appearance is set", NSApp.appearance == nil && fourPanel.appearance == nil)
    // One panel is drawn in both modes, which also checks that it redraws after a switch.
    for (name, mode) in modes {
        setMode(mode)
        save("panel-4-\(name)", png(of: fourPanel.contentView))
        let difference = maximumDifference(
            png(of: fourPanel.contentView), png(of: panel(four, selected: 1).contentView))
        check("open panel follows the switch to \(name)", difference <= 2, "difference \(difference)")
    }
    setMode(.aqua)
    save("panel-15-japanese", png(of: panel(fifteen, selected: 7).contentView))

    for (language, modes) in [("ja", modes), ("en", [modes[0]])] {
        useLanguage(language)
        for (name, mode) in modes {
            setMode(mode)
            let states: [(String, GuideState)] = [
                ("not-granted", .needsPermission), ("app-missing", .needsApp("Finder")),
                ("refused", .refused("Finder")), ("granted", .ready),
            ]
            for (state, guideState) in states {
                // Before macOS 27.3, access is never limited to some apps.
                for (version, perApp) in [("", true), ("-before-27.3", false)]
                where perApp || state != "app-missing" {
                    let view = PermissionGuide.view(
                        state: guideState, isPerApp: perApp, openSettings: {}, done: {})
                    let window = NSWindow(
                        contentRect: NSRect(origin: .zero, size: view.fittingSize),
                        styleMask: .borderless, backing: .buffered, defer: true)
                    window.isReleasedWhenClosed = false
                    window.contentView = view
                    save("guide-\(language)-\(state)-\(name)\(version)", png(of: view))
                }
            }
        }
    }

    setMode(.aqua)
    save("app-icon", png(of: NSImageView(image: Glyph.appIcon(side: 256)), size: 256))
    save("menu-bar-icon-8x", png(of: magnified(Glyph.menuBarImage()), size: 144))
    exit(failures == 0 ? 0 : 1)
}

/// The icon at 2x menu bar resolution, enlarged without smoothing to show the real pixels.
@MainActor private func magnified(_ image: NSImage) -> NSView {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 36, pixelsHigh: 36, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    guard let bitmap else { return NSView() }
    bitmap.size = image.size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    image.draw(in: NSRect(origin: .zero, size: image.size))
    NSGraphicsContext.restoreGraphicsState()
    let large = NSImage(size: NSSize(width: 144, height: 144), flipped: false) { rect in
        NSColor.white.setFill()
        rect.fill()
        NSGraphicsContext.current?.imageInterpolation = .none
        return bitmap.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1,
                           respectFlipped: true, hints: nil)
    }
    return NSImageView(image: large)
}

@MainActor private func png(of view: NSView?, size: CGFloat? = nil) -> Data? {
    guard let view else { return nil }
    if let size { view.frame = NSRect(x: 0, y: 0, width: size, height: size) }
    view.layoutSubtreeIfNeeded()
    guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    return bitmap.representation(using: .png, properties: [:])
}

/// Largest difference of any colour channel (0-255), or 255 if the images cannot be compared.
private func maximumDifference(_ a: Data?, _ b: Data?) -> Int {
    guard let a = a.flatMap(NSBitmapImageRep.init(data:)), let b = b.flatMap(NSBitmapImageRep.init(data:)),
          a.bytesPerRow == b.bytesPerRow, a.pixelsHigh == b.pixelsHigh,
          let left = a.bitmapData, let right = b.bitmapData else { return 255 }
    return (0..<a.bytesPerRow * a.pixelsHigh).reduce(0) { max($0, abs(Int(left[$1]) - Int(right[$1]))) }
}
