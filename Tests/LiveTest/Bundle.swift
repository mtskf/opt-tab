import AppKit
import OptTabCore

/// Writes the PNG files that iconutil turns into an .icns file.
@MainActor func writeIcon(to directory: String) {
    do {
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let pixels = points * scale
                guard let bitmap = NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                    samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }
                let side = CGFloat(pixels)
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
                Glyph.appIcon(side: side).draw(in: NSRect(x: 0, y: 0, width: side, height: side))
                let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
                try bitmap.representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
            }
        }
    } catch {
        print("Writing the icon failed: \(error)")
        exit(1)
    }
}

/// Reads the translations through Bundle, as the app does, without launching it.
@MainActor func checkStrings(in app: String) {
    var passed = true
    func check(_ name: String, _ condition: Bool) {
        print("\(condition ? "PASS" : "FAIL") \(name)")
        passed = passed && condition
    }
    guard let bundle = Bundle(path: app) else { print("FAIL no bundle at \(app)"); exit(1) }
    for (system, expected) in [("ja-AU", "ja"), ("en-AU", "en"), ("fr-FR", "en")] {
        let chosen = Bundle.preferredLocalizations(
            from: bundle.localizations, forPreferences: [system]).first
        check("system language \(system) uses \(expected)", chosen == expected)
        guard let path = bundle.path(forResource: expected, ofType: "lproj"),
              let strings = Bundle(path: path) else { check("\(expected) loads", false); continue }
        let text = strings.localizedString(forKey: "Next", value: nil, table: nil)
        check("\(expected) text is \(text)", text == (expected == "ja" ? "次へ" : "Next"))
    }
    let notices = bundle.url(forResource: "THIRD-PARTY-NOTICES", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    check("the licence of the Lucide icon is in the app",
          notices.contains("Lucide Icons and Contributors") && notices.contains("Permission to use, copy"))
    check("app icon loads", bundle.image(forResource: "AppIcon")?.isValid == true)
    exit(passed ? 0 : 1)
}
