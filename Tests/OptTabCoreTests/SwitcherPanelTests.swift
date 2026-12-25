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
        _ windows: [(String, Bool)], hasCurrent: Bool = false, selected: Int = 0,
        on screen: NSRect? = nil
    ) {
        panel.prepare(
            windows: windows.enumerated().map { index, window in
                .init(title: window.0, isMinimised: window.1, isCurrent: hasCurrent && index == 0)
            },
            appName: "Editor", icon: nil, selected: selected, on: screen ?? self.screen)
    }

    private func numbered(_ count: Int) -> [(String, Bool)] {
        (1...count).map { ("Window \($0)", false) }
    }

    private func descendants(of view: NSView?) -> [NSView] {
        (view?.subviews ?? []).flatMap { [$0] + descendants(of: $0) }
    }

    private var buttons: [NSView] {
        descendants(of: panel.contentView)
            .filter { $0.accessibilityRole() == .button && $0.isAccessibilityElement() }
    }

    private var gear: NSView? { buttons.first { $0.accessibilityLabel() == "Settings" } }

    /// Top to bottom.
    private var rows: [NSView] {
        buttons.filter { $0.accessibilityLabel() != "Settings" }
            .sorted { $0.convert($0.bounds, to: nil).midY > $1.convert($1.bounds, to: nil).midY }
    }

    private func labels(in view: NSView?) -> [NSTextField] {
        descendants(of: view).compactMap { $0 as? NSTextField }
    }

    private var texts: [String] { labels(in: panel.contentView).map(\.stringValue) }

    private func title(of row: NSView) -> NSTextField { labels(in: row)[0] }

    private let regular = NSFont.systemFont(ofSize: 16)
    private let bold = NSFont.systemFont(ofSize: 16, weight: .semibold)
    private var titleFonts: [NSFont?] { rows.map { title(of: $0).font } }

    /// The icon at the right edge of each row, if it has one.
    private var marks: [NSImageView?] {
        rows.map { row in descendants(of: row).compactMap { $0 as? NSImageView }.first }
    }

    private func edges(of view: NSView) -> (left: CGFloat, right: CGFloat) {
        panel.contentView?.layoutSubtreeIfNeeded()
        let frame = view.convert(view.bounds, to: nil)
        return (frame.minX, frame.maxX)
    }

    /// The visible rectangle can be larger than the view, because views do not clip by default.
    private func isFullyVisible(_ view: NSView) -> Bool { view.visibleRect.contains(view.bounds) }

    @Test func rowsRunFromTopToBottomInOneColumn() {
        prepare(numbered(5))
        #expect(rows.map { $0.accessibilityLabel() } == (1...5).map { "Window \($0)" })
        #expect(Set(rows.map { $0.convert($0.bounds, to: nil).minX }).count == 1)
        #expect(rows.allSatisfy(isFullyVisible))
    }

    @Test func theHeaderShowsOnlyTheAppNameUpToTheGear() throws {
        prepare(numbered(5), selected: 1)
        #expect(texts.filter { !$0.hasPrefix("Window ") } == ["Editor"])
        let name = try #require(labels(in: panel.contentView).first { $0.stringValue == "Editor" })
        #expect(edges(of: name).right < edges(of: try #require(gear)).left)
    }

    @Test func aMinimisedWindowIsMarkedWithAnIconAndForVoiceOver() {
        prepare([("Plan", false), ("Budget", true)])
        #expect(marks.map { $0?.contentTintColor } == [nil, .labelColor])
        #expect(!texts.contains("Minimised"))
        #expect(rows.map { $0.accessibilityLabel() } == ["Plan", "Budget, minimised"])
    }

    @Test func onlyTheCurrentWindowHasADotAndItStaysWhenTheSelectionMoves() {
        prepare(numbered(3), hasCurrent: true, selected: 1)
        for selected in [1, 2, 0] {
            panel.select(selected, animated: false)
            #expect(marks.map { $0?.contentTintColor } == [.controlAccentColor, nil, nil])
        }
        #expect(rows.map { $0.accessibilityLabel() } == ["Window 1, current window", "Window 2", "Window 3"])
    }

    @Test func onlyTheCurrentWindowHasABoldTitleAndItStaysWhenTheSelectionMoves() {
        prepare([("Plan", false), ("Budget", true), ("Notes", false)], hasCurrent: true, selected: 1)
        for selected in [1, 2, 0] {
            panel.select(selected, animated: false)
            #expect(titleFonts == [bold, regular, regular])
        }
    }

    @Test func noTitleIsBoldWithoutACurrentWindow() {
        prepare([("Plan", false), ("Budget", true), ("Notes", false)], selected: 0)
        for selected in [0, 1, 2] {
            panel.select(selected, animated: false)
            #expect(titleFonts == [regular, regular, regular])
        }
    }

    @Test func noWindowHasADotWithoutACurrentWindow() {
        prepare(numbered(3), selected: 0)
        #expect(marks.allSatisfy { $0 == nil })
        #expect(rows.map { $0.accessibilityLabel() } == ["Window 1", "Window 2", "Window 3"])
    }

    @Test(arguments: [
        ("b", ["b, current window", "a", "c, minimised"]), (nil, ["a", "b", "c, minimised"]),
    ] as [(String?, [String])])
    func theRowsOfASwitchMarkTheWindowItStartedFrom(focused: String?, labels: [String]) {
        var state = SwitchState<String>()
        let began = state.begin(
            pid: 1, windows: ["a", "b", "c"], focused: focused, direction: .next,
            includeMinimised: true, now: 0, isMinimised: { $0 == "c" })
        #expect(began)
        panel.prepare(
            windows: SwitcherPanel.Window.list(
                of: state, titles: state.windows, isMinimised: { $0 == "c" }),
            appName: "Editor", icon: nil, selected: state.selectedIndex, on: screen)
        #expect(rows.map { $0.accessibilityLabel() } == labels)
        #expect(marks.map { $0?.contentTintColor }
            == [focused == nil ? nil : .controlAccentColor, nil, .labelColor])
    }

    @Test func marksShareACentreAndOnlyTheirRowsShortenTheTitle() throws {
        prepare([("Plan", false), ("Budget", true), ("Notes", false)], hasCurrent: true)
        let dot = try #require(marks[0]), dock = try #require(marks[1])
        #expect(edges(of: dot).left == edges(of: dock).left)
        #expect(edges(of: dot).right == edges(of: dock).right)
        #expect(dot.frame.midY == rows[0].bounds.midY)
        #expect(edges(of: title(of: rows[0])).right < edges(of: dot).left)
        #expect(edges(of: title(of: rows[1])).right < edges(of: dock).left)
        #expect(edges(of: title(of: rows[2])).right == edges(of: dock).right)
    }

    /// The drawn width, not the point size of the symbol, which differs from it by symbol.
    @Test func theIconsHaveTheirDrawnWidthsInOneColumn() throws {
        prepare([("Plan", false), ("Budget", true)], hasCurrent: true)
        let icons = [try #require(gear), try #require(marks[0]), try #require(marks[1])]
        let drawn = try icons.map { try #require(drawnEdges(of: $0)) }
        for (edges, width) in zip(drawn, [16, 12, 16] as [CGFloat]) {
            #expect(abs(edges.right - edges.left - width) <= 0.5)
            #expect(abs(edges.left + edges.right - drawn[0].left - drawn[0].right) / 2 <= 0.75)
        }
    }

    /// The left and right edge of what `view` draws, in the panel.
    private func drawnEdges(of view: NSView) -> (left: CGFloat, right: CGFloat)? {
        panel.contentView?.layoutSubtreeIfNeeded()
        let scale = 8
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width) * scale,
            pixelsHigh: Int(view.bounds.height) * scale, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        bitmap.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: bitmap)
        func alpha(_ x: Int, _ y: Int) -> CGFloat { bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0 }
        let strongest = (0..<bitmap.pixelsWide).map { x in
            (0..<bitmap.pixelsHigh).map { alpha(x, $0) }.max() ?? 0
        }
        // Half of the strongest, because the gear is drawn in a translucent colour.
        let limit = (strongest.max() ?? 0) / 2
        guard limit > 0, let first = strongest.firstIndex(where: { $0 > limit }),
              let last = strongest.lastIndex(where: { $0 > limit }) else { return nil }
        let left = edges(of: view).left
        return (left + CGFloat(first) / CGFloat(scale), left + CGFloat(last + 1) / CGFloat(scale))
    }

    /// Otherwise the text shifts, or is cut elsewhere, each time the selection moves.
    @Test func movingTheSelectionChangesNoTitle() {
        let long = String(repeating: "A long title ", count: 20)
        prepare([(long, false), (long, true), (long, false)], hasCurrent: true)
        func looks() -> [String] {
            rows.map { row in
                row.layoutSubtreeIfNeeded()
                let title = title(of: row)
                return "\(title.frame) \(title.font!)"
            }
        }
        let before = looks()
        for selected in [1, 2, 0] {
            panel.select(selected, animated: false)
            #expect(looks() == before)
        }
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

    @Test func theGearIsGreyLargeEnoughToPressAndCountsTheFirstClick() throws {
        prepare(numbered(3))
        let gear = try #require(gear)
        let icon = try #require(descendants(of: gear).compactMap { $0 as? NSImageView }.first)
        #expect(icon.contentTintColor == .secondaryLabelColor)
        #expect(gear.frame.width >= 24 && gear.frame.height >= 24)
        #expect(gear.acceptsFirstMouse(for: nil))
        // The whole square takes the click, not only the lines of the icon.
        let content = try #require(panel.contentView)
        content.layoutSubtreeIfNeeded()
        let corner = gear.convert(NSPoint(x: 1, y: 1), to: content.superview)
        #expect(content.hitTest(corner) === gear)
    }

    @Test func pressingTheGearAsksForTheMenuBelowItAndChoosesNoWindow() throws {
        var corners: [NSPoint] = [], clicked: [Int] = []
        panel.onSettings = { corners.append($0) }
        panel.onClick = { clicked.append($0) }
        prepare(numbered(3))
        let gear = try #require(gear)
        #expect(gear.accessibilityPerformPress())
        let frame = panel.convertToScreen(gear.convert(gear.bounds, to: nil))
        // The menu ends where the rows end.
        let right = panel.frame.minX + edges(of: rows[0]).right
        #expect(corners == [NSPoint(x: right, y: frame.minY)])
        #expect(clicked.isEmpty)
    }

    @Test func thePanelNeverTakesTheKeyboard() {
        #expect(!panel.canBecomeKey)
        #expect(!panel.canBecomeMain)
    }
}
