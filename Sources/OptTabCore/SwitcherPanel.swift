import AppKit

/// The window switcher: the app's name once, then a list of window titles, in a translucent panel.
/// It never becomes key and never activates this app, so the current app keeps
/// keyboard focus while the panel is open.
public final class SwitcherPanel: NSPanel {
    public struct Window {
        let title: String
        /// The browser's words for a private window. The row shows an icon before the title instead, and only
        /// VoiceOver reads them.
        let incognito: String
        /// Follows the title and stays whole when the title is too long, unless it does not fit the row by itself.
        let ending: String
        let isMinimised: Bool
        let isFullScreen: Bool
        /// The window the user is on, whatever is selected.
        let isCurrent: Bool
        /// Where the folder of a Finder window is. Known only after the panel has opened: see `showFolder`.
        var folder: String?

        public init(
            title: String, incognito: String = "", ending: String = "", isMinimised: Bool,
            isFullScreen: Bool = false, isCurrent: Bool
        ) {
            self.title = title.isEmpty ? L10n.text("Untitled window") : title
            self.incognito = incognito
            self.ending = ending
            self.isMinimised = isMinimised
            self.isFullScreen = isFullScreen
            self.isCurrent = isCurrent
        }

        /// What VoiceOver reads for the row.
        var spokenTitle: String {
            var title = title + incognito + ending
            if let folder { title = String(format: L10n.text("%1$@, in %2$@"), title, folder) }
            // A minimised window is never the current one.
            if isMinimised { return String(format: L10n.text("%@, minimised"), title) }
            let spoken = isCurrent ? String(format: L10n.text("%@, current window"), title) : title
            return isFullScreen ? String(format: L10n.text("%@, full screen"), spoken) : spoken
        }

        /// The icon at the right edge of the row.
        func mark() -> NSImageView? {
            // Full label colour for all that describes a window, because dimmed text and icons can have
            // too little contrast on glass over a mid-grey backdrop. Only the gear and the place of a Finder
            // folder, which must not look like a part of the title, are grey.
            if isMinimised {
                return .symbol(
                    "dock.arrow.down.rectangle", size: Design.Icon.minimisedSize, color: .labelColor)
            }
            if isCurrent {
                return .symbol(
                    "circle.fill", size: Design.Icon.currentSize, color: .controlAccentColor)
            }
            if isFullScreen {
                return .symbol(
                    "arrow.up.left.and.arrow.down.right", size: Design.Icon.fullScreenSize,
                    color: .labelColor)
            }
            return nil
        }

        /// The rows of a switch, in its order.
        public static func list<Item>(
            of state: SwitchState<Item>, titles: [ShortTitle], isMinimised: (Item) -> Bool,
            isFullScreen: (Item) -> Bool
        ) -> [Window] {
            zip(state.windows, titles).enumerated().map { index, window in
                Window(title: window.1.page, incognito: window.1.incognito, ending: window.1.ending,
                       isMinimised: isMinimised(window.0), isFullScreen: isFullScreen(window.0),
                       isCurrent: state.hasCurrent && index == 0)
            }
        }
    }

    public var onClick: ((Int) -> Void)?
    /// The pointer moved over the panel or left it. Gets the row under it, if any, and its place in the
    /// panel. Whether that selects the row is not decided here.
    public var onPointer: ((_ row: Int?, _ location: NSPoint) -> Void)?
    /// The list scrolled, so that another row can be under the pointer.
    public var onScroll: (() -> Void)?
    /// The gear was pressed. Gets the place for the top right corner of a menu, on the screen.
    public var onSettings: ((NSPoint) -> Void)?
    /// False as soon as the panel is dismissed, even if it is still on the screen because it fades out.
    public private(set) var isOpen = false

    private typealias Metrics = Design.Panel
    private let content = FlippedView()
    private let scroll = NSScrollView()
    private let highlight = HighlightView()
    private let appIcon = NSImageView()
    private let appName = NSTextField.label(size: Metrics.headerTextSize)
    private let gear = GearView()
    private var rows: [RowView] = []
    /// In the place of the rows when there is no window.
    private let message = NSTextField.label(L10n.text("No open windows"), size: Metrics.titleSize)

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

