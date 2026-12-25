import AppKit
import Testing
@testable import OptTabCore

/// Looks at the guide from the outside. Nothing is ordered onto the screen.
@MainActor
struct GuideViewTests {
    private nonisolated static func flow(
        _ state: GuideState, steps: Int = 0, granted: Bool = false
    ) -> GuideFlow {
        var flow = GuideFlow(opening: state)
        for _ in 0..<steps { flow.goForward() }
        if granted { flow.update(.ready, now: 0) }
        return flow
    }

    private func window(
        _ flow: GuideFlow, onPress: @escaping (GuideFlow.Button) -> Void = { _ in }
    ) -> GuideWindow {
        let view = GuideView(onPress: onPress)
        view.show(flow, isPerApp: true)
        return GuideWindow(view: view)
    }

    private func descendants(of view: NSView?) -> [NSView] {
        (view?.subviews ?? []).filter { !$0.isHidden }.flatMap { [$0] + descendants(of: $0) }
    }

    private func buttons(in window: NSWindow) -> [GuideButton] {
        descendants(of: window.contentView).compactMap { $0 as? GuideButton }
    }

    private func key(_ characters: String) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: 0))
    }

    @Test func hasNoTitleBarButTakesTheKeyboard() {
        let window = window(Self.flow(.needsPermission))
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            #expect(window.standardWindowButton(button) == nil)
        }
        #expect(window.canBecomeKey)
        #expect(window.styleMask.contains(.nonactivatingPanel))
        #expect(window.frame.size == NSSize(width: 480, height: 480))
    }

    @Test func isAboveOtherAppsAndBelowTheSwitcher() {
        let window = window(Self.flow(.needsPermission))
        #expect(window.level > .normal)
        #expect(window.level < SwitcherPanel().level)
        window.isOnTop = false
        #expect(window.level == .normal)
        window.isOnTop = true
        #expect(window.level > .normal)
    }

    @Test(arguments: [
        flow(.needsPermission), flow(.needsPermission, steps: 1), flow(.needsPermission, steps: 2),
        flow(.ready), flow(.ready, steps: 1), flow(.needsApp("Finder")), flow(.refused("Finder")),
        flow(.needsAllApps("Tool")),
        flow(.needsPermission, granted: true),
    ])
    func tabReachesEveryButton(flow: GuideFlow) throws {
        var pressed: [GuideFlow.Button] = []
        let window = window(flow) { pressed.append($0) }
        let expected = [flow.mainButton, flow.leadingButton, flow.trailingButton].compactMap { $0 }
        #expect(buttons(in: window).count == expected.count)

        for _ in expected {
            // As AppKit delivers a key that the focused button does not use.
            window.firstResponder?.keyDown(with: try key("\t"))
            (window.firstResponder as? GuideButton)?.performClick(nil)
        }
        #expect(Set(pressed) == Set(expected))
        #expect(pressed.count == expected.count)
    }

    @Test func focusMovesOnWhenItsButtonDisappears() throws {
        let window = window(Self.flow(.needsPermission, steps: 1))
        let back = try #require(buttons(in: window).first { $0.role == .back })
        #expect(window.makeFirstResponder(back))
        (window.contentView as? GuideView)?.show(Self.flow(.needsPermission), isPerApp: true)
        // Not Quit OptTab, which Space would then press.
        #expect((window.firstResponder as? GuideButton)?.role == .next)
    }

    /// Someone about to close the guide with Space must not quit OptTab instead.
    @Test(arguments: [GuideState.ready, .needsApp("Finder")])
    func focusLeavesAButtonThatTurnsIntoQuit(state: GuideState) throws {
        var flow = GuideFlow(opening: state)
        let window = window(flow)
        let close = try #require(buttons(in: window).first { $0.role == .close })
        #expect(window.makeFirstResponder(close))
        flow.update(.needsPermission, now: 0)
        (window.contentView as? GuideView)?.show(flow, isPerApp: true)
        #expect(close.role == .quit)
        #expect((window.firstResponder as? GuideButton)?.role == flow.mainButton)
    }

    @Test func escapeIsReported() throws {
        let window = window(Self.flow(.ready))
        var cancelled = 0
        window.onCancel = { cancelled += 1 }
        window.keyDown(with: try key("\u{1b}"))
        #expect(cancelled == 1)
    }

    private func pictureLabels(in view: NSView) -> [String] {
        descendants(of: view).filter { $0.accessibilityRole() == .image && $0.isAccessibilityElement() }
            .compactMap { $0.accessibilityLabel() }
    }

    @Test func voiceOverGetsThePictureAndThePage() {
        let view = GuideView { _ in }
        view.show(Self.flow(.needsPermission, steps: 2), isPerApp: true)
        let labels = pictureLabels(in: view)
        #expect(labels.contains("""
            System & App Protection Override
            1 Press +
            2 Recently Requested OptTab
            3 Override System Protections all apps
            4 Review each action and click OK, then allow.
            """))
        #expect(labels.contains("Page 3 of 3"))
        #expect(view.announcement.hasPrefix("Page 3 of 3\nAllow OptTab to switch windows\n"))
    }

    /// Before macOS 27.3 the permission is in another pane.
    @Test func voiceOverGetsTheStepsForTheOlderSettings() {
        let view = GuideView { _ in }
        view.show(Self.flow(.needsPermission, steps: 2), isPerApp: false)
        #expect(pictureLabels(in: view).contains(
            "Privacy & Security\n1 Choose Accessibility\n2 Turn on OptTab"))
    }

    /// An empty message must not be left for VoiceOver, and must come back on the next page.
    @Test func readyHasOnlyAHeadline() throws {
        func message(in view: GuideView) -> NSView? {
            descendants(of: view).first { $0.identifier == GuideView.messageID }
        }
        let view = GuideView { _ in }
        view.show(Self.flow(.needsPermission, granted: true), isPerApp: true)
        #expect(view.announcement == "OptTab is ready")
        #expect(message(in: view) == nil)
        view.show(Self.flow(.needsPermission), isPerApp: true)
        #expect(message(in: view) != nil)
    }

    /// A symbol beside this text looks like a checkbox.
    @Test(arguments: [flow(.needsPermission, steps: 2), flow(.needsApp("Finder"))])
    func waitingIsTextOnly(flow: GuideFlow) throws {
        let view = GuideView { _ in }
        view.show(flow, isPerApp: true)
        let label = try #require(descendants(of: view)
            .compactMap { $0 as? NSTextField }.first { $0.stringValue == "Waiting for permission" })
        #expect(label.superview?.subviews.contains { $0 is NSImageView && !$0.isHidden } == false)
    }
}
