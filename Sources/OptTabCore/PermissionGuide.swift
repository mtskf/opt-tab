import AppKit

/// Explains the permission, and notices when it is granted. It never activates this app, so
/// Option+Tab keeps working on the app behind it.
@MainActor
public final class PermissionGuide: NSObject, NSWindowDelegate {
    private let openSettings: () -> Void
    private let onChange: () -> Void
    private var window: NSPanel?
    private var timer: Timer?
    private var state = GuideState.needsPermission
    /// The app in front, or the one the user tried to switch windows in.
    private var app: NSRunningApplication?
    private var refusals = Refusals()

    /// `onChange` runs when the permission changes while the guide is open.
    public init(openSettings: @escaping () -> Void, onChange: @escaping () -> Void) {
        self.openSettings = openSettings
        self.onChange = onChange
    }

    /// Opens the guide, or brings the open one to the front. `refused` means that the app refused a
    /// request although macOS reported access.
    public func show(for app: NSRunningApplication?, takingFocus: Bool, refused: Bool = false) {
        self.app = app
        if refused, let app { refusals.add(Self.id(of: app)) }
        if window == nil {
            state = currentState()
            let window = Self.makeWindow()
            window.delegate = self
            window.contentView = makeView()
            window.setContentSize(window.contentView?.fittingSize ?? .zero)
            // At the side, to leave room for System Settings.
            if let screen = NSScreen.main?.visibleFrame {
                window.setFrameTopLeftPoint(NSPoint(
                    x: screen.maxX - window.frame.width - Design.Guide.screenMargin,
                    y: screen.maxY - Design.Guide.screenMargin))
            }
            self.window = window
            updateLevel()
            startChecking()
        } else {
            check()
        }
        if takingFocus {
            window?.makeKeyAndOrderFront(nil)
        } else {
            window?.orderFrontRegardless()
        }
    }

    /// Call when an app answered a request, which ends an earlier refusal.
    public func appAnswered(_ app: NSRunningApplication) {
        guard refusals.contains(Self.id(of: app)) else { return }
        refusals.remove(Self.id(of: app))
        check()
    }

    private static func id(of app: NSRunningApplication) -> Refusals.App {
        .init(bundleID: app.bundleIdentifier, pid: app.processIdentifier)
    }

    private func currentState() -> GuideState {
        GuideState.current(hasAnyAccess: AXIsProcessTrusted(), app: app.map {
            let isAllowed = SystemAccess.isAllowed(bundleID: $0.bundleIdentifier)
            refusals.update(Self.id(of: $0), isAllowed: isAllowed)
            return .init(
                name: $0.localizedName ?? $0.bundleIdentifier ?? "?", isAllowed: isAllowed,
                hasBundleID: $0.bundleIdentifier != nil,
                hasRefused: refusals.contains(Self.id(of: $0)))
        })
    }

    /// Stays above System Settings until the guide has nothing left to fix.
    private func updateLevel() {
        window?.level = state == .ready ? .normal : .floating
    }