        appIcon.imageScaling = .scaleProportionallyUpOrDown
        appIcon.setAccessibilityElement(false)
        appName.lineBreakMode = .byTruncatingTail
        scroll.drawsBackground = false
        scroll.horizontalScrollElasticity = .none
        scroll.documentView = FlippedView()
        scroll.documentView?.addSubview(highlight)
        highlight.radius = Metrics.rowRadius
        gear.onPress = { [weak self] in
            guard let self else { return }
            let button = convertToScreen(gear.convert(gear.bounds, to: nil))
            onSettings?(NSPoint(x: frame.maxX - Metrics.padding, y: button.minY))
        }
        [appIcon, appName, gear, scroll].forEach(content.addSubview)

        // Reports the pointer only over this panel. Always active, because the panel is never key.
        content.addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited],
            owner: self))
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(listScrolled), name: NSView.boundsDidChangeNotification,
            object: scroll.contentView)
    }

    @objc private func listScrolled() { onScroll?() }

    public override func mouseEntered(with event: NSEvent) { reportPointer(event) }
    public override func mouseMoved(with event: NSEvent) { reportPointer(event) }
    public override func mouseExited(with event: NSEvent) { reportPointer(event) }

    private func reportPointer(_ event: NSEvent) {
        let location = event.locationInWindow
        // Rows can also be scrolled out of sight, under the header.
        let isOverList = scroll.bounds.contains(scroll.convert(location, from: nil))
        let row = isOverList
            ? rows.firstIndex { $0.bounds.contains($0.convert(location, from: nil)) } : nil
        onPointer?(row, location)
    }

    /// The pointer's place on the screen. The tests replace it.
    var mouseLocation: () -> NSPoint = { NSEvent.mouseLocation }
    /// Where the pointer is now, in the panel's coordinates, also when it is outside.
    public var pointerLocation: NSPoint { convertPoint(fromScreen: mouseLocation()) }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }

    /// Fills and positions the panel without showing it. Without windows, it says that there are none.
    public func prepare(
        windows: [Window], appName name: String, icon: NSImage?, selected: Int, on screen: NSRect
    ) {
        let listTop = Metrics.padding + Metrics.headerHeight + Metrics.headerGap
        let listHeight = Metrics.listHeight(
            rows: max(windows.count, 1),
            available: screen.height - 2 * Metrics.screenMargin - listTop - Metrics.padding)
        let size = NSSize(
            width: min(Metrics.width, screen.width - 2 * Metrics.screenMargin),
            height: listTop + listHeight + Metrics.padding)
        setFrame(
            NSRect(x: (screen.midX - size.width / 2).rounded(),
                   y: (screen.midY - size.height / 2).rounded(),
                   width: size.width, height: size.height),
            display: false)
        contentView = Self.background(around: content, radius: Metrics.radius)
        content.frame = NSRect(origin: .zero, size: size)

        appIcon.image = icon
        appName.stringValue = name
        layOutHeader(width: size.width)

        let rowSize = NSSize(width: size.width - 2 * Metrics.padding, height: Metrics.rowHeight)
        scroll.frame = NSRect(
            x: Metrics.padding, y: listTop, width: rowSize.width, height: listHeight)
        scroll.documentView?.frame = NSRect(
            x: 0, y: 0, width: rowSize.width, height: rowSize.height * CGFloat(max(windows.count, 1)))
        scroll.contentView.scroll(to: .zero)

        removeRows()
        rows = windows.enumerated().map { index, window in
            let view = RowView(window)
            view.onPress = { [weak self] in self?.onClick?(index) }
            view.frame = NSRect(
                origin: NSPoint(x: 0, y: rowSize.height * CGFloat(index)), size: rowSize)
            scroll.documentView?.addSubview(view)
            return view
        }
        if windows.isEmpty {
            scroll.documentView?.addSubview(message)
            message.placeVertically(
                in: NSRect(origin: .zero, size: rowSize), x: Metrics.rowInset,
                width: rowSize.width - 2 * Metrics.rowInset)
        }
        highlight.isHidden = windows.isEmpty
        // Increase Contrast may have changed since the panel was last open.
        highlight.needsDisplay = true
        select(selected, animated: false)
    }

    private func layOutHeader(width: CGFloat) {
        let header = NSRect(
            x: Metrics.padding + Metrics.rowInset, y: Metrics.padding,
            width: width - 2 * (Metrics.padding + Metrics.rowInset), height: Metrics.headerHeight)
        appIcon.frame = NSRect(
            x: header.minX, y: header.midY - Metrics.iconSize / 2,
            width: Metrics.iconSize, height: Metrics.iconSize)
        // The gear is centred in the column of the icons below it.
        let column = header.maxX - Design.Icon.columnWidth
        let target = Metrics.settingsTarget
        gear.frame = NSRect(
            x: column + (Design.Icon.columnWidth - target) / 2, y: header.midY - target / 2,
            width: target, height: target)
        let nameX = appIcon.frame.maxX + Metrics.iconGap
        appName.placeVertically(in: header, x: nameX, width: column - Metrics.textGap - nameX)
    }

    /// Adds the place of its folder to a row that is already shown. Neither the row nor the start of its title moves.
    public func showFolder(_ place: String, at index: Int) {
        guard rows.indices.contains(index) else { return }
        rows[index].showFolder(place)
    }

    public func select(_ index: Int, animated: Bool = true) {
        guard rows.indices.contains(index) else { return }
        for (position, row) in rows.enumerated() { row.isSelected = position == index }
        let row = rows[index]
        row.scrollToVisible(row.bounds)

        let target = row.frame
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

    /// Closes an open panel and forgets what it showed, after a fade that the caller does not wait for. Without the
    /// fade, the panel is off the screen when this returns. Does nothing if the panel is already fading out.
    public func dismiss(animated: Bool = true) {
        guard isOpen else { return }
        isOpen = false
        guard animated else { return clear() }
        fade(to: 0, duration: Design.Motion.fadeOut) { [weak self] in
            // A new switch may have opened the panel again in the meantime.
            guard let self, !isOpen else { return }
            clear()
        }
    }

    private func clear() {
        orderOut(nil)
        removeRows()
        appIcon.image = nil
        appName.stringValue = ""
    }

    private func fade(to alpha: CGFloat, duration: TimeInterval, then: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Design.Motion.duration(duration)
            animator().alphaValue = alpha
        }, completionHandler: then)
    }

    private func removeRows() {
        rows.forEach { $0.removeFromSuperview() }
        rows = []
        message.removeFromSuperview()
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

/// Lays out from the top, as a list reads.
private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// The rounded shape behind the selected row. It slides between rows.
private final class HighlightView: NSView {
    var radius: CGFloat = 0 { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        Design.Panel.selectionColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        guard Design.increasesContrast else { return }
        NSColor.labelColor.setStroke()
        let edge = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: radius - 1, yRadius: radius - 1)
        edge.lineWidth = 2
        edge.stroke()
    }
}

