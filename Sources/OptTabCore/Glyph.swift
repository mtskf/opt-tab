import AppKit

/// Two stacked windows: the menu bar icon, and the mark on the app icon.
public enum Glyph {
    /// A template image, which the menu bar tints for light and dark.
    public static func menuBarImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            draw(in: rect, color: .black)
            return true
        }
        image.isTemplate = true
        return image
    }

    /// The standard macOS grid: an 824 pt body in a 1024 pt image.
    static let appIconGrid: CGFloat = 1024
    static let appIconBody: CGFloat = 824

    public static func appIcon(side: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let unit = side / appIconGrid
            let margin = (appIconGrid - appIconBody) / 2 * unit
            let body = rect.insetBy(dx: margin, dy: margin)
            NSColor(white: 0.11, alpha: 1).setFill()
            NSBezierPath(roundedRect: body, xRadius: 185 * unit, yRadius: 185 * unit).fill()
            draw(in: body.insetBy(dx: 170 * unit, dy: 170 * unit), color: NSColor(white: 0.96, alpha: 1))
            return true
        }
    }

    /// Drawn on an 18 pt grid. The gap around the front window shows what is behind.
    private static func draw(in rect: NSRect, color: NSColor) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let unit = rect.width / 18
        func window(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat,
                    _ radius: CGFloat) -> CGPath {
            CGPath(
                roundedRect: CGRect(x: rect.minX + x * unit, y: rect.minY + y * unit,
                                    width: width * unit, height: height * unit),
                cornerWidth: radius * unit, cornerHeight: radius * unit, transform: nil)
        }
        // Clip the front window's outline away instead of erasing it, so that this also
        // works on top of the app icon's body.
        context.saveGState()
        context.addRect(rect)
        context.addPath(window(-0.5, 1, 14, 11.5, 3.5))
        context.clip(using: .evenOdd)
        context.addPath(window(5.75, 6.75, 10.5, 8, 2))
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(1.5 * unit)
        context.strokePath()
        context.restoreGState()
        context.addPath(window(1, 2.5, 11, 8.5, 2.25))
        context.setFillColor(color.cgColor)
        context.fillPath()
    }
}
