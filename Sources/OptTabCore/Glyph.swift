import AppKit
import SwiftUI // For its continuous corners, which NSBezierPath and CGPath do not have.

/// A front window with two more behind it: the menu bar icon, and the mark on the app icon.
public enum Glyph {
    /// A template image, which the menu bar tints for light and dark.
    public static func menuBarImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            for box in [Mark.regular.back, Mark.regular.middle, Mark.regular.front] {
                fill(box, of: .regular, in: rect, .black, context)
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Lucide's "hat-glasses", for a private browser window. A template image. Its licence is in
    /// THIRD-PARTY-NOTICES.txt, which the build script puts into the app.
    static func incognitoImage(side: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.scaleBy(x: rect.width / 24, y: rect.height / 24)
            context.addPath(hatAndGlasses)
            context.setLineWidth(2)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.setStrokeColor(.black)
            context.strokePath()
            return true
        }
        image.isTemplate = true
        return image
    }

    /// The lines of the original, on its grid of 24 with y pointing down.
    private static var hatAndGlasses: CGPath {
        let path = CGMutablePath()
        // The bridge of the glasses.
        path.move(to: CGPoint(x: 14, y: 18))
        path.addShortArc(to: CGPoint(x: 10, y: 18), radius: 2, clockwise: false)
        // The hat, from its right side to its left.
        path.move(to: CGPoint(x: 19, y: 11))
        path.addLine(to: CGPoint(x: 16.89, y: 4.343))
        path.addShortArc(to: CGPoint(x: 14.138, y: 3.195), radius: 2, clockwise: false)
        path.addLine(to: CGPoint(x: 12.862, y: 3.805))
        path.addShortArc(to: CGPoint(x: 12, y: 4), radius: 2, clockwise: true)
        path.addLine(to: CGPoint(x: 8.5, y: 4))
        path.addShortArc(to: CGPoint(x: 6.575, y: 5.456), radius: 2, clockwise: false)
        path.addLine(to: CGPoint(x: 5, y: 11))
        // Its brim.
        path.move(to: CGPoint(x: 2, y: 11))
        path.addLine(to: CGPoint(x: 22, y: 11))
        // The glasses.
        path.addEllipse(in: CGRect(x: 14, y: 15, width: 6, height: 6))
        path.addEllipse(in: CGRect(x: 4, y: 15, width: 6, height: 6))
        return path
    }

    /// The standard macOS grid: an 824 pt body in a 1024 pt image.
    static let appIconGrid: CGFloat = 1024
    static let appIconBody: CGFloat = 824

    public static func appIcon(side: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: side, height: side), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let scale = abs(context.ctm.d)
            let unit = side / appIconGrid
            let margin = (appIconGrid - appIconBody) / 2 * unit
            let body = rect.insetBy(dx: margin, dy: margin)
            drawBody(in: body, radius: 185 * unit, side: side, scale: scale, context: context)

            // Below this size, the gaps between the windows of the regular mark are lost.
            let isSmall = side * scale < 24
            let mark = isSmall ? Mark.small : .regular
            let inset = body.width * (1 - 0.62) / 2
            let area = isSmall ? rect : body.insetBy(dx: inset, dy: inset)
            fill(mark.back, of: mark, in: area, NSColor(white: 1, alpha: 0.45), context)
            fill(mark.middle, of: mark, in: area, NSColor(white: 1, alpha: 0.72), context)
            fill(mark.front, of: mark, in: area, .white, context)
            fill(mark.dot, of: mark, in: area, color(0x0A7BFF), context)
            fill(mark.title, of: mark, in: area, color(0x16325F), context)
            return true
        }
    }

    /// Where the parts are on a square grid, with y pointing down.
    private struct Mark {
        struct Box {
            let x, y, width, height, radius: CGFloat
            init(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) {
                (self.x, self.y, self.width, self.height, self.radius) = (x, y, width, height, radius)
            }
        }
        let grid: CGFloat
        let back, middle, front, dot, title: Box

        static let regular = Mark(
            grid: 18, back: Box(5.6, 1.6, 6.8, 1.6, 0.8), middle: Box(3.6, 4.3, 10.8, 1.6, 0.8),
            front: Box(1.5, 7, 15, 9.2, 2.4), dot: Box(3.5, 9, 1.9, 1.9, 0.95),
            title: Box(6.4, 9.2, 6, 1.5, 0.75))
        /// For the 16 pixel app icon: covers the whole image, one unit per pixel, so that edges are sharp.
        static let small = Mark(
            grid: 16, back: Box(6, 3, 4, 1, 0), middle: Box(5, 5, 6, 1, 0),
            front: Box(4, 7, 8, 5, 1), dot: Box(5, 8, 1, 1, 0), title: Box(7, 8, 3, 1, 0))
    }

    private static func drawBody(
        in rect: NSRect, radius: CGFloat, side: CGFloat, scale: CGFloat, context: CGContext
    ) {
        context.saveGState()
        defer { context.restoreGState() }
        // Shadows ignore the scale of the context. A positive height is down in an NSImage.
        context.setShadow(
            offset: CGSize(width: 0, height: side * 0.01 * scale), blur: side * 0.024 * scale,
            color: NSColor(white: 0, alpha: 0.28).cgColor)
        // In a layer, the shadow falls from the clipped shape. Otherwise the clip would cut it off.
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.addPath(Path(roundedRect: rect, cornerRadius: radius, style: .continuous).cgPath)
        context.clip()
        NSGradient(starting: color(0x3F74BD), ending: color(0x16315F))?.draw(
            from: NSPoint(x: rect.midX, y: rect.minY), to: NSPoint(x: rect.midX, y: rect.maxY))
        context.endTransparencyLayer()
    }

    private static func fill(
        _ box: Mark.Box, of mark: Mark, in rect: NSRect, _ color: NSColor, _ context: CGContext
    ) {
        let unit = rect.width / mark.grid
        let frame = CGRect(x: rect.minX + box.x * unit, y: rect.minY + box.y * unit,
                           width: box.width * unit, height: box.height * unit)
        context.addPath(
            Path(roundedRect: frame, cornerRadius: box.radius * unit, style: .continuous).cgPath)
        context.setFillColor(color.cgColor)
        context.fillPath()
    }

    private static func color(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

private extension CGMutablePath {
    /// The shorter arc from the current point, as SVG describes it. `clockwise` is as seen with y pointing down.
    func addShortArc(to end: CGPoint, radius: CGFloat, clockwise: Bool) {
        let start = currentPoint
        let dx = end.x - start.x, dy = end.y - start.y
        let length = hypot(dx, dy)
        // From the middle of the straight line to the centre of the circle.
        let distance = max(radius * radius - length * length / 4, 0).squareRoot() * (clockwise ? 1 : -1)
        let center = CGPoint(
            x: (start.x + end.x) / 2 - dy / length * distance, y: (start.y + end.y) / 2 + dx / length * distance)
        // Core Graphics names the direction as seen with y pointing up.
        addArc(
            center: center, radius: radius, startAngle: atan2(start.y - center.y, start.x - center.x),
            endAngle: atan2(end.y - center.y, end.x - center.x), clockwise: !clockwise)
    }
}