/// A part of the panel that can be pressed, with the mouse or VoiceOver.
private class PressableView: NSView {
    var onPress: () -> Void = {}

    init(label: String) {
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(label)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // The panel is never key, so the first click must already count.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) { onPress() }

    override func accessibilityPerformPress() -> Bool {
        onPress()
        return true
    }
}

/// Opens the settings menu.
private final class GearView: PressableView {
    private let icon = NSImageView.settingsGear()

    init() {
        super.init(label: L10n.text("Settings"))
        icon.setAccessibilityElement(false)
        icon.autoresizingMask = [.width, .height]
        addSubview(icon)
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}

/// One window: its title and, when it is the current one, in full screen or minimised, an icon that says
/// so. The title of the current one is also bold. A private browser window has an icon before its title, and
/// a Finder window can have the place of its folder after it.
private final class RowView: PressableView {
    private typealias Metrics = Design.Panel
    private let title: NSTextField
    private let ending: NSTextField?
    private var folder: NSTextField?
    private let incognito: NSImageView?
    private let mark: NSImageView?
    private var item: SwitcherPanel.Window

    var isSelected = false {
        // Only the highlight behind the row shows the selection. A change of weight would shift the text,
        // so the weight depends on the window alone.
        didSet { setAccessibilitySelected(isSelected) }
    }

