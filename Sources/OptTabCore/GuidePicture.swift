import AppKit

/// The pictures of the guide. They are drawn, not screenshots, so that they follow the language,
/// light and dark mode, and the macOS version. VoiceOver gets each one as a single image.
final class GuidePicture: NSView {
    private typealias Metrics = Design.Guide
    private typealias Sample = Design.GuideSample
    private typealias Settings = Design.GuideSettings

    /// Fits its size to `view`.
    private init(_ view: NSView, label: String) {
        super.init(frame: .zero)
        addFlexible(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: topAnchor),
            view.bottomAnchor.constraint(equalTo: bottomAnchor),
            view.leadingAnchor.constraint(equalTo: leadingAnchor),
            view.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(label)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func accessibilityChildren() -> [Any]? { [] }

    // MARK: Pages

    static func welcome() -> NSView {
        let title = L10n.text("Welcome to OptTab")
        // The icon has a margin inside its image, which the spacing leaves out.
        let heading = row([
            appIcon(body: Metrics.welcomeIconSize),
            NSTextField.label(title, size: Metrics.welcomeSize, weight: .semibold),
        ], spacing: Metrics.welcomeIconGap)
        let stack = NSStackView(views: [heading, keycaps()])
        stack.orientation = .vertical
        stack.spacing = Metrics.welcomeGap
        return GuidePicture(stack, label: "\(title)\n\(keysLabel)")
    }

    static func keys() -> NSView { GuidePicture(keycaps(), label: keysLabel) }

    /// A small switcher panel with made-up titles.
    static func panel() -> NSView {
        let app = "Finder"
        let windows = [
            SwitcherPanel.Window(title: L10n.text("Documents"), isMinimised: false, isCurrent: true),
            .init(title: L10n.text("Downloads"), isMinimised: false, isCurrent: false),
            .init(title: L10n.text("Pictures"), isMinimised: true, isCurrent: false),
        ]
        let icon = NSImageView(
            image: NSWorkspace.shared.icon(forFile: "/System/Library/CoreServices/Finder.app"))
        icon.fix(width: Sample.iconSize, height: Sample.iconSize)
        let header = row([
            icon, NSTextField.label(app, size: Sample.headerTextSize), flexibleGap(),
            NSImageView.settingsGear().fix(width: Design.Icon.columnWidth),
        ], spacing: Sample.iconGap)
        header.edgeInsets.left = Sample.rowInset
        header.edgeInsets.right = Sample.rowInset
        header.fix(width: Sample.rowWidth, height: Sample.headerHeight)

        let rows = windows.enumerated().map { index, window in
            sampleRow(window, isSelected: index == 1)
        }
        let stack = NSStackView(views: [header] + rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.edgeInsets = .all(Sample.padding)
        let panel = BoxView(stack, radius: Sample.radius, fill: .quaternarySystemFill)
        panel.isRaised = true
        return GuidePicture(
            panel, label: ([app] + windows.map(\.spokenTitle)).joined(separator: "\n"))
    }

    /// The steps in the settings pane. The names are those of macOS.
    static func settings(isPerApp: Bool) -> NSView {
        let lights = row([NSColor.systemRed, .systemYellow, .systemGreen].map {
            BoxView(NSView(), radius: Settings.lightSize / 2, fill: $0)
                .fix(width: Settings.lightSize, height: Settings.lightSize)
        }, spacing: Settings.lightGap)
        let pane = L10n.text(isPerApp ? "System & App Protection Override" : "Privacy & Security")
        let title = row([
            lights, NSTextField.label(pane, size: Settings.titleSize, weight: .medium),
        ], spacing: Settings.padding)

        func words(_ key: String) -> NSTextField { .label(L10n.text(key), size: Settings.textSize) }
        func key(_ view: NSView, isStrong: Bool = false) -> NSView {
            let padded = row([view], spacing: 0)
            padded.edgeInsets = NSEdgeInsets(
                top: 0, left: Settings.keyPadding, bottom: 0, right: Settings.keyPadding)
            let box = BoxView(padded, radius: Settings.keyRadius, fill: .quaternarySystemFill)
            box.edge = isStrong ? (.controlAccentColor, Settings.strongEdgeWidth)
                : (.tertiaryLabelColor, Settings.edgeWidth)
            return box.fix(height: Settings.keyHeight)
        }
        func app(_ others: [NSView]) -> NSStackView {
            row([appIcon(body: Settings.appIconSize), words("OptTab")] + others, spacing: Settings.keyGap)
        }

        let steps: [[NSView]]
        if isPerApp {
            let recent = words("Recently Requested")
            recent.alphaValue = Design.secondaryAlpha
            let name = NSTextField.label(
                L10n.text("Override System Protections"), size: Settings.textSize, weight: .medium)
            // “+” stands in the sentence of its own language: before the verb in Japanese.
            steps = [
                sentence("Press %@", around: key(NSTextField.label("+", size: Settings.plusSize, weight: .medium))),
                [key(row([recent, app([])], spacing: Settings.keyGap))],
                [key(name), words("all apps")],
                [confirmation()],
            ]
        } else {
            let toggle = SwitchView()
                .fix(width: Settings.switchSize.width, height: Settings.switchSize.height)
            steps = [
                sentence("Choose %@", around: key(words("Accessibility"))),
                sentence("Turn on %@", around: key(app([toggle]), isStrong: true)),
            ]
        }
        let rows = steps.enumerated().map { index, step in
            row([numberBadge(index + 1)] + step, spacing: Settings.partGap).fix(height: Settings.keyHeight)
        }
        let stack = NSStackView(views: [title] + rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = Settings.rowGap
        stack.edgeInsets = .all(Settings.padding)
        let box = BoxView(stack, radius: Settings.radius, fill: .quaternarySystemFill)
        box.edge = (.tertiaryLabelColor, Settings.edgeWidth)
        box.fix(width: Metrics.textWidth)
        let spoken = rows.map { texts(in: $0).joined(separator: " ") }
        return GuidePicture(
            box, label: ([pane] + spoken).joined(separator: "\n"))
    }

    static func checkmark() -> NSView {
        let mark = CheckmarkView().fix(width: Metrics.checkmarkSize, height: Metrics.checkmarkSize)
        // The headline says the same.
        let picture = GuidePicture(mark, label: "")
        picture.setAccessibilityElement(false)
        return picture
    }

    // MARK: Parts

    private static var keysLabel: String { L10n.text("Option key and Tab key") }

    private static func keycaps() -> NSView {
        row([
            KeycapView(symbol: "⌥", name: "option", width: Metrics.optionKeyWidth),
            KeycapView(symbol: "⇥", name: "tab", width: Metrics.tabKeyWidth),
        ], spacing: Metrics.keySpacing)
    }

    private static func row(_ views: [NSView], spacing: CGFloat) -> NSStackView {
        let row = NSStackView(views: views)
        row.spacing = spacing
        return row
    }

    private static func flexibleGap() -> NSView {
        let gap = NSView()
        gap.setContentHuggingPriority(.init(1), for: .horizontal)
        return gap
    }

    private static func sentence(_ key: String, around view: NSView) -> [NSView] {
        let parts = L10n.text(key).components(separatedBy: "%@")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        func words(_ text: String?) -> [NSView] {
            guard let text, !text.isEmpty else { return [] }
            return [NSTextField.label(text, size: Settings.textSize)]
        }
        return words(parts.first) + [view] + words(parts.dropFirst().first)
    }

    /// The last step, with the name of the button in bold, which macOS translates in some languages.
    private static func confirmation() -> NSView {
        let label = NSTextField.label(
            L10n.text("Review each action and click OK, then allow."), size: Settings.textSize)
        let text = NSMutableAttributedString(attributedString: label.attributedStringValue)
        text.addAttribute(
            .font, value: NSFont.systemFont(ofSize: Settings.textSize, weight: .bold),
            range: (text.string as NSString).range(of: L10n.text("OK")))
        label.attributedStringValue = text
        return label
    }

    private static func appIcon(body: CGFloat) -> NSView {
        let side = body * Glyph.appIconGrid / Glyph.appIconBody
        return NSImageView(image: Glyph.appIcon(side: side)).fix(width: side, height: side)
    }

    private static func sampleRow(_ window: SwitcherPanel.Window, isSelected: Bool) -> NSView {
        let title = NSTextField.label(
            window.title, size: Metrics.bodySize, weight: window.isCurrent ? .semibold : .regular)
        var views = [title, flexibleGap()]
        if let mark = window.mark() { views.append(mark.fix(width: Design.Icon.columnWidth)) }
        let content = row(views, spacing: 0)
        content.edgeInsets = NSEdgeInsets(
            top: 0, left: Sample.rowInset, bottom: 0, right: Sample.rowInset)
        return BoxView(
            content, radius: Sample.rowRadius, fill: isSelected ? Design.Panel.selectionColor : .clear
        ).fix(width: Sample.rowWidth, height: Sample.rowHeight)
    }

    private static func numberBadge(_ number: Int) -> NSView {
        let label = NSTextField.label("\(number)", size: Settings.textSize, weight: .bold)
        label.textColor = .alternateSelectedControlTextColor
        label.alignment = .center
        return BoxView(
            label, radius: Settings.badgeSize / 2, fill: .selectedContentBackgroundColor,
            centersVertically: true
        ).fix(width: Settings.badgeSize, height: Settings.badgeSize)
    }

    /// In reading order.
    private static func texts(in view: NSView) -> [String] {
        if let field = view as? NSTextField { return [field.stringValue] }
        return view.subviews.flatMap(texts(in:))
    }
}

/// A rounded shape around a view.
private final class BoxView: NSView {
    private let radius: CGFloat
    private let fill: NSColor
    var edge: (color: NSColor, width: CGFloat)?
    /// Opaque, with a shadow, like a window.
    var isRaised = false

    init(_ content: NSView, radius: CGFloat, fill: NSColor, centersVertically: Bool = false) {
        self.radius = radius
        self.fill = fill
        super.init(frame: .zero)
        addFlexible(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor),
            content.trailingAnchor.constraint(equalTo: trailingAnchor),
        ] + (centersVertically ? [content.centerYAnchor.constraint(equalTo: centerYAnchor)] : [
            content.topAnchor.constraint(equalTo: topAnchor),
            content.bottomAnchor.constraint(equalTo: bottomAnchor),
        ]))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// The shadow lies outside.
    override var clipsToBounds: Bool { get { false } set {} }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
        if isRaised {
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor(white: 0, alpha: Design.GuideSample.shadowAlpha)
            shadow.shadowBlurRadius = Design.GuideSample.shadowRadius
            shadow.shadowOffset = NSSize(width: 0, height: -Design.GuideSample.shadowDrop)
            shadow.set()
            NSColor.windowBackgroundColor.setFill()
            shape.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        fill.setFill()
        shape.fill()

        let contrast = Design.increasesContrast
        guard let edge = edge ?? (isRaised && contrast ? (.labelColor, Design.GuideSettings.edgeWidth) : nil) else { return }
        let isPlain = edge.color == .tertiaryLabelColor
        (contrast && isPlain ? NSColor.labelColor : edge.color).setStroke()
        let inset = edge.width / 2
        let line = NSBezierPath(
            roundedRect: bounds.insetBy(dx: inset, dy: inset),
            xRadius: radius - inset, yRadius: radius - inset)
        line.lineWidth = edge.width
        line.stroke()
    }
}

/// A key as on a Mac keyboard: symbol at the top right, name at the bottom left.
private final class KeycapView: NSView {
    private typealias Metrics = Design.Guide

    init(symbol: String, name: String, width: CGFloat) {
        super.init(frame: .zero)
        let symbol = NSTextField.label(symbol, size: Metrics.keySymbolSize, weight: .light)
        let name = NSTextField.label(name, size: Metrics.bodySize)
        for view in [symbol, name] { addFlexible(view) }
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: width),
            heightAnchor.constraint(equalToConstant: Metrics.keyHeight),
            symbol.topAnchor.constraint(equalTo: topAnchor, constant: Metrics.keySymbolInset.height),
            symbol.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metrics.keySymbolInset.width),
            name.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Metrics.keyNameInset.height),
            name.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metrics.keyNameInset.width),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ dirtyRect: NSRect) {
        let key = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
            xRadius: Metrics.keyRadius, yRadius: Metrics.keyRadius)
        NSColor.quaternarySystemFill.setFill()
        key.fill()
        (Design.increasesContrast ? NSColor.labelColor : .tertiaryLabelColor).setStroke()
        key.stroke()
    }
}

