import AppKit

/// The window switcher, modelled on Cmd+Tab: a row of icons in a translucent panel.
/// It never becomes key and never activates this app, so the current app keeps
/// keyboard focus while the panel is open.
public final class SwitcherPanel: NSPanel {
    public struct Window {
        let title: String
        let isMinimised: Bool

        public init(title: String, isMinimised: Bool) {
            self.title = title.isEmpty ? L10n.text("Untitled window") : title
            self.isMinimised = isMinimised
        }
    }

    public var onClick: ((Int) -> Void)?
    /// False as soon as the panel is dismissed, while it still fades out.
    public private(set) var isOpen = false

    private typealias Metrics = Design.Panel
    private let content = NSView()
    private let scroll = NSScrollView()
    private let highlight = HighlightView()
    private let selectedTitle = NSTextField.label(size: Metrics.selectedTitleSize, weight: .semibold)
    private var tiles: [TileView] = []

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

        selectedTitle.truncateMiddle()
        scroll.drawsBackground = false
        scroll.documentView = NSView()
        scroll.documentView?.addSubview(highlight)
        content.addSubview(scroll)
        content.addSubview(selectedTitle)
    }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }

    /// Fills and positions the panel without showing it.
    public func prepare(windows: [Window], icon: NSImage?, selected: Int, on screen: NSRect) {
        let count = CGFloat(max(windows.count, 1))
        let available = screen.width - 2 * (Metrics.screenMargin + Metrics.padding)
        let fitting = ((available + Metrics.tileSpacing) / count - Metrics.tileSpacing
            - 2 * Metrics.highlightInset).rounded(.down)
        let iconSize = min(max(fitting, Metrics.iconSizes.lowerBound), Metrics.iconSizes.upperBound)
        let tile = NSSize(
            width: iconSize + 2 * Metrics.highlightInset,
            height: iconSize + 2 * Metrics.highlightInset + Metrics.tileTitleGap
                + Metrics.tileTitleHeight)
        let step = tile.width + Metrics.tileSpacing
        let rowWidth = step * count - Metrics.tileSpacing
        let visibleWidth = min(rowWidth, available)

        let size = NSSize(
            width: max(visibleWidth + 2 * Metrics.padding, Metrics.minimumWidth),
            height: tile.height + Metrics.selectedTitleGap + Metrics.selectedTitleHeight
                + 2 * Metrics.padding)
        setFrame(
            NSRect(x: (screen.midX - size.width / 2).rounded(),
                   y: (screen.midY - size.height / 2).rounded(),
                   width: size.width, height: size.height),
            display: false)
        contentView = Self.background(around: content, radius: Design.panelRadius(icon: iconSize))
        content.frame = NSRect(origin: .zero, size: size)
        // Clear of the rounded bottom corners.
        let titleInset = Metrics.padding + Design.highlightRadius(icon: iconSize) / 2
        selectedTitle.frame = NSRect(
            x: titleInset, y: Metrics.padding,
            width: size.width - 2 * titleInset, height: Metrics.selectedTitleHeight)
        scroll.frame = NSRect(
            x: ((size.width - visibleWidth) / 2).rounded(),
            y: selectedTitle.frame.maxY + Metrics.selectedTitleGap,
            width: visibleWidth, height: tile.height)
        scroll.documentView?.frame = NSRect(x: 0, y: 0, width: rowWidth, height: tile.height)

        removeTiles()
        tiles = windows.enumerated().map { index, window in
            let view = TileView(window, icon: icon) { [weak self] in self?.onClick?(index) }
            view.frame = NSRect(origin: NSPoint(x: step * CGFloat(index), y: 0), size: tile)
            scroll.documentView?.addSubview(view)
            return view
        }
        highlight.radius = Design.highlightRadius(icon: iconSize)
        select(selected, animated: false)
    }

    public func select(_ index: Int, animated: Bool = true) {
        guard tiles.indices.contains(index) else { return }
        for (position, tile) in tiles.enumerated() { tile.isSelected = position == index }
        let tile = tiles[index]
        selectedTitle.stringValue = tile.item.title
        tile.scrollToVisible(tile.bounds)

        let target = tile.convert(tile.iconArea, to: scroll.documentView)
        let duration = animated ? Design.Motion.duration(Design.Motion.highlight) : 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            // A zero duration also replaces an animation that is still running.
            highlight.animator().frame = target
        }
        if duration == 0 { highlight.frame = target }
    }

    public func present() {
        isOpen = true
        alphaValue = 0
        orderFrontRegardless()
        fade(to: 1, duration: Design.Motion.fadeIn)
    }

    /// Fades out and then forgets the window titles. The caller does not wait for the fade.
    public func dismiss() {
        guard isOpen else { return }
        isOpen = false
        fade(to: 0, duration: Design.Motion.fadeOut) { [weak self] in
            // A new switch may have opened the panel again in the meantime.
            guard let self, !isOpen else { return }
            orderOut(nil)
            removeTiles()
            selectedTitle.stringValue = ""
        }
    }

    private func fade(to alpha: CGFloat, duration: TimeInterval, then: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Design.Motion.duration(duration)
            animator().alphaValue = alpha
        }, completionHandler: then)
    }

    private func removeTiles() {
        tiles.forEach { $0.removeFromSuperview() }
        tiles = []
    }

    /// The system material: Liquid Glass where macOS has it, otherwise the older blur.
    /// Both follow Reduce Transparency and light or dark mode by themselves.
    private static func background(around content: NSView, radius: CGFloat) -> NSView {
        content.removeFromSuperview()
        content.autoresizingMask = [.width, .height]
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = radius
            glass.contentView = content
            return glass
        }
        let blur = NSVisualEffectView()
        blur.material = .hudWindow
        blur.state = .active
        blur.maskImage = roundedMask(radius: radius)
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