    init(_ item: SwitcherPanel.Window) {
        self.item = item
        mark = item.mark()
        incognito = item.incognito.isEmpty ? nil : .incognito()
        let weight: NSFont.Weight = item.isCurrent ? .semibold : .regular
        title = .label(item.title, size: Metrics.titleSize, weight: weight)
        // Without its space, because labels already leave about as much around their text.
        ending = item.ending.isEmpty ? nil : .label(
            item.ending.trimmingCharacters(in: .whitespaces), size: Metrics.titleSize, weight: weight)
        super.init(label: item.spokenTitle)

        // The page or document comes first and is read from its start. The app's name, which used to be at the
        // end, is already gone.
        for label in [title, ending] {
            label?.lineBreakMode = .byTruncatingTail
            label?.usesSingleLineMode = true
        }
        for view in [title, ending, incognito, mark].compactMap({ $0 }) {
            // The row already speaks all of them, so VoiceOver skips them.
            view.setAccessibilityElement(false)
            addSubview(view)
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func showFolder(_ place: String) {
        folder?.removeFromSuperview()
        let label = NSTextField.label(place, size: Metrics.folderSize)
        label.textColor = Metrics.folderColor()
        // The end of a path tells folders apart.
        label.lineBreakMode = .byTruncatingHead
        label.usesSingleLineMode = true
        label.setAccessibilityElement(false)
        addSubview(label)
        folder = label
        item.folder = place
        setAccessibilityLabel(item.spokenTitle)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        var end = bounds.maxX - Metrics.rowInset
        if let mark {
            let width = Design.Icon.columnWidth
            mark.frame = NSRect(x: end - width, y: 0, width: width, height: bounds.height)
            end -= width + Metrics.textGap
        }
        var start = Metrics.rowInset
        if let incognito {
            let size = Metrics.incognitoSize
            incognito.frame = NSRect(x: start, y: bounds.midY - size / 2, width: size, height: size)
            start += size + Metrics.incognitoGap
        }
        var titleWidth = end - start
        if let ending {
            // Only an ending that is longer than the row is cut.
            let width = min(ending.fittingSize.width.rounded(.up), titleWidth)
            titleWidth = min(title.fittingSize.width.rounded(.up), titleWidth - width)
            ending.placeVertically(in: bounds, x: start + titleWidth, width: width)
        }
        title.placeVertically(in: bounds, x: start, width: titleWidth)
        if let folder { place(folder, before: end) }
    }

    /// Gives the place of a folder what the title and its ending leave, on their line although its letters are
    /// smaller. Hides it if that is too little, and then the title keeps the whole width.
    private func place(_ folder: NSTextField, before end: CGFloat) {
        let titleWidth = title.fittingSize.width.rounded(.up)
        let x = title.frame.minX + titleWidth + (ending?.fittingSize.width.rounded(.up) ?? 0) + Metrics.folderGap
        let width = folder.fittingSize.width.rounded(.up)
        folder.isHidden = end - x < min(width, Metrics.folderMinimumWidth)
        guard !folder.isHidden else { return }
        title.frame.size.width = titleWidth
        folder.placeVertically(in: bounds, x: x, width: min(width, end - x))
        folder.frame.origin.y += (title.frame.maxY - title.firstBaselineOffsetFromTop)
            - (folder.frame.maxY - folder.firstBaselineOffsetFromTop)
    }
}

extension NSImageView {
    /// Grey, because it matters less than the windows.
    static func settingsGear() -> NSImageView {
        symbol("gearshape", size: Design.Icon.settingsSize, color: .secondaryLabelColor)
    }

    static func incognito() -> NSImageView {
        let view = NSImageView(image: Glyph.incognitoImage(side: Design.Panel.incognitoSize))
        view.contentTintColor = .labelColor
        return view
    }

    /// An SF Symbol, drawn in the centre of the view.
    static func symbol(_ name: String, size: CGFloat, color: NSColor) -> NSImageView {
        let view = NSImageView()
        view.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        view.symbolConfiguration = .init(pointSize: size, weight: .regular)
        view.contentTintColor = color
        view.imageScaling = .scaleNone
        return view
    }
}

private extension NSTextField {
    /// Centres one line of text in the height of `area`.
    func placeVertically(in area: NSRect, x: CGFloat, width: CGFloat) {
        let height = fittingSize.height
        frame = NSRect(
            x: x, y: (area.midY - height / 2).rounded(), width: width, height: height)
    }
}
