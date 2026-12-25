import AppKit

/// The window switcher, modelled on Cmd+Tab: a row of icons in a translucent panel.
/// It never becomes key and never activates this app, so the current app keeps
/// keyboard focus while the panel is open.
public final class SwitcherPanel: NSPanel {
    public struct Window {
        let title: String
        let isMinimised: Bool

        public init(title: String, isMinimised: Bool) {
            self.title = title.isEmpty ? "Untitled window" : title
            self.isMinimised = isMinimised
        }
    }

    public var onClick: ((Int) -> Void)?

    private let content = NSView()
    private let scroll = NSScrollView()
    private let selectedTitle = NSTextField.singleLine(size: 13, alignment: .center)
    private var tiles: [TileView] = []

    private static let padding: CGFloat = 20
    private static let cornerRadius: CGFloat = 28
    private static let titleHeight: CGFloat = 18
    private static let screenMargin: CGFloat = 40
    private static let minimumWidth: CGFloat = 360
    /// Tiles shrink to fit many windows, down to a size at which titles are still readable.
    private static let tileWidths: ClosedRange<CGFloat> = 84...132

    public init() {
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: true)
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none

        scroll.drawsBackground = false
        scroll.documentView = NSView()
        content.addSubview(scroll)
        content.addSubview(selectedTitle)
        contentView = Self.background(around: content)
    }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }

    /// Fills and positions the panel without showing it.
    public func prepare(windows: [Window], icon: NSImage?, selected: Int, on screen: NSRect) {
        let available = screen.width - 2 * (Self.screenMargin + Self.padding)
        let fitting = (available / CGFloat(max(windows.count, 1))).rounded(.down)
        let tileWidth = min(max(fitting, Self.tileWidths.lowerBound), Self.tileWidths.upperBound)
        let tileSize = NSSize(width: tileWidth, height: TileView.height(forWidth: tileWidth))
        let rowWidth = tileWidth * CGFloat(windows.count)
        let visibleWidth = min(rowWidth, available)

        let size = NSSize(
            width: max(visibleWidth + 2 * Self.padding, Self.minimumWidth),
            height: tileSize.height + Self.titleHeight + 2 * Self.padding + 8)
        setFrame(
            NSRect(x: (screen.midX - size.width / 2).rounded(),
                   y: (screen.midY - size.height / 2).rounded(),
                   width: size.width, height: size.height),
            display: false)
        selectedTitle.frame = NSRect(
            x: Self.padding, y: Self.padding - 4,
            width: size.width - 2 * Self.padding, height: Self.titleHeight)
        scroll.frame = NSRect(
            x: ((size.width - visibleWidth) / 2).rounded(), y: selectedTitle.frame.maxY + 8,
            width: visibleWidth, height: tileSize.height)
        scroll.documentView?.frame = NSRect(
            origin: .zero, size: NSSize(width: rowWidth, height: tileSize.height))

        removeTiles()
        tiles = windows.enumerated().map { index, window in
            let tile = TileView(window, icon: icon) { [weak self] in self?.onClick?(index) }
            tile.frame = NSRect(
                origin: NSPoint(x: tileWidth * CGFloat(index), y: 0), size: tileSize)
            scroll.documentView?.addSubview(tile)
            return tile
        }
        select(selected)
    }

    public func select(_ index: Int) {
        guard tiles.indices.contains(index) else { return }
        for (position, tile) in tiles.enumerated() { tile.isSelected = position == index }
        selectedTitle.stringValue = tiles[index].item.title
        tiles[index].scrollToVisible(tiles[index].bounds)
    }

    /// Hides the panel and forgets the window titles.
    public func dismiss() {
        orderOut(nil)
        removeTiles()
        selectedTitle.stringValue = ""
    }

    private func removeTiles() {
        tiles.forEach { $0.removeFromSuperview() }
        tiles = []
    }

    /// The system material: Liquid Glass where macOS has it, otherwise the older blur.
    private static func background(around content: NSView) -> NSView {
        content.autoresizingMask = [.width, .height]
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = cornerRadius
            glass.contentView = content
            return glass
        }
        let blur = NSVisualEffectView()
        blur.material = .hudWindow
        blur.state = .active
        blur.maskImage = roundedMask(radius: cornerRadius)
        blur.addSubview(content)
        return blur
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let side = 2 * radius + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

/// One window: the app icon with a highlight when selected, and the title below.
private final class TileView: NSView {
    let item: SwitcherPanel.Window
    private let onClick: () -> Void
    private let icon = NSImageView()
    private let badge = NSImageView()
    private let title = NSTextField.singleLine(size: 11, alignment: .center)

    private static let titleHeight: CGFloat = 16
    private static let gap: CGFloat = 4

    var isSelected = false {
        didSet {
            title.textColor = isSelected ? .labelColor : .secondaryLabelColor
            setAccessibilitySelected(isSelected)
            needsDisplay = true
        }
    }

    static func height(forWidth width: CGFloat) -> CGFloat { width + gap + titleHeight }

    init(_ window: SwitcherPanel.Window, icon image: NSImage?, onClick: @escaping () -> Void) {
        self.item = window
        self.onClick = onClick
        super.init(frame: .zero)

        icon.image = image
        icon.imageScaling = .scaleProportionallyUpOrDown
        title.stringValue = window.title
        [icon, title].forEach(addSubview)
        if window.isMinimised {
            icon.alphaValue = 0.5
            badge.image = NSImage(systemSymbolName: "minus.circle.fill", accessibilityDescription: nil)
            badge.symbolConfiguration = .init(paletteColors: [.windowBackgroundColor, .systemGray])
            badge.imageScaling = .scaleProportionallyUpOrDown
            addSubview(badge)
        }

        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(window.isMinimised ? "\(window.title), minimised" : window.title)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// The square that holds the icon and its highlight.
    private var highlight: NSRect {
        NSRect(x: 0, y: bounds.height - bounds.width, width: bounds.width, height: bounds.width)
            .insetBy(dx: 2, dy: 2)
    }

    override func layout() {
        super.layout()
        icon.frame = highlight.insetBy(dx: highlight.width * 0.1, dy: highlight.width * 0.1)
        let side = (icon.frame.width * 0.28).rounded()
        badge.frame = NSRect(
            x: icon.frame.maxX - side, y: icon.frame.minY, width: side, height: side)
        title.frame = NSRect(x: 4, y: 0, width: bounds.width - 8, height: Self.titleHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isSelected else { return }
        NSColor.secondarySystemFill.setFill()
        let radius = highlight.width * 0.2
        NSBezierPath(roundedRect: highlight, xRadius: radius, yRadius: radius).fill()
    }

    // The panel is never key, so the first click must already count.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) { onClick() }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }
}

private extension NSTextField {
    /// Titles differ at both ends (document first, app or project last), so the middle is cut.
    static func singleLine(size: CGFloat, alignment: NSTextAlignment) -> NSTextField {
        let field = NSTextField(labelWithString: "")
        field.font = .systemFont(ofSize: size)
        field.alignment = alignment
        field.lineBreakMode = .byTruncatingMiddle
        field.usesSingleLineMode = true
        field.setAccessibilityElement(false)
        return field
    }
}
