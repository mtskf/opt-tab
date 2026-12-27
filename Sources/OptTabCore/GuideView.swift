import AppKit

/// One card for every page. Only its content changes, so nothing moves between the slides, and the
/// buttons keep the keyboard focus.
final class GuideView: NSView {
    private typealias Metrics = Design.Guide
    /// For the check that these stay in place.
    static let headlineID = NSUserInterfaceItemIdentifier("headline")
    static let messageID = NSUserInterfaceItemIdentifier("message")
    static let mainButtonID = NSUserInterfaceItemIdentifier("mainButton")
    private let onPress: (GuideFlow.Button) -> Void
    /// What fades in with a new page.
    private let content = NSView()
    private var picture: NSView?
    private let headline = NSTextField.label(size: Metrics.headlineSize, weight: .semibold)
    private let message = NSTextField.label(size: Metrics.bodySize, secondary: true)
    private let status = StatusView()
    private let mainButton = GuideButton()
    private let leadingButton = GuideButton()
    private let trailingButton = GuideButton()
    private let dots = PageDots()
    private lazy var headlineCenter = headline.centerYAnchor.constraint(equalTo: topAnchor)
    private lazy var messageTop = message.topAnchor.constraint(equalTo: topAnchor)
    /// What VoiceOver says when the page changes.
    private(set) var announcement = ""