/// A switch that is on. A real one would look like something to click.
private final class SwitchView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.height / 2
        let inset = Design.GuideSettings.switchInset
        NSColor.controlAccentColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        NSColor.white.setFill()
        NSBezierPath(ovalIn: NSRect(
            x: bounds.maxX - bounds.height, y: 0, width: bounds.height, height: bounds.height
        ).insetBy(dx: inset, dy: inset)).fill()
    }
}

private final class CheckmarkView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.selectedContentBackgroundColor.setFill()
        NSBezierPath(ovalIn: bounds).fill()
        let unit = bounds.width / 84
        let mark = NSBezierPath()
        mark.move(to: NSPoint(x: 26 * unit, y: 39 * unit))
        mark.line(to: NSPoint(x: 38 * unit, y: 26 * unit))
        mark.line(to: NSPoint(x: 58 * unit, y: 57 * unit))
        mark.lineWidth = 6.5 * unit
        mark.lineCapStyle = .round
        mark.lineJoinStyle = .round
        NSColor.alternateSelectedControlTextColor.setStroke()
        mark.stroke()
    }
}

private extension NSView {
    @discardableResult
    func fix(width: CGFloat? = nil, height: CGFloat? = nil) -> Self {
        translatesAutoresizingMaskIntoConstraints = false
        if let width { widthAnchor.constraint(equalToConstant: width).isActive = true }
        if let height { heightAnchor.constraint(equalToConstant: height).isActive = true }
        return self
    }
}

private extension NSEdgeInsets {
    static func all(_ inset: CGFloat) -> NSEdgeInsets {
        NSEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
    }
}
