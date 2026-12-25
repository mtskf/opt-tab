import Testing
@testable import OptTabCore

/// Which item of an app's Window menu belongs to which window that was read. What is left over is a
/// window that the Accessibility API did not list.
struct WindowMenuTests {
    /// "✓a" is the current window, "◆a" a minimised one, as macOS marks them.
    private func item(_ text: String) -> WindowMenu.Item {
        for mark in ["✓", "◆"] where text.hasPrefix(mark) { return .init(title: String(text.dropFirst()), mark: mark) }
        return .init(title: text, mark: nil)
    }

    /// The same notation for the windows. "-a" is one that the panel leaves out, such as a dialog.
    private func window(_ text: String) -> WindowMenu.Window {
        let title = "✓◆-".contains(text.first ?? "x") ? String(text.dropFirst()) : text
        return .init(title: title, isFocused: text.hasPrefix("✓"), isMinimised: text.hasPrefix("◆"),
                     isListed: !text.hasPrefix("-"))
    }

    private func match(_ items: [String], _ windows: [String]) -> [Int?] {
        WindowMenu.match(items.map(item), to: windows.map(window))
    }

    private func leftOver(_ items: [String], _ windows: [String]) -> [String] {
        let taken = match(items, windows)
        return items.indices.filter { !taken.contains($0) }.map { items[$0] }
    }

    @Test func equalTitlesBelongTogetherWhateverTheOrder() {
        #expect(match(["a", "✓b", "◆c"], ["✓b", "◆c", "a"]) == [1, 2, 0])
        #expect(leftOver(["a", "✓b", "c"], ["✓b"]) == ["a", "c"])
    }

    @Test func nothingMatchesAnEmptyMenu() {
        #expect(match([], ["✓a", "b"]) == [nil, nil])
        #expect(leftOver(["a", "b"], []) == ["a", "b"])
    }

    /// Each window takes one item, so a second window of the same title stays.
    @Test func windowsWithTheSameTitleAreCounted() {
        #expect(leftOver(["Untitled", "Untitled", "Untitled"], ["Untitled"]).count == 2)
        #expect(leftOver(["Untitled", "Untitled"], ["Untitled", "Untitled"]).isEmpty)
    }

    /// The item that is left must be the other window, or choosing it would change nothing.
    @Test func theMarksTellWindowsWithTheSameTitleApart() {
        #expect(match(["Untitled", "✓Untitled"], ["✓Untitled"]) == [1])
        #expect(match(["◆Untitled", "Untitled"], ["Untitled"]) == [1])
        #expect(match(["Untitled", "◆Untitled", "✓Untitled"], ["Untitled", "✓Untitled", "◆Untitled"]) == [0, 2, 1])
    }

    /// Chrome adds its name to the title of the window, and shortens long titles in the menu.
    @Test func aTitleThatIsLongerThanItsItemStillMatches() {
        let windows = ["News - Google Chrome – Work"]
        #expect(leftOver(["Mail", "News"], windows) == ["Mail"])
        #expect(leftOver(["A long…of a page", "Mail"], ["A long title of a page - Google Chrome"]) == ["Mail"])
        #expect(leftOver(["A long…of a page", "A long…of a book"], ["A long title of a book - Google Chrome"])
            == ["A long…of a page"])
    }

    @Test func theLongestFittingItemWins() {
        #expect(match(["News", "News today"], ["News today - Google Chrome"]) == [1])
    }

    /// Titles that have nothing in common: the current window has the check mark, and the others still
    /// take an item each, so that no window is listed twice.
    @Test func windowsWithUnrelatedTitlesTakeOneItemEach() {
        #expect(match(["one", "✓two"], ["✓x"]) == [1])
        #expect(leftOver(["one", "two", "three"], ["x", "y"]).count == 1)
        #expect(match(["other", "budget 2025"], ["budget: 2025"]) == [1])
    }

    /// Neither can be the other, whatever the titles.
    @Test func aMinimisedItemIsNotTakenForAnOpenWindow() {
        #expect(match(["◆one"], ["x"]) == [nil])
        #expect(match(["◆News"], ["News - Google Chrome"]) == [nil])
        #expect(match(["one", "◆two"], ["◆x"]) == [1])
    }

    /// Even an equal title does not make up for it. The rest would be the current window, listed again.
    @Test func theMinimisedStateCountsMoreThanAnEqualTitle() {
        #expect(match(["◆News today", "✓News…"], ["✓News today"]) == [1])
        #expect(match(["✓News today", "◆News…"], ["◆News today"]) == [1])
        #expect(match(["◆News"], ["News"]) == [nil])
        #expect(match(["✓News"], ["◆News"]) == [nil])
    }

    /// An item without a title is one that could not be read. It is not listed, so it is the better guess: a window
    /// that took a readable one instead would hide another window.
    @Test func anItemWithoutATitleIsTakenBeforeAnUnrelatedOne() {
        #expect(leftOver(["✓", "b"], ["✓a"]) == ["b"])
        #expect(leftOver(["b", ""], ["a"]) == ["b"])
        #expect(leftOver(["ab", ""], ["a"]) == ["ab"])
        #expect(match(["", "a"], ["a"]) == [1])
        // A dialog without a title, which is probably not in the menu.
        #expect(match(["✓", "b"], ["-", "✓a"]) == [nil, 0])
    }

    /// An app that sets no mark must not have its minimised window twice.
    @Test func aMinimisedWindowTakesAnItemWithItsTitleAndNoMark() {
        #expect(match(["other", "News"], ["◆News"]) == [1])
    }

    /// A dialog of this Space can be in the menu, and must not come back as a window. But it is often not in the
    /// menu, and must not take the item of another window then.
    @Test func aWindowThatIsLeftOutTakesOnlyAnItemWithItsTitle() {
        #expect(leftOver(["Settings", "a"], ["-Settings"]) == ["a"])
        #expect(leftOver(["a", "b"], ["-Settings", "-"]) == ["a", "b"])
    }

    /// AppKit does not put such a window in the menu.
    @Test func aWindowWithoutATitleTakesNoItem() {
        #expect(match(["a", "✓b"], ["", "✓"]) == [nil, nil])
    }
}