    init(onPress: @escaping (GuideFlow.Button) -> Void) {
        self.onPress = onPress
        headline.identifier = Self.headlineID
        message.identifier = Self.messageID
        mainButton.identifier = Self.mainButtonID
        super.init(frame: NSRect(x: 0, y: 0, width: Metrics.width, height: Metrics.height))

        headline.alignment = .center
        // Only the name of an app can be too long. The message repeats it.
        headline.lineBreakMode = .byTruncatingMiddle
        message.lineBreakMode = .byWordWrapping
        message.maximumNumberOfLines = 0
        message.preferredMaxLayoutWidth = Metrics.textWidth

        mainButton.isProminent = true
        mainButton.keyEquivalent = "\r"
        for button in [mainButton, leadingButton, trailingButton] {
            button.isBordered = false
            button.font = .systemFont(
                ofSize: Metrics.bodySize, weight: button.isProminent ? .medium : .regular)
            button.contentTintColor = button.isProminent
                ? .alternateSelectedControlTextColor : .labelColor
            button.target = self
            button.action = #selector(pressed)
        }
        // AppKit skips the hidden ones.
        nextKeyView = mainButton
        mainButton.nextKeyView = leadingButton
        leadingButton.nextKeyView = trailingButton
        trailingButton.nextKeyView = mainButton

        for view in [headline, message, status] { content.addFlexible(view) }
        for view in [content, mainButton, leadingButton, dots, trailingButton] { addFlexible(view) }
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: Metrics.width),
            heightAnchor.constraint(equalToConstant: Metrics.height),
            content.topAnchor.constraint(equalTo: topAnchor),
            content.bottomAnchor.constraint(equalTo: bottomAnchor),
            content.leadingAnchor.constraint(equalTo: leadingAnchor),
            content.trailingAnchor.constraint(equalTo: trailingAnchor),
            headlineCenter, messageTop,
            headline.centerXAnchor.constraint(equalTo: centerXAnchor),
            headline.widthAnchor.constraint(lessThanOrEqualToConstant: Metrics.textWidth),
            message.centerXAnchor.constraint(equalTo: centerXAnchor),
            message.widthAnchor.constraint(equalToConstant: Metrics.textWidth),
            status.centerXAnchor.constraint(equalTo: centerXAnchor),
            status.centerYAnchor.constraint(equalTo: topAnchor, constant: Metrics.statusCenter),
            mainButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            mainButton.centerYAnchor.constraint(equalTo: topAnchor, constant: Metrics.buttonCenter),
            mainButton.widthAnchor.constraint(equalToConstant: Metrics.buttonWidth),
            mainButton.heightAnchor.constraint(equalToConstant: Metrics.buttonHeight),
            dots.centerXAnchor.constraint(equalTo: centerXAnchor),
            dots.centerYAnchor.constraint(equalTo: topAnchor, constant: Metrics.footerCenter),
            leadingButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metrics.footerMargin),
            trailingButton.trailingAnchor.constraint(
                equalTo: trailingAnchor, constant: -Metrics.footerMargin),
        ])
        for button in [leadingButton, trailingButton] {
            NSLayoutConstraint.activate([
                button.centerYAnchor.constraint(equalTo: topAnchor, constant: Metrics.footerCenter),
                button.heightAnchor.constraint(equalToConstant: Metrics.footerButtonHeight),
            ])
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ flow: GuideFlow, isPerApp: Bool, animated: Bool = false) {
        let text = GuideText(flow: flow, isPerApp: isPerApp)
        headline.stringValue = text.headline
        message.attributedStringValue = Self.paragraph(text.message)
        // VoiceOver would stop at an empty text.
        message.isHidden = text.message.isEmpty
        status.show(text.status)
        // A page that stands alone has other text lengths, and nothing to line up with.
        let (pictureCenter, textCenter) = switch flow.page {
        case .welcome, .choose, .permission: (Metrics.pictureCenter, Metrics.headlineCenter)
        case .problem: (Metrics.problemPictureCenter, Metrics.problemHeadlineCenter)
        case .ready: (Metrics.readyPictureCenter, Metrics.readyHeadlineCenter)
        }
        headlineCenter.constant = textCenter
        messageTop.constant = headlineCenter.constant + Metrics.messageGap

        picture?.removeFromSuperview()
        let picture = Self.picture(for: flow.page, isPerApp: isPerApp)
        content.addFlexible(picture)
        NSLayoutConstraint.activate([
            picture.centerXAnchor.constraint(equalTo: centerXAnchor),
            picture.centerYAnchor.constraint(equalTo: topAnchor, constant: pictureCenter),
        ])
        self.picture = picture

        let focused = window?.firstResponder as? GuideButton
        let oldRole = focused?.role
        mainButton.show(flow.mainButton)
        leadingButton.show(flow.leadingButton)
        trailingButton.show(flow.trailingButton)
        // Space must not quit OptTab by surprise. That could happen when Back disappears on the first
        // slide, as AppKit then moves on to the next button, and when Close turns into Quit OptTab.
        if let focused, focused.isHidden || (focused.role == .quit && oldRole != .quit) {
            window?.makeFirstResponder(mainButton.isHidden ? nil : mainButton)
        }

        let slide = flow.slides.firstIndex(of: flow.page)
        dots.show(count: flow.slides.count, current: slide)
        announcement = [dots.accessibilityLabel(), text.headline, text.message]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")

        guard animated else { return }
        let duration = Design.Motion.duration(Design.Motion.guide)
        content.alphaValue = duration == 0 ? 1 : 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            content.animator().alphaValue = 1
        }
    }

    @objc private func pressed(_ sender: GuideButton) {
        if let role = sender.role { onPress(role) }
    }

    private static func paragraph(_ string: String) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byWordWrapping
        // The same for every language, because their fonts differ in height.
        style.minimumLineHeight = Metrics.lineHeight
        style.maximumLineHeight = Metrics.lineHeight
        return NSAttributedString(string: string, attributes: [
            .font: NSFont.systemFont(ofSize: Metrics.bodySize),
            .foregroundColor: NSColor.labelColor, .paragraphStyle: style,
        ])
    }

    private static func picture(for page: GuideFlow.Page, isPerApp: Bool) -> NSView {
        switch page {
        case .welcome: GuidePicture.welcome()
        case .choose: GuidePicture.panel()
        case .permission: GuidePicture.settings(isPerApp: isPerApp)
        case .problem: GuidePicture.keys()
        case .ready: GuidePicture.checkmark()
        }
    }

    // MARK: The card

    override func draw(_ dirtyRect: NSRect) {
        let card = NSBezierPath(
            roundedRect: bounds, xRadius: Metrics.radius, yRadius: Metrics.radius)
        NSColor.windowBackgroundColor.setFill()
        card.fill()
        guard Design.increasesContrast else { return }
        NSColor.labelColor.setStroke()
        let edge = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
            xRadius: Metrics.radius - 0.5, yRadius: Metrics.radius - 0.5)
        edge.stroke()
    }

    /// Everything but the buttons moves the window, which has no title bar to hold.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let view = super.hitTest(point) else { return nil }
        return view is GuideButton ? view : self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

/// The words of a page.
private struct GuideText {
    let headline: String
    /// Empty if the headline says it all.
    let message: String
    var status: (symbol: String?, text: String)?

