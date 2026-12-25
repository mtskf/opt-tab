import AppKit

/// Explains the permission, and notices when it is granted. It never activates this app, so
/// Option+Tab keeps working on the app behind it.
@MainActor
public final class PermissionGuide: NSObject, NSWindowDelegate {
    private let openSettings: () -> Void
    private let onChange: () -> Void
    private var window: NSPanel?
    private var timer: Timer?
    private var isGranted = false

    /// `onChange` runs when the permission is granted while the guide is open.
    public init(openSettings: @escaping () -> Void, onChange: @escaping () -> Void) {
        self.openSettings = openSettings
        self.onChange = onChange
    }

    /// Opens the guide, or brings the open one to the front.
    public func show(takingFocus: Bool) {
        if window == nil {
            isGranted = AXIsProcessTrusted()
            let window = Self.makeWindow()
            window.delegate = self
            window.contentView = makeView()
            window.setContentSize(window.contentView?.fittingSize ?? .zero)
            // Away from the centre, where macOS shows its questions.
            if let screen = NSScreen.main?.visibleFrame {
                window.setFrameTopLeftPoint(NSPoint(
                    x: screen.maxX - window.frame.width - Design.Guide.screenMargin,
                    y: screen.maxY - Design.Guide.screenMargin))
            }
            self.window = window
            updateLevel()
            startChecking()
        }
        if takingFocus {
            window?.makeKeyAndOrderFront(nil)
        } else {
            window?.orderFrontRegardless()
        }
    }

    /// Stays above System Settings while the permission is missing.
    private func updateLevel() {
        window?.level = isGranted ? .normal : .floating
    }

