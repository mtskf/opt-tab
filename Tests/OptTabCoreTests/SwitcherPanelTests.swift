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
        images.map { $0.first { $0.frame.midX > ($0.superview?.bounds.midX ?? 0) } }
    }

    /// The icon before the title of each row, if it has one.
    private var incognitoIcons: [NSImageView?] {
        images.map { $0.first { $0.frame.midX < ($0.superview?.bounds.midX ?? 0) } }
    }

    private var images: [[NSImageView]] {
        panel.contentView?.layoutSubtreeIfNeeded()
        return rows.map { row in descendants(of: row).compactMap { $0 as? NSImageView } }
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

    private func prepareFullScreen(isCurrent: Bool) {
        panel.prepare(
            windows: [
                .init(title: "Plan", isMinimised: false, isFullScreen: true, isCurrent: isCurrent),
                .init(title: "Budget", isMinimised: true, isFullScreen: false, isCurrent: false),
            ],
            appName: "Editor", icon: nil, selected: 0, on: screen)
    }

    @Test func aFullScreenWindowIsMarkedWithAnIconAndForVoiceOver() throws {
        prepareFullScreen(isCurrent: false)
        #expect(marks.map { $0?.contentTintColor } == [.labelColor, .labelColor])
        #expect(rows.map { $0.accessibilityLabel() } == ["Plan, full screen", "Budget, minimised"])
        let arrows = try #require(marks[0]), dock = try #require(marks[1])
        #expect(edges(of: arrows) == edges(of: dock))
        let drawn = try [arrows, dock].map { try #require(drawnEdges(of: $0)) }
        #expect(abs(drawn[0].right - drawn[0].left - 14) <= 0.5)
        #expect(abs(drawn[0].left + drawn[0].right - drawn[1].left - drawn[1].right) / 2 <= centreTolerance)
    }

    /// One icon fits, and the dot matters more. VoiceOver can say both.
    @Test func theCurrentFullScreenWindowKeepsTheDot() {
        prepareFullScreen(isCurrent: true)
        #expect(marks[0]?.contentTintColor == .controlAccentColor)
        #expect(rows[0].accessibilityLabel() == "Plan, current window, full screen")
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
        ("b", ["b, current window", "a", "d, full screen", "c, minimised"]),
        (nil, ["a", "b", "d, full screen", "c, minimised"]),
    ] as [(String?, [String])])
    func theRowsOfASwitchMarkTheWindowItStartedFrom(focused: String?, labels: [String]) {
        var state = SwitchState<String>()
        let began = state.begin(
            pid: 1, windows: ["a", "b", "c", "d"], focused: focused, direction: .next,
            includeMinimised: true, now: 0, isMinimised: { $0 == "c" }, isFullScreen: { $0 == "d" })
        #expect(began)
        panel.prepare(
            windows: SwitcherPanel.Window.list(
                of: state, titles: state.windows.map { ShortTitle(page: $0) }, isMinimised: { $0 == "c" },
                isFullScreen: { $0 == "d" }),
            appName: "Editor", icon: nil, selected: state.selectedIndex, on: screen)
        #expect(rows.map { $0.accessibilityLabel() } == labels)
        #expect(marks.map { $0?.contentTintColor }
            == [focused == nil ? nil : .controlAccentColor, nil, .labelColor, .labelColor])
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
            #expect(abs(edges.left + edges.right - drawn[0].left - drawn[0].right) / 2 <= centreTolerance)
        }
    }

    /// AppKit can move each of two images by half a pixel of the display, which is a larger part of a point
    /// on a display that is not Retina, such as that of a build server.
    private var centreTolerance: CGFloat { 0.25 + 1 / panel.backingScaleFactor }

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

    private let long = String(repeating: "A long title ", count: 20)

    /// Lays out one row and gives its title and its ending.
    private func labels(title: String, ending: String, isCurrent: Bool = false) throws -> [NSTextField] {
        panel.prepare(
            windows: [.init(title: title, ending: ending, isMinimised: false, isCurrent: isCurrent)],
            appName: "Editor", icon: nil, selected: 0, on: screen)
        let labels = labels(in: rows[0])
        try #require(labels.count == 2)
        panel.contentView?.layoutSubtreeIfNeeded()
        return labels
    }

    @Test func aLongTitleIsCutAtItsEnd() {
        prepare([(long, false)])
        #expect(title(of: rows[0]).lineBreakMode == .byTruncatingTail)
    }

    @Test(arguments: [false, true])
    func onlyTheTitleIsCutAndItsEndingStaysWhole(isCurrent: Bool) throws {
        let labels = try labels(title: long, ending: " – Anna", isCurrent: isCurrent)
        #expect(labels.map(\.stringValue) == [long, "– Anna"])
        #expect(labels[0].frame.width < labels[0].fittingSize.width)
        #expect(labels[1].frame.width >= labels[1].fittingSize.width)
        #expect(labels[1].frame.minX >= labels[0].frame.maxX)
        #expect(labels[0].font == labels[1].font)
        let end = edges(of: labels[1]).right
        #expect(end <= edges(of: rows[0]).right - 14)
        if let mark = marks[0] { #expect(end < edges(of: mark).left) }
    }

    @Test(arguments: ["Plan", "計画"])
    func anEndingFollowsAShortTitleOnTheSameLine(title: String) throws {
        let labels = try labels(title: title, ending: " – Anna")
        #expect(labels[0].frame.width >= labels[0].fittingSize.width)
        #expect(labels[1].frame.minX == labels[0].frame.maxX)
        let baselines = labels.map { $0.frame.maxY - $0.firstBaselineOffsetFromTop }
        #expect(baselines[0] == baselines[1])
    }

    /// Longer than the row itself.
    @Test func anEndingNeverLeavesTheRow() throws {
        let labels = try labels(title: "Plan", ending: " – \(long)")
        #expect(labels[0].frame.width >= 0)
        #expect(edges(of: labels[1]).right <= edges(of: rows[0]).right - 14)
    }

    @Test func voiceOverReadsTheEndingWithTheTitle() throws {
        _ = try labels(title: "Plan", ending: " – Anna", isCurrent: true)
        #expect(rows[0].accessibilityLabel() == "Plan – Anna, current window")
    }

    // MARK: Private browser windows

    private func prepareIncognito(_ titles: [String], ending: String = "") {
        panel.prepare(
            windows: titles.enumerated().map { index, title in
                .init(title: title, incognito: " (Incognito)", ending: ending, isMinimised: index == 1,
                      isFullScreen: index == 2, isCurrent: index == 0)
            } + [.init(title: "Weather", isMinimised: false, isCurrent: false)],
            appName: "Browser", icon: nil, selected: 0, on: screen)
        panel.contentView?.layoutSubtreeIfNeeded()
    }

    @Test func aPrivateWindowHasAnIconBeforeItsTitleInsteadOfTheWords() throws {
        prepareIncognito(["Search"])
        #expect(texts == ["Browser", "Search", "Weather"])
        let icon = try #require(incognitoIcons[0])
        #expect(icon.contentTintColor == .labelColor)
        #expect(icon.frame.size == NSSize(width: 16, height: 16))
        #expect(icon.frame.midY == rows[0].bounds.midY)
        #expect(title(of: rows[0]).frame.minX == icon.frame.maxX + 4)
        // The other titles stay where they were, which is where the icon starts.
        #expect(incognitoIcons[1] == nil)
        #expect(title(of: rows[1]).frame.minX == icon.frame.minX)
        #expect(drawnEdges(of: icon) != nil)
    }

    @Test func aPrivateWindowKeepsTheIconAtTheRightEdge() {
        prepareIncognito(["a", "b", "c"])
        #expect(incognitoIcons.map { $0 != nil } == [true, true, true, false])
        #expect(marks.map { $0?.contentTintColor } == [.controlAccentColor, .labelColor, .labelColor, nil])
    }

    @Test(arguments: ["", " – Anna"])
    func aLongTitleOfAPrivateWindowKeepsTheIcon(ending: String) throws {
        prepareIncognito([long, long], ending: ending)
        for row in 0..<2 {
            let icon = try #require(incognitoIcons[row]), mark = try #require(marks[row])
            let labels = labels(in: rows[row])
            #expect(icon.frame.width == 16)
            #expect(labels[0].frame.minX == icon.frame.maxX + 4)
            #expect(labels[0].frame.width < labels[0].fittingSize.width)
            #expect(labels.count == (ending.isEmpty ? 1 : 2))
            #expect(labels.last!.frame.maxX < mark.frame.minX)
        }
    }

    @Test func voiceOverReadsTheWordsOfThePrivateWindow() {
        prepareIncognito(["Search", "News"], ending: " – Anna")
        #expect(rows.map { $0.accessibilityLabel() } == [
            "Search (Incognito) – Anna, current window", "News (Incognito) – Anna, minimised", "Weather",
        ])
        #expect(images.joined().allSatisfy { !$0.isAccessibilityElement() })
    }

    /// From the title that the browser gives to the row.
    @Test func theRowsOfASwitchShowWhichWindowsArePrivate() {
        var state = SwitchState<String>()
        let titles = ["a - Google Chrome", "b - Google Chrome (Incognito)", "c - Google Chrome (Guest)"]
        let began = state.begin(
            pid: 1, windows: titles, focused: titles[0], direction: .next, includeMinimised: true, now: 0,
            isMinimised: { _ in false }, isFullScreen: { _ in false })
        #expect(began)
        panel.prepare(
            windows: SwitcherPanel.Window.list(
                of: state,
                titles: ShortTitle.list(of: titles, appName: "Google Chrome", bundleID: "com.google.Chrome"),
                isMinimised: { _ in false }, isFullScreen: { _ in false }),
            appName: "Google Chrome", icon: nil, selected: 1, on: screen)
        #expect(incognitoIcons.map { $0 != nil } == [false, true, false])
        #expect(texts == ["Google Chrome", "a", "b", "c", "(Guest)"])
        #expect(rows.map { $0.accessibilityLabel() } == ["a, current window", "b (Incognito)", "c (Guest)"])
    }

    // MARK: Folders of Finder windows

    private let place = "~/Dev/kimusubi/"

    /// Lays out one row, adds a folder later, as a switch does, and gives the labels before and after.
    private func rowWithFolder(
        title: String, folder: String, isCurrent: Bool = false
    ) -> (before: NSRect, labels: [NSTextField]) {
        prepare([(title, false)], hasCurrent: isCurrent)
        panel.contentView?.layoutSubtreeIfNeeded()
        let before = self.title(of: rows[0]).frame
        panel.showFolder(folder, at: 0)
        panel.contentView?.layoutSubtreeIfNeeded()
        return (before, labels(in: rows[0]).filter { !$0.isHidden })
    }

    @Test(arguments: ["Documents", "書類"], [false, true])
    func aFolderFollowsTheTitleSmallerAndGreyOnTheSameLine(title: String, isCurrent: Bool) throws {
        let (before, labels) = rowWithFolder(title: title, folder: place, isCurrent: isCurrent)
        try #require(labels.map(\.stringValue) == [title, place])
        #expect(labels[0].frame.origin == before.origin)
        #expect(labels[0].frame.width >= labels[0].fittingSize.width)
        #expect(labels[1].frame.minX > labels[0].frame.maxX)
        #expect(labels[1].frame.width >= labels[1].fittingSize.width)
        #expect(labels[1].font == .systemFont(ofSize: Design.Panel.folderSize))
        #expect(Design.Panel.folderSize < Design.Panel.titleSize)
        #expect(labels[1].textColor == Design.Panel.folderColor())
        let baselines = labels.map { $0.frame.maxY - $0.firstBaselineOffsetFromTop }
        #expect(abs(baselines[0] - baselines[1]) <= 0.5)
    }

    /// The system does not make the grey stronger by itself.
    @Test func theFolderIsGreyUnlessTheUserWantsMoreContrast() {
        #expect(Design.Panel.folderColor(increasesContrast: false) == .secondaryLabelColor)
        #expect(Design.Panel.folderColor(increasesContrast: true) == .labelColor)
    }

    /// The end of the path tells folders apart.
    @Test(arguments: [false, true]) func aLongFolderIsCutAtItsStartAndTheTitleStaysWhole(isCurrent: Bool) throws {
        let (_, labels) = rowWithFolder(
            title: "Documents", folder: String(repeating: "/a long folder", count: 20) + "/", isCurrent: isCurrent)
        try #require(labels.count == 2)
        #expect(labels[0].frame.width >= labels[0].fittingSize.width)
        #expect(labels[1].frame.width < labels[1].fittingSize.width)
        #expect(labels[1].lineBreakMode == .byTruncatingHead)
        #expect(edges(of: labels[1]).right <= edges(of: rows[0]).right - 14)
        if let mark = marks[0] { #expect(edges(of: labels[1]).right < edges(of: mark).left) }
    }

    @Test func aLongTitleLeavesNoRoomForTheFolderAndDoesNotChange() {
        let (before, labels) = rowWithFolder(title: long, folder: place)
        #expect(labels.map(\.stringValue) == [long])
        #expect(labels[0].frame == before)
        #expect(rows[0].accessibilityLabel() == "\(long), in \(place)")
    }

    @Test func voiceOverReadsTheFolderAfterTheTitle() {
        panel.prepare(
            windows: [
                .init(title: "Plan", isMinimised: false, isCurrent: true),
                .init(title: "Plan", isMinimised: true, isCurrent: false),
            ], appName: "Finder", icon: nil, selected: 0, on: screen)
        panel.showFolder("~/", at: 0)
        panel.showFolder(place, at: 1)
        #expect(rows.map { $0.accessibilityLabel() }
            == ["Plan, in ~/, current window", "Plan, in ~/Dev/kimusubi/, minimised"])
        #expect(labels(in: rows[0]).allSatisfy { !$0.isAccessibilityElement() })
    }

    @Test func aFolderForARowThatIsNotThereIsIgnored() {
        prepare(numbered(1))
        panel.showFolder(place, at: 1)
        #expect(rows.map { $0.accessibilityLabel() } == ["Window 1"])
    }

    /// One line in the place of a title, and nothing that looks like a selection or can be pressed but the gear.
    @Test func withoutWindowsThePanelSaysSoInTheUsualPlace() throws {
        prepare(numbered(1))
        let size = panel.frame.size, place = edges(of: title(of: rows[0])).left
        prepare([])
        #expect(texts == ["Editor", "No open windows"])
        #expect(rows.isEmpty)
        #expect(gear != nil)
        #expect(panel.frame.size == size)
        let message = try #require(labels(in: panel.contentView).last)
        #expect(edges(of: message).left == place)
        #expect(message.font == regular)
        #expect(isFullyVisible(message))
        #expect(message.superview?.subviews.filter { !$0.isHidden } == [message])
    }

    @Test func theMessageGoesWhenThereAreWindowsAgain() {
        prepare([])
        prepare(numbered(2), selected: 1)
        #expect(texts == ["Editor", "Window 1", "Window 2"])
        #expect(rows[0].superview?.subviews.allSatisfy { !$0.isHidden } == true)
    }

    @Test func thePointerIsOverNoRowWithoutWindows() throws {
        var rowsSeen: [Int?] = []
        panel.onPointer = { row, _ in rowsSeen.append(row) }
        prepare([])
        try movePointer(to: middle(of: try #require(labels(in: panel.contentView).last)))
        #expect(rowsSeen == [nil])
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

    // MARK: Pointer

    /// Sends the event that the panel's tracking area would send for `point`, in the panel.
    private func movePointer(to point: NSPoint) throws {
        let event = try #require(NSEvent.mouseEvent(
            with: .mouseMoved, location: point, modifierFlags: .option, timestamp: 0,
            windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0))
        panel.mouseMoved(with: event)
    }

    private func middle(of view: NSView) -> NSPoint {
        let frame = view.convert(view.bounds, to: nil)
        return NSPoint(x: frame.midX, y: frame.midY)
    }

    /// Without a tracking area that is always active, a panel that is never key hears of no movement.
    @Test func thePanelTracksThePointerWithoutBeingActive() {
        prepare(numbered(3))
        let areas = ([panel.contentView].compactMap { $0 } + descendants(of: panel.contentView))
            .flatMap(\.trackingAreas).filter { $0.owner === panel }
        #expect(areas.count == 1)
        #expect(areas.first?.options.isSuperset(of: [.activeAlways, .mouseMoved, .inVisibleRect]) == true)
    }

    @Test func thePointerIsReportedWithTheRowUnderIt() throws {
        var rowsSeen: [Int?] = [], places: [NSPoint] = []
        panel.onPointer = { rowsSeen.append($0); places.append($1) }
        prepare(numbered(3))
        let points = rows.map(middle) + [middle(of: try #require(gear)), NSPoint(x: 1, y: 1)]
        for point in points { try movePointer(to: point) }
        #expect(rowsSeen == [0, 1, 2, nil, nil])
        #expect(places == points)
    }

    @Test func thePointerIsReportedWithTheRowAfterScrolling() throws {
        var rowsSeen: [Int?] = []
        panel.onPointer = { row, _ in rowsSeen.append(row) }
        prepare(numbered(15), selected: 14)
        try movePointer(to: middle(of: rows[14]))
        // Hidden above the list, where the header is.
        try movePointer(to: middle(of: rows[4]))
        #expect(rowsSeen == [14, nil])
    }

    @Test func scrollingIsReported() {
        var scrolls = 0
        prepare(numbered(15), selected: 0)
        panel.onScroll = { scrolls += 1 }
        panel.select(1, animated: false)
        #expect(scrolls == 0)
        panel.select(14, animated: false)
        #expect(scrolls > 0)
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
