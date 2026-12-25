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

    /// The app that the switch is in, whatever is really in front.
    private let app = pid_t(1)
    /// Made-up windows: the elements are only compared.
    private let windows = [pid_t(1), 2].map {
        AppWindow(element: AXUIElementCreateApplication($0), isMinimised: false)
    }

    /// A switch in `app`, with its panel open and the pointer at `pointer` on the screen.
    private func openPanel(_ windows: [AppWindow]? = nil, pointer: NSPoint = .zero) throws {
        let windows = windows ?? self.windows
        let began = controller.state.begin(
            pid: app, windows: windows, focused: windows[0], direction: .next,
            includeMinimised: true, now: 0, isMinimised: \.isMinimised)
        #expect(began)
        let shown = controller.state.tick(
            now: 1, optionDown: true, frontmostPID: app)
        #expect(shown == .showPanel)
        controller.panel.mouseLocation = { pointer }
        let titles = ["Plan", "Budget"] + (3...20).map { "Window \($0)" }
        controller.openPanel(
            titles: Array(titles.prefix(windows.count)), appName: "Editor", icon: nil,
            on: NSRect(x: -30000, y: -30000, width: 1000, height: 800))
    }

    /// The middle of the row in the panel, whose place does not depend on the pointer.
    private func middle(of label: String) throws -> NSPoint {
        let row = try view(label)
        let frame = row.convert(row.bounds, to: nil)
        return NSPoint(x: frame.midX, y: frame.midY)
    }

    /// Sends the event that the panel's tracking area would send.
    private func movePointer(to point: NSPoint) throws {
        controller.panel.mouseMoved(with: try #require(NSEvent.mouseEvent(
            with: .mouseMoved, location: point, modifierFlags: .option, timestamp: 0,
            windowNumber: controller.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 0,
            pressure: 0)))
    }

    private func close() {
        controller.state.cancel()
        controller.panel.dismiss()
    }

    private func view(_ label: String) throws -> NSView {
        func find(in view: NSView?) -> NSView? {
            for child in view?.subviews ?? [] {
                if child.accessibilityLabel() == label { return child }
                if let found = find(in: child) { return found }
            }
            return nil
        }
        return try #require(find(in: controller.panel.contentView))
    }

    private func press(_ label: String) throws {
        #expect(try view(label).accessibilityPerformPress())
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
        controller.tick(optionDown: false, frontmostPID: app)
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

    /// The switch must end for the controller too, or its timer and hotkeys would stay.
    @Test func theOnlyCurrentWindowClosesThePanelAndSwitchesNowhere() async throws {
        try openPanel([windows[0]])
        try press("Plan, current window")
        #expect(!controller.panel.isOpen)
        #expect(hotkeys.panelKeys == [false])
        #expect(try await activations().isEmpty)
    }

    @Test func releasingOnTheOnlyCurrentWindowClosesThePanelAndSwitchesNowhere() async throws {
        try openPanel([windows[0]])
        controller.tick(optionDown: true, frontmostPID: app)
        #expect(controller.panel.isOpen)
        controller.tick(optionDown: false, frontmostPID: app)
        #expect(!controller.panel.isOpen)
        #expect(hotkeys.panelKeys == [false])
        #expect(try await activations().isEmpty)
    }

    @Test func thePointerSelectsTheRowItOpenedOverOnlyAfterItMoved() throws {
        // Opened once only to learn where the row is.
        try openPanel()
        let row = try middle(of: "Plan, current window")
        let onScreen = controller.panel.convertPoint(toScreen: row)
        close()

        try openPanel(pointer: onScreen)
        try movePointer(to: row)
        try movePointer(to: NSPoint(x: row.x + Design.Panel.pointerSlop, y: row.y))
        #expect(controller.state.selectedIndex == 1)
        try movePointer(to: NSPoint(x: row.x + Design.Panel.pointerSlop + 1, y: row.y))
        #expect(controller.state.selectedIndex == 0)
        #expect(try view("Plan, current window").isAccessibilitySelected())
        #expect(controller.panel.isOpen)
        close()
    }

    @Test func scrollingUnderTheRestingPointerSelectsNothing() throws {
        try openPanel((1...20).map {
            AppWindow(element: AXUIElementCreateApplication(pid_t($0)), isMinimised: false)
        })
        let point = try middle(of: "Window 3")
        try movePointer(to: point)
        #expect(controller.state.selectedIndex == 2)

        let list = try #require(try view("Window 3").enclosingScrollView)
        list.contentView.scroll(to: NSPoint(x: 0, y: 3 * Design.Panel.rowHeight))
        #expect(try middle(of: "Window 6") == point)
        try movePointer(to: NSPoint(x: point.x + Design.Panel.pointerSlop, y: point.y))
        #expect(controller.state.selectedIndex == 2)
        try movePointer(to: NSPoint(x: point.x + Design.Panel.pointerSlop + 1, y: point.y))
        #expect(controller.state.selectedIndex == 5)
        close()
    }
}
