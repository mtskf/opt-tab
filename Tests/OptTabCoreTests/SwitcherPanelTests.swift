import AppKit
import Testing
@testable import OptTabCore

/// Looks at the panel from the outside: what it shows and what VoiceOver reads. Nothing is ordered
/// onto the screen.
@MainActor
struct SwitcherPanelTests {
    private let panel = SwitcherPanel()
    private let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)

    private func prepare(
        _ windows: [(String, Bool)], selected: Int = 0, on screen: NSRect? = nil
    ) {
        panel.prepare(
            windows: windows.map { .init(title: $0.0, isMinimised: $0.1) },
            appName: "Editor", icon: nil, selected: selected, on: screen ?? self.screen)
    }

    private func numbered(_ count: Int) -> [(String, Bool)] {
        (1...count).map { ("Window \($0)", false) }
    }

    private func descendants(of view: NSView?) -> [NSView] {
        (view?.subviews ?? []).flatMap { [$0] + descendants(of: $0) }
    }

    /// Top to bottom.
    private var rows: [NSView] {
        descendants(of: panel.contentView)
            .filter { $0.accessibilityRole() == .button && $0.isAccessibilityElement() }
            .sorted { $0.convert($0.bounds, to: nil).midY > $1.convert($1.bounds, to: nil).midY }
    }

    private var texts: [String] {
        descendants(of: panel.contentView).compactMap { ($0 as? NSTextField)?.stringValue }
    }

    /// The visible rectangle can be larger than the view, because views do not clip by default.
    private func isFullyVisible(_ view: NSView) -> Bool { view.visibleRect.contains(view.bounds) }

    @Test func rowsRunFromTopToBottomInOneColumn() {
        prepare(numbered(5))
        #expect(rows.map { $0.accessibilityLabel() } == (1...5).map { "Window \($0)" })
        #expect(Set(rows.map { $0.convert($0.bounds, to: nil).minX }).count == 1)
        #expect(rows.allSatisfy(isFullyVisible))
    }

    @Test func theHeaderNamesTheAppOnceAndCountsThePosition() {
        prepare(numbered(5), selected: 1)
        #expect(texts.filter { $0 == "Editor" }.count == 1)
        #expect(texts.contains("2 / 5"))
        panel.select(4, animated: false)
        #expect(texts.contains("5 / 5"))
        #expect(!texts.contains("2 / 5"))
    }

    @Test func aMinimisedWindowIsMarkedInTextAndForVoiceOver() {
        prepare([("Plan", false), ("Budget", true)])
        #expect(texts.filter { $0 == "Minimised" }.count == 1)
        #expect(rows.map { $0.accessibilityLabel() } == ["Plan", "Budget, minimised"])
    }

    @Test func titlesAreShownWhole() {
        prepare([("2026 - Budget", false), ("", false)])
        #expect(texts.contains("2026 - Budget"))
        #expect(texts.contains("Untitled window"))
    }

    @Test func onlyTheSelectedRowIsMarkedSelected() {
        prepare(numbered(3), selected: 1)
        panel.select(2, animated: false)
        #expect(rows.map { $0.isAccessibilitySelected() } == [false, false, true])
    }

    @Test func theSelectedRowIsAlwaysFullyVisibleInALongList() {
        prepare(numbered(15), selected: 14)
        #expect(isFullyVisible(rows[14]))
        #expect(!isFullyVisible(rows[0]))
        for index in Array(0..<15) + Array((0..<15).reversed()) {
            panel.select(index, animated: false)
            #expect(isFullyVisible(rows[index]), "row \(index)")
        }
    }

    @Test func aNewListStartsAtTheTop() {
        prepare(numbered(15), selected: 14)
        prepare(numbered(15), selected: 1)
        #expect(isFullyVisible(rows[0]))
    }

    @Test func thePanelStopsGrowingAndStaysOnASmallScreen() {
        prepare(numbered(15))
        let height = panel.frame.height
        prepare(numbered(40))
        #expect(panel.frame.height == height)

        let small = NSRect(x: 100, y: 50, width: 480, height: 300)
        prepare(numbered(40), selected: 20, on: small)
        #expect(small.contains(panel.frame))
        #expect(isFullyVisible(rows[20]))
    }

    @Test func clickingARowReportsItsPosition() {
        var clicked: [Int] = []
        panel.onClick = { clicked.append($0) }
        prepare(numbered(3))
        #expect(rows[2].accessibilityPerformPress())
        #expect(clicked == [2])
    }

    @Test func thePanelNeverTakesTheKeyboard() {
        #expect(!panel.canBecomeKey)
        #expect(!panel.canBecomeMain)
    }
}
