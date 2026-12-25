import AppKit
import os
import Testing
@testable import OptTab
@testable import OptTabCore

/// What a press in the panel does, through the real controller and panel. The hotkeys and the switch
/// to a window are recorded instead of done, and the panel opens far outside every screen.
@MainActor
final class SwitchControllerTests {
    private final class RecordedHotkeys: Hotkeys {
        let isRegistered = true
        var panelKeys: [Bool] = []
        func setPanelKeysEnabled(_ enabled: Bool) { panelKeys.append(enabled) }
    }

    private let hotkeys = RecordedHotkeys()
    private let activated = OSAllocatedUnfairLock(initialState: [AppWindow]())
    private var menus: [NSPoint] = []
    private lazy var controller = SwitchController(
        targetApp: { nil }, showGuide: { _, _ in }, appAnswered: { _ in },
        showMenu: { [weak self] in self?.menus.append($0) },
        makeHotkeys: { [hotkeys] _ in hotkeys },
        activate: { [activated] window in activated.withLock { $0.append(window) } })

    /// Made-up windows: the elements are only compared.
    private let windows = [pid_t(1), 2].map {
        AppWindow(element: AXUIElementCreateApplication($0), isMinimised: false)
    }

    /// A switch in the app in front, with its panel open.
    private func openPanel() throws {
        let front = try #require(NSWorkspace.shared.frontmostApplication)
        let began = controller.state.begin(
            pid: front.processIdentifier, windows: windows, focused: windows[0], direction: .next,
            includeMinimised: true, now: 0, isMinimised: \.isMinimised)
        #expect(began)
        controller.panel.prepare(
            windows: SwitcherPanel.Window.list(
                of: controller.state, titles: ["Plan", "Budget"], isMinimised: \.isMinimised),
            appName: "Editor", icon: nil, selected: 1,
            on: NSRect(x: -30000, y: -30000, width: 1000, height: 800))
        controller.panel.present()
    }

    private func press(_ label: String) throws {
        func find(in view: NSView?) -> NSView? {
            for child in view?.subviews ?? [] {
                if child.accessibilityLabel() == label { return child }
                if let found = find(in: child) { return found }
            }
            return nil
        }
        let view = try #require(find(in: controller.panel.contentView))
        #expect(view.accessibilityPerformPress())
    }

    /// The switch to a window runs on another queue.
    private func activations() async throws -> [AppWindow] {
        try await Task.sleep(for: .milliseconds(200))
        return activated.withLock { $0 }
    }

    @Test func theGearCancelsTheSwitchAndAsksForOneMenu() async throws {
        try openPanel()
        try press("Settings")
        try press("Settings")
        // Option is up here, as after its release.
        controller.tick()
        #expect(menus.count == 1)
        #expect(!controller.panel.isOpen)
        #expect(!controller.state.isActive)
        #expect(hotkeys.panelKeys == [false])
        #expect(try await activations().isEmpty)
    }

    /// Shows that the test above would notice a switch.
    @Test func aRowSwitchesToItsWindowAndAsksForNoMenu() async throws {
        try openPanel()
        try press("Budget")
        #expect(menus.isEmpty)
        #expect(!controller.panel.isOpen)
        #expect(try await activations() == [windows[1]])
    }
}
