import AppKit

/// Shows how to use OptTab, explains the permission, and notices when it is granted. It never
/// activates this app, so Option+Tab keeps working on the app behind it.
@MainActor
public final class PermissionGuide: NSObject, NSWindowDelegate {
    private let openSettings: () -> Void
    private let quit: () -> Void
    private let onChange: () -> Void
    private var window: GuideWindow?
    private var view: GuideView?
    private var timer: Timer?
    private var flow = GuideFlow(opening: .needsPermission)
    /// The app in front, or the one the user tried to switch windows in.
    private var app: NSRunningApplication?
    private var refusals = Refusals()

    /// `onChange` runs when the permission changes while the guide is open.
    public init(
        openSettings: @escaping () -> Void, quit: @escaping () -> Void,
        onChange: @escaping () -> Void
    ) {
        self.openSettings = openSettings
        self.quit = quit
        self.onChange = onChange
    }

    /// Opens the guide, or brings the open one to the front. `refused` means that the app refused a
    /// request although macOS reported access.
    public func show(for app: NSRunningApplication?, takingFocus: Bool, refused: Bool = false) {
        self.app = app
        if refused, let app { refusals.add(Self.id(of: app)) }
        let state = currentState()
        if window == nil {
            flow = GuideFlow(opening: state)
            open()
        } else {
            let (oldState, oldPage) = (flow.state, flow.page)
            flow.reopen(with: state)
            window?.isOnTop = flow.isOnTop
            if flow.state != oldState { onChange() }
            if flow.state != oldState || flow.page != oldPage { showPage() }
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

    public func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        window = nil
        view = nil
    }

    /// The guide without its window and permission check, for the review images.
    public static func view(flow: GuideFlow, isPerApp: Bool) -> NSView {
        let view = GuideView { _ in }
        view.show(flow, isPerApp: isPerApp)
        return view
    }

    /// What must not move from slide to slide, in a view from `view(flow:isPerApp:)`.
    public static let fixedParts = [
        GuideView.headlineID, GuideView.messageID, GuideView.mainButtonID,
    ]

    private func open() {
        let view = GuideView { [weak self] in self?.press($0) }
        view.show(flow, isPerApp: SystemAccess.isPerApp)
        let window = GuideWindow(view: view)
        window.delegate = self
        window.onCancel = { [weak self] in
            if self?.flow.canClose == true { self?.press(.close) }
        }
        // At the side, to leave room for System Settings.
        if let screen = NSScreen.main?.visibleFrame {
            window.setFrameTopLeftPoint(NSPoint(
                x: screen.maxX - window.frame.width - Design.Guide.screenMargin,
                y: screen.maxY - Design.Guide.screenMargin))
        }
        self.window = window
        self.view = view
        startChecking()
    }

    private func press(_ button: GuideFlow.Button) {
        switch button {
        case .next:
            flow.goForward()
            showPage()
        case .back:
            flow.goBack()
            showPage()
        case .openSettings:
            flow.openedSettings()
            window?.isOnTop = flow.isOnTop
            openSettings()
        case .close: window?.close()
        case .quit: quit()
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
        guard let window else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let oldState = flow.state
        flow.update(currentState(), now: now)
        if flow.shouldClose(now: now) { return window.close() }
        guard flow.state != oldState else { return }
        window.isOnTop = flow.isOnTop
        onChange()
        showPage()
        if flow.page == .ready {
            // The repeating check could come up to a second late.
            let timer = Timer(timeInterval: GuideFlow.readyDuration, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.check() }
            }
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func showPage() {
        guard let window, let view else { return }
        view.show(flow, isPerApp: SystemAccess.isPerApp, animated: true)
        NSAccessibility.post(element: window, notification: .announcementRequested, userInfo: [
            .announcement: view.announcement,
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }
}

/// A card without a title bar. It can take the keyboard, but does not activate this app.
final class GuideWindow: NSPanel {
    var onCancel: (() -> Void)?
    /// Above the windows of other apps, but still below the switcher panel.
    var isOnTop = true { didSet { updateLevel() } }

    init(view: NSView) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Design.Guide.width, height: Design.Guide.height),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        updateLevel()
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        // Not visible, but read by VoiceOver. A borderless window has no useful role by itself.
        title = "OptTab"
        setAccessibilitySubrole(.floatingWindow)
        contentView = view
        // The view sets the order of its buttons.
        autorecalculatesKeyViewLoop = false
        initialFirstResponder = view
    }

    private func updateLevel() { level = isOnTop ? .floating : .normal }

    /// Windows without a title bar refuse this by default.
    override var canBecomeKey: Bool { true }

    /// The keys that no button handled.
    override func keyDown(with event: NSEvent) {
        switch event.charactersIgnoringModifiers {
        case "\t": selectNextKeyView(nil)
        case "\u{19}": selectPreviousKeyView(nil)
        case "\u{1b}": onCancel?()
        default: super.keyDown(with: event)
        }
    }

    /// Esc, when AppKit handles it before `keyDown`.
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}