    public func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        window = nil
    }

    /// The window without its permission check, for the review images.
    public static func view(
        state: GuideState, isPerApp: Bool, openSettings: @escaping () -> Void,
        done: @escaping () -> Void
    ) -> NSView {
        GuideView(state: state, isPerApp: isPerApp, openSettings: openSettings, done: done)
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
            state: state, isPerApp: SystemAccess.isPerApp, openSettings: openSettings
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
        let newState = currentState()
        guard newState != state, let window else { return }
        state = newState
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
        NSAccessibility.post(element: window, notification: .announcementRequested, userInfo: [
            .announcement: L10n.text(state.status.text),
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }
}

private extension GuideState {
    /// The line above the button. The text is also announced to VoiceOver, and is a key for `L10n`.
    var status: (symbol: String, text: String) {
        switch self {
        case .needsPermission, .needsApp: ("circle.dotted", "Waiting for permission")
        case .refused: ("exclamationmark.circle", "Access was refused")
        case .ready: ("checkmark.circle.fill", "Access is allowed")
        }
    }
}

private final class GuideView: NSView {
    private typealias Metrics = Design.Guide
    private let openSettings: () -> Void
    private let done: () -> Void
    private static let textWidth = Metrics.width - 2 * Metrics.margin

    init(
        state: GuideState, isPerApp: Bool, openSettings: @escaping () -> Void,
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

        let headline: String, message: String
        switch state {
        case .needsPermission:
            headline = L10n.text("Allow OptTab to switch windows")
            message = L10n.text(isPerApp
                ? "OptTab needs your permission to list and switch the current app's windows."
                : "OptTab needs Accessibility access to list and switch the current app's windows.")
        case .needsApp(let name):
            headline = String(format: L10n.text("%@ is not allowed yet"), name)
            message = String(
                format: L10n.text("To switch its windows, add %@ to OptTab's list in System Settings."),
                name)
        case .refused(let name):
            headline = String(format: L10n.text("%@ refused access"), name)
            message = String(
                format: L10n.text("macOS reports that OptTab is allowed, but %@ refused its request. Press ⌥⇥ in that app to try again. If it still fails, remove OptTab from the list in System Settings and add it again."),
                name)
        case .ready:
            headline = L10n.text("OptTab is ready")
            message = L10n.text("Hold Option and press Tab to switch windows")
        }
        let isReady = state == .ready
        let button = NSButton(
            title: L10n.text(isReady ? "Done" : "Open System Settings"), target: self,
            action: isReady ? #selector(donePressed) : #selector(openSettingsPressed))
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
        func addNote(_ key: String, after gap: CGFloat) {
            add(Self.text(L10n.text(key), size: Metrics.footnoteSize, secondary: true), after: gap)
        }
        add(Self.text(headline, size: Metrics.headlineSize, weight: .semibold), after: 28)
        add(Self.text(message, size: Metrics.bodySize, secondary: true), after: 8)
        if state == .needsPermission { add(Self.steps(isPerApp: isPerApp), after: 24) }
        add(Self.status(state.status), after: 24)
        add(button, after: 16)
        if state == .needsPermission {
            addNote(isPerApp
                ? "The macOS warnings are expected: this permission is powerful."
                : "Already on but not working, for example after a rebuild? Remove OptTab from the list and add it again.",
                after: 24)
            addNote("OptTab needs no Screen Recording or Input Monitoring permission and has no network code.",
                    after: 8)
        } else if isReady, isPerApp {
            add(settingsLink(), after: 24)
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
        let title = L10n.text("An app does not work? Open System Settings")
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
        _ string: String, size: CGFloat, weight: NSFont.Weight = .regular, secondary: Bool = false,
        alignment: NSTextAlignment = .center, width: CGFloat = textWidth
    ) -> NSTextField {
        let field = NSTextField.label(string, size: size, weight: weight, secondary: secondary)
        field.alignment = alignment
        field.lineBreakMode = .byWordWrapping
        field.maximumNumberOfLines = 0
        field.preferredMaxLayoutWidth = width
        return field
    }

    private static func steps(isPerApp: Bool) -> NSView {
        // From macOS 27.3; the button names are those of the settings pane.
        let steps = isPerApp ? [
            "Open System Settings.",
            "Press + and choose OptTab, under “Recently Requested” or with “Choose App…”.",
            "Choose “Override System Protections” for all apps, or “Choose Apps” for only some. Then confirm the warnings.",
        ] : [
            "Open System Settings.", "Turn on OptTab under Privacy & Security > Accessibility.",
            "Come back here.",
        ]
        let rows = steps.enumerated().map { index, step in
            let number = NSTextField.label("\(index + 1)", size: Metrics.bodySize, weight: .semibold)
            number.widthAnchor.constraint(equalToConstant: 12).isActive = true
            let row = NSStackView(views: [
                number,
                text(L10n.text(step), size: Metrics.bodySize, alignment: .left, width: textWidth - 24),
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

    private static func status(_ status: (symbol: String, text: String)) -> NSView {
        let symbol = NSImage(
            systemSymbolName: status.symbol, accessibilityDescription: nil) ?? NSImage()
        let icon = NSImageView(image: symbol)
        icon.contentTintColor = .labelColor
        let label = NSTextField.label(
            L10n.text(status.text), size: Metrics.bodySize, weight: .medium)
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