    public func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        window = nil
    }

    /// The window without its permission check, for the review images.
    public static func view(
        isGranted: Bool, isPerApp: Bool, openSettings: @escaping () -> Void,
        done: @escaping () -> Void
    ) -> NSView {
        GuideView(isGranted: isGranted, isPerApp: isPerApp, openSettings: openSettings, done: done)
    }

    private static func makeWindow() -> NSPanel {
        let window = NSPanel(
            contentRect: .zero,
            styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered, defer: true)
        window.title = "OptTab"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        return window
    }

    private func makeView() -> NSView {
        Self.view(
            isGranted: isGranted, isPerApp: SystemAccess.isPerApp, openSettings: openSettings
        ) { [weak self] in
            self?.window?.close()
        }
    }

    /// Only while the guide is open. macOS sends no public notification for this change.
    private func startChecking() {
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func check() {
        let granted = AXIsProcessTrusted()
        guard granted != isGranted, let window else { return }
        isGranted = granted
        updateLevel()
        onChange()

        let view = makeView()
        let size = view.fittingSize
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        view.alphaValue = 0
        window.contentView = view
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Design.Motion.duration(Design.Motion.guide)
            window.animator().setFrame(frame, display: true)
            view.animator().alphaValue = 1
        }
        let status = granted ? "Access is allowed" : "Waiting for permission"
        NSAccessibility.post(element: window, notification: .announcementRequested, userInfo: [
            .announcement: L10n.text(status),
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }
}

private final class GuideView: NSView {
    private typealias Metrics = Design.Guide
    private let openSettings: () -> Void
    private let done: () -> Void
    private static let textWidth = Metrics.width - 2 * Metrics.margin

    init(
        isGranted: Bool, isPerApp: Bool, openSettings: @escaping () -> Void,
        done: @escaping () -> Void
    ) {
        self.openSettings = openSettings
        self.done = done
        super.init(frame: .zero)

        let keys = NSStackView(views: [
            KeycapView(symbol: "⌥", name: "option", width: Metrics.optionKeyWidth),
            KeycapView(symbol: "⇥", name: "tab", width: Metrics.tabKeyWidth),
        ])
        keys.spacing = Metrics.keySpacing
        // Keep its own width, so that the column centres it instead of stretching it.
        keys.setHuggingPriority(.required, for: .horizontal)
        keys.setAccessibilityElement(true)
        keys.setAccessibilityRole(.image)
        keys.setAccessibilityLabel(L10n.text("Option key and Tab key"))

        let headline = Self.text(
            isGranted ? "OptTab is ready"
                : isPerApp ? "Welcome to OptTab" : "Allow OptTab to switch windows",
            size: Metrics.headlineSize, weight: .semibold)
        let message = Self.text(
            isGranted ? "Hold Option and press Tab to switch windows"
                : isPerApp
                ? "Press Option+Tab in any app. The first time, macOS asks whether OptTab may control that app."
                : "OptTab needs Accessibility access to list and switch the current app's windows.",
            size: Metrics.bodySize, secondary: true)
        let status = Self.status(isGranted: isGranted)
        // Before macOS 27.3 the user has to act in System Settings; since then macOS asks.
        let needsSettings = !isGranted && !isPerApp
        let button = NSButton(
            title: L10n.text(needsSettings ? "Open System Settings" : "Done"), target: self,
            action: needsSettings ? #selector(openSettingsPressed) : #selector(donePressed))
        button.controlSize = .large
        button.bezelColor = .controlAccentColor
        button.keyEquivalent = "\r"
        button.widthAnchor.constraint(equalToConstant: Metrics.buttonWidth).isActive = true

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 0
        func add(_ view: NSView, after gap: CGFloat) {
            if let last = stack.arrangedSubviews.last { stack.setCustomSpacing(gap, after: last) }
            stack.addArrangedSubview(view)
        }
        add(keys, after: 0)
        add(headline, after: 28)
        add(message, after: 8)
        if needsSettings { add(Self.steps(), after: 24) }
        add(status, after: 24)
        add(button, after: 16)
        if isPerApp {
            if isGranted {
                add(Self.text(
                    "In each new app, macOS asks for your permission first.",
                    size: Metrics.footnoteSize, secondary: true), after: 24)
            }
            add(settingsLink(), after: isGranted ? 8 : 24)
        }
        if needsSettings {
            add(Self.text(
                "Already on but not working, for example after a rebuild? Remove OptTab from the list and add it again.",
                size: Metrics.footnoteSize, secondary: true), after: 24)
        }
        if !isGranted {
            add(Self.text(
                "OptTab needs no Screen Recording or Input Monitoring permission and has no network code.",
                size: Metrics.footnoteSize, secondary: true), after: 8)
        }

        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: Metrics.width),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: Metrics.topMargin),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Metrics.bottomMargin),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metrics.margin),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metrics.margin),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
    }

    @objc private func openSettingsPressed() { openSettings() }
    @objc private func donePressed() { done() }

    private func settingsLink() -> NSButton {
        let title = L10n.text("No question, or access denied? Open System Settings")
        let link = NSButton(title: title, target: self, action: #selector(openSettingsPressed))
        link.isBordered = false
        link.attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: Metrics.footnoteSize),
            .foregroundColor: NSColor.labelColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ])
        link.alphaValue = Design.secondaryAlpha
        return link
    }

    private static func text(
        _ key: String, size: CGFloat, weight: NSFont.Weight = .regular, secondary: Bool = false,
        alignment: NSTextAlignment = .center, width: CGFloat = textWidth
    ) -> NSTextField {
        let field = NSTextField.label(L10n.text(key), size: size, weight: weight, secondary: secondary)
        field.alignment = alignment
        field.lineBreakMode = .byWordWrapping
        field.maximumNumberOfLines = 0
        field.preferredMaxLayoutWidth = width
        return field
    }

    private static func steps() -> NSView {
        let steps = [
            "Open System Settings.", "Turn on OptTab under Privacy & Security > Accessibility.",
            "Come back here.",
        ]
        let rows = steps.enumerated().map { index, step in
            let number = NSTextField.label("\(index + 1)", size: Metrics.bodySize, weight: .semibold)
            number.widthAnchor.constraint(equalToConstant: 12).isActive = true
            let row = NSStackView(views: [
                number,
                text(step, size: Metrics.bodySize, alignment: .left, width: textWidth - 24),
            ])
            row.alignment = .firstBaseline
            row.spacing = 12
            return row
        }
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        return stack
    }

    private static func status(isGranted: Bool) -> NSView {
        let symbol = NSImage(
            systemSymbolName: isGranted ? "checkmark.circle.fill" : "circle.dotted",
            accessibilityDescription: nil) ?? NSImage()
        let icon = NSImageView(image: symbol)
        icon.contentTintColor = .labelColor
        let label = NSTextField.label(
            L10n.text(isGranted ? "Access is allowed" : "Waiting for permission"),
            size: Metrics.bodySize, weight: .medium)
        let row = NSStackView(views: [icon, label])
        row.spacing = 6
        row.setHuggingPriority(.required, for: .horizontal)
        return row
    }
}

/// A key as on a Mac keyboard: symbol at the top right, name at the bottom left.
private final class KeycapView: NSView {
    private typealias Metrics = Design.Guide

    init(symbol: String, name: String, width: CGFloat) {
        super.init(frame: .zero)
        let symbol = NSTextField.label(symbol, size: 22, weight: .light)
        let name = NSTextField.label(name, size: 13)
        for view in [symbol, name] {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.setAccessibilityElement(false)
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: width),
            heightAnchor.constraint(equalToConstant: Metrics.keyHeight),
            symbol.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            symbol.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            name.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
            name.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 13),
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