    init(flow: GuideFlow, isPerApp: Bool) {
        // Text only: a circle beside it looks like a checkbox.
        let waiting: (String?, String) = (nil, L10n.text("Waiting for permission"))
        switch flow.page {
        case .welcome:
            headline = L10n.text("Hold Option and press Tab")
            message = L10n.text("Like ⌘Tab, but for windows in the current app.")
        case .choose:
            headline = L10n.text("Choose by title")
            message = L10n.text("With Option held, each Tab press moves the selection.\nRelease Option to switch.")
        case .permission:
            headline = L10n.text("Allow OptTab to switch windows")
            message = L10n.text(isPerApp
                ? "OptTab needs permission to list and switch windows."
                : "OptTab needs permission to list and switch windows.\nOn but not working? Remove and re-add OptTab in the list.")
            status = waiting
        case .ready:
            headline = L10n.text("OptTab is ready")
            message = ""
        case .problem:
            if case .refused(let name) = flow.state {
                headline = String(format: L10n.text("%@ refused access"), name)
                message = String(
                    format: L10n.text("macOS reports that OptTab is allowed, but %@ refused its request. Press Option + Tab in that app to try again. If it still fails, remove OptTab from the list in System Settings and add it again."),
                    name)
                status = ("exclamationmark.circle", L10n.text("Access was refused"))
            } else if case .needsAllApps(let name) = flow.state {
                headline = String(format: L10n.text("%@ is not allowed yet"), name)
                message = String(
                    format: L10n.text("%@ cannot be allowed on its own. To switch its windows, choose “Override System Protections” for OptTab in System Settings."),
                    name)
                status = waiting
            } else {
                var name = ""
                if case .needsApp(let app) = flow.state { name = app }
                headline = String(format: L10n.text("%@ is not allowed yet"), name)
                message = String(
                    format: L10n.text("To switch its windows, add %@ to OptTab's list in System Settings."),
                    name)
                status = waiting
            }
        }
    }
}

final class GuideButton: NSButton {
    private(set) var role: GuideFlow.Button?
    /// Filled with the accent colour. A system button loses its colour when its window does not have
    /// the keyboard, as the guide often does not.
    var isProminent = false

    private var shape: NSBezierPath {
        let radius = isProminent ? Design.Guide.buttonRadius : Design.Guide.footerButtonRadius
        return NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
    }

    override func draw(_ dirtyRect: NSRect) {
        if isProminent {
            let color = NSColor.selectedContentBackgroundColor
            (isHighlighted ? color.withSystemEffect(.pressed) : color).setFill()
            shape.fill()
        }
        super.draw(dirtyRect)
    }

    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { shape.fill() }

    /// Hidden without a role.
    func show(_ role: GuideFlow.Button?) {
        self.role = role
        isHidden = role == nil
        switch role {
        case .next: title = L10n.text("Next")
        case .back: title = L10n.text("Back")
        case .openSettings: title = L10n.text("Open System Settings")
        case .close: title = L10n.text("Close")
        case .quit: title = L10n.text("Quit OptTab")
        case nil: title = ""
        }
    }

    /// Reached with Tab even when Keyboard Navigation is off in System Settings, because the guide
    /// has no title bar and no menu to fall back on.
    override var canBecomeKeyView: Bool { !isHiddenOrHasHiddenAncestor && window != nil }

    /// The guide may not have the keyboard when it is clicked.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class StatusView: NSStackView {
    private let icon = NSImageView()
    private let label = NSTextField.label(size: Design.Guide.bodySize, weight: .medium)

    init() {
        super.init(frame: .zero)
        icon.contentTintColor = .labelColor
        icon.setAccessibilityElement(false)
        setViews([icon, label], in: .center)
        spacing = Design.Guide.statusGap
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ status: (symbol: String?, text: String)?) {
        isHidden = status == nil
        guard let status else { return }
        icon.image = status.symbol.flatMap {
            NSImage(systemSymbolName: $0, accessibilityDescription: nil)
        }
        icon.isHidden = icon.image == nil
        label.stringValue = status.text
    }
}

private final class PageDots: NSView {
    private typealias Metrics = Design.Guide
    private var count = 0
    private var current = 0

    func show(count: Int, current: Int?) {
        self.count = count
        self.current = current ?? 0
        isHidden = count == 0
        setAccessibilityElement(count > 0)
        setAccessibilityRole(.image)
        setAccessibilityLabel(count == 0 ? nil : String(
            format: L10n.text("Page %1$d of %2$d"), self.current + 1, count))
        invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: CGFloat(max(count - 1, 0)) * Metrics.dotSpacing + Metrics.dotSize,
               height: Metrics.dotSize)
    }

    override func draw(_ dirtyRect: NSRect) {
        for index in 0..<count {
            let other: NSColor = Design.increasesContrast ? .secondaryLabelColor : .tertiaryLabelColor
            (index == current ? NSColor.labelColor : other).setFill()
            NSBezierPath(ovalIn: NSRect(
                x: CGFloat(index) * Metrics.dotSpacing, y: 0,
                width: Metrics.dotSize, height: Metrics.dotSize)).fill()
        }
    }
}

extension NSView {
    /// Adds a view that is placed with constraints.
    func addFlexible(_ view: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(view)
    }
}
