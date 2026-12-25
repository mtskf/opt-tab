import AppKit
import Testing
@testable import OptTabCore

@MainActor struct GlyphTests {
    /// Draws the image at its own size, so that small sizes show the real pixels.
    private func bitmap(_ image: NSImage, scale: Int) throws -> NSBitmapImageRep {
        let pixels = Int(image.size.width) * scale
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = image.size
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        image.draw(in: NSRect(origin: .zero, size: image.size))
        return bitmap
    }

    /// Heights of the runs of values above `threshold`, from the top.
    private func bands(_ values: [CGFloat], above threshold: CGFloat) -> [Int] {
        values.split { $0 <= threshold }.map(\.count)
    }

    @Test(arguments: [1, 2]) func menuBarIconShowsThreeWindows(scale: Int) throws {
        let image = Glyph.menuBarImage()
        #expect(image.isTemplate)
        #expect(image.size == NSSize(width: 18, height: 18))
        let bitmap = try bitmap(image, scale: scale)
        let column = (0..<bitmap.pixelsHigh).map {
            bitmap.colorAt(x: bitmap.pixelsWide / 2, y: $0)?.alphaComponent ?? 0
        }
        let found = bands(column, above: 0.5)
        #expect(found.count == 3)
        // The front window is at the bottom and much taller than the two behind it.
        #expect(found.last ?? 0 >= 4 * (found.first ?? 0))
    }

    @Test(arguments: [16, 32, 64, 128, 256, 512, 1024]) func appIconShowsThreeWindows(side: Int) throws {
        let bitmap = try bitmap(Glyph.appIcon(side: CGFloat(side)), scale: 1)
        // Just right of the middle: through all three windows and the title line. Red separates
        // the white windows from the navy.
        let x = side / 2 + side / 32
        let column = (0..<side).map { bitmap.colorAt(x: x, y: $0)?.redComponent ?? 0 }
        // The back window, the middle one, and the front one above and below its title.
        #expect(bands(column, above: 0.42).count == 4)
    }

    @Test(arguments: [1, 2]) func appIconShadowFallsDown(scale: Int) throws {
        let bitmap = try bitmap(Glyph.appIcon(side: 512), scale: scale)
        let column = (0..<bitmap.pixelsHigh).map {
            bitmap.colorAt(x: bitmap.pixelsWide / 2, y: $0)?.alphaComponent ?? 0
        }
        let top = try #require(column.firstIndex { $0 > 0.98 })
        let bottom = try #require(column.lastIndex { $0 > 0.98 })
        #expect(column[bottom + 4 * scale] > column[top - 4 * scale] + 0.05)
    }
}