/// The rounded shape behind the selected icon. It slides between tiles.
private final class HighlightView: NSView {
    var radius: CGFloat = 0 { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.secondarySystemFill.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        guard Design.increasesContrast else { return }
        NSColor.labelColor.setStroke()
        let edge = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: radius - 1, yRadius: radius - 1)
        edge.lineWidth = 2
        edge.stroke()
    }
}

/// One window: the app icon, with a badge when minimised, and the title below.
private final class TileView: NSView {
    private typealias Metrics = Design.Panel
    let item: SwitcherPanel.Window
    private let onClick: () -> Void
    private let icon = NSImageView()
    private let badge = NSImageView()
    private let title = NSTextField.label(size: Metrics.tileTitleSize)

    var isSelected = false {
        didSet {
            // Full label colour in both states, because dimmed text can fall below 4.5:1 on
            // glass over a mid-grey backdrop. Weight marks the selection instead.
            title.font = .systemFont(
                ofSize: Metrics.tileTitleSize, weight: isSelected ? .semibold : .regular)
            setAccessibilitySelected(isSelected)
        }
    }

    init(_ item: SwitcherPanel.Window, icon image: NSImage?, onClick: @escaping () -> Void) {
        self.item = item
        self.onClick = onClick
        super.init(frame: .zero)

        icon.image = image
        icon.imageScaling = .scaleProportionallyUpOrDown
        title.stringValue = item.title
        title.truncateMiddle()
        [icon, title].forEach(addSubview)
        if item.isMinimised {
            icon.alphaValue = Metrics.minimisedIconAlpha
            badge.image = NSImage(systemSymbolName: "minus.circle.fill", accessibilityDescription: nil)
            badge.symbolConfiguration = .init(paletteColors: [.windowBackgroundColor, .labelColor])
            badge.imageScaling = .scaleProportionallyUpOrDown
            addSubview(badge)
        }

        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(
            item.isMinimised
                ? String(format: L10n.text("%@, minimised"), item.title) : item.title)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// The square that holds the icon and its highlight.
    var iconArea: NSRect {
        NSRect(x: 0, y: bounds.height - bounds.width, width: bounds.width, height: bounds.width)
    }

    override func layout() {
        super.layout()
        icon.frame = iconArea.insetBy(dx: Metrics.highlightInset, dy: Metrics.highlightInset)
        let side = (icon.frame.width * Metrics.badgeScale).rounded()
        badge.frame = NSRect(
            x: icon.frame.maxX - side, y: icon.frame.minY, width: side, height: side)
        title.frame = NSRect(x: 0, y: 0, width: bounds.width, height: Metrics.tileTitleHeight)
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
    /// The tile already speaks the title, so VoiceOver skips this copy.
    func truncateMiddle() {
        alignment = .center
        lineBreakMode = .byTruncatingMiddle
        usesSingleLineMode = true
        setAccessibilityElement(false)
    }
}
