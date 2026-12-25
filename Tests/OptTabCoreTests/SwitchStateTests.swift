import Foundation
import Testing
@testable import OptTabCore

struct SwitchStateTests {
    private typealias State = SwitchState<String>

    /// Starts at time 0 for pid 1 with a 0.15 s show delay.
    private func started(
        _ windows: [String], focused: String?, _ direction: Direction = .next,
        minimised: Set<String> = [], fullScreen: Set<String> = [], otherSpace: Set<String> = [],
        include: Bool = true, isComplete: Bool = true
    ) -> State {
        var state = State(showDelay: 0.15)
        let began = state.begin(
            pid: 1, windows: windows, focused: focused, isComplete: isComplete, direction: direction,
            includeMinimised: include, now: 0, isMinimised: minimised.contains,
            isFullScreen: fullScreen.contains, isOnOtherSpace: otherSpace.contains)
        #expect(began == state.isActive)
        return state
    }

    private func selected(_ state: State) -> String? {
        state.isActive ? state.windows[state.selectedIndex] : nil
    }

    // MARK: Selection

    @Test func focusedWindowComesFirstAndNeighbourIsSelected() {
        let next = started(["a", "b", "c"], focused: "b")
        #expect(next.windows == ["b", "a", "c"])
        #expect(selected(next) == "a")
        #expect(selected(started(["a", "b", "c"], focused: "b", .previous)) == "c")
    }

    /// Without a current window in the list, the first row is already a different window.
    @Test func withoutCurrentWindowStartsAtTheEnds() {
        #expect(selected(started(["a", "b", "c"], focused: nil)) == "a")
        #expect(selected(started(["a", "b", "c"], focused: "dialog", .previous)) == "c")
        #expect(selected(started(["a", "b"], focused: "a", minimised: ["a", "b"])) == "a")
    }

    /// The panel marks the first row with it.
    @Test func theCurrentWindowIsKnownOnlyWhenItIsInTheList() {
        var state = started(["a", "b", "c"], focused: "b")
        #expect(state.hasCurrent)
        state.move(.next)
        #expect(state.hasCurrent)
        state.cancel()
        #expect(!state.hasCurrent)

        #expect(!started(["a", "b"], focused: nil).hasCurrent)
        #expect(!started(["a", "b"], focused: "dialog").hasCurrent)
        #expect(!started(["a", "b"], focused: "a", minimised: ["a"]).hasCurrent)
        #expect(!started(["a", "b", "c"], focused: "a", minimised: ["a"], include: false).hasCurrent)
    }

    /// With several windows, the switch goes past the main window behind a dialog, as if it had the focus.
    @Test func theWindowBehindADialogCountsAsCurrentAmongSeveral() {
        var state = State()
        let began = state.begin(
            pid: 1, windows: ["a", "b"], focused: nil, behind: "a", direction: .next,
            includeMinimised: true, now: 0, isMinimised: { _ in false })
        #expect(began)
        #expect(state.hasCurrent)
        #expect(selected(state) == "b")
    }

    @Test func movingWrapsBothWays() {
        var state = started(["a", "b", "c"], focused: "a")
        var visited: [String?] = []
        for _ in 0..<3 { state.move(.next); visited.append(selected(state)) }
        #expect(visited == ["c", "a", "b"])
        visited = []
        for _ in 0..<3 { state.move(.previous); visited.append(selected(state)) }
        #expect(visited == ["a", "c", "b"])
    }

    @Test func onlyMinimisedWindowIsSelected() {
        #expect(selected(started(["a"], focused: nil, minimised: ["a"])) == "a")
        #expect(selected(started(["a"], focused: "a", .previous, minimised: ["a"])) == "a")
    }

    @Test func minimisedWindowsAreLeftOutWhenTheSettingIsOff() {
        let state = started(["a", "b", "c"], focused: "a", minimised: ["b"], include: false)
        #expect(state.windows == ["a", "c"])
        #expect(started(["a", "b"], focused: "a", minimised: ["b"], include: false).windows == ["a"])
    }

    // MARK: Minimised windows

    /// The current window, then the open ones, then the minimised ones, each group in the order it came in.
    @Test func minimisedWindowsComeLastAndEachGroupKeepsItsOrder() {
        let mixed = ["m2", "c", "m1", "a", "m3", "b"]
        let minimised: Set = ["m1", "m2", "m3"]
        #expect(started(mixed, focused: "a", minimised: minimised).windows == ["a", "c", "b", "m2", "m1", "m3"])
        #expect(started(mixed, focused: nil, minimised: minimised).windows == ["c", "a", "b", "m2", "m1", "m3"])
        #expect(started(mixed, focused: "m1", minimised: minimised).windows == ["c", "a", "b", "m2", "m1", "m3"])
    }

    /// Otherwise a quick tap would bring a window out of the Dock.
    @Test(arguments: ["a", nil])
    func theFirstPressSelectsAnOpenWindowBeforeAMinimisedOne(focused: String?) {
        let state = started(["m", "a", "n", "b"], focused: focused, minimised: ["m", "n"])
        #expect(selected(state) == (focused == nil ? "a" : "b"))
    }

    @Test func movingBackwardStartsAtTheLastMinimisedWindow() {
        #expect(selected(started(["m", "n", "a", "b"], focused: "a", .previous, minimised: ["m", "n"])) == "n")
    }

    @Test func theOnlyOtherWindowIsSelectedEvenWhenMinimised() {
        #expect(selected(started(["m", "a"], focused: "a", minimised: ["m"])) == "m")
    }

    // MARK: Full screen and other Spaces

    /// The current window, the others on this Space, full screen and other Spaces, then the minimised ones.
    @Test func fullScreenAndOtherSpacesComeBetweenTheOpenAndTheMinimisedWindows() {
        let mixed = ["f", "m", "o", "a", "b"]
        func order(_ focused: String?) -> [String] {
            started(mixed, focused: focused, minimised: ["m"], fullScreen: ["f"], otherSpace: ["o"]).windows
        }
        #expect(order("a") == ["a", "b", "f", "o", "m"])
        #expect(order(nil) == ["a", "b", "f", "o", "m"])
        #expect(order("f") == ["f", "a", "b", "o", "m"])
    }

    /// A minimised window is in the Dock, wherever it was before.
    @Test func aMinimisedWindowOfAnotherSpaceCountsOnlyAsMinimised() {
        let windows = ["m", "o", "a"]
        #expect(started(windows, focused: "a", minimised: ["m"], otherSpace: ["m", "o"]).windows == ["a", "o", "m"])
        #expect(started(windows, focused: "a", minimised: ["m"], otherSpace: ["m", "o"], include: false).windows
            == ["a", "o"])
    }

    @Test func aQuickTapGoesBetweenAWindowAndAFullScreenOne() {
        #expect(selected(started(["a", "f"], focused: "a", fullScreen: ["f"], otherSpace: ["f"])) == "f")
        #expect(selected(started(["f", "a"], focused: "f", fullScreen: ["f"], otherSpace: ["a"])) == "a")
    }

    /// The user cannot see it, so unlike the only window of this Space, there is something to switch to.
    @Test func aQuickTapGoesToTheOnlyWindowWhenItIsOnAnotherSpace() {
        var state = started(["o"], focused: nil, otherSpace: ["o"])
        #expect(state.tick(now: 0.05, optionDown: false, frontmostPID: 1) == .commit("o"))
        var current = started(["f"], focused: "f", fullScreen: ["f"])
        #expect(current.tick(now: 0.05, optionDown: false, frontmostPID: 1) == .cancel)
    }

    // MARK: One window

    @Test(arguments: [Direction.next, .previous])
    func theOnlyWindowIsShownAndStaysSelected(direction: Direction) {
        var state = started(["a"], focused: "a", direction)
        #expect(selected(state) == "a")
        #expect(state.hasCurrent)
        #expect(state.tick(now: 0.1, optionDown: true, frontmostPID: 1) == .none)
        #expect(state.tick(now: 0.2, optionDown: true, frontmostPID: 1) == .showPanel)
        state.move(.next)
        #expect(selected(state) == "a")
        state.move(.previous)
        #expect(selected(state) == "a")
    }

    /// Also when the user is on something that is not in the list, such as a dialog.
    @Test(arguments: ["a", nil])
    func aQuickTapWithOneOpenWindowDoesNothing(focused: String?) {
        var state = started(["a"], focused: focused)
        #expect(state.tick(now: 0.05, optionDown: false, frontmostPID: 1) == .cancel)
        #expect(!state.isActive)
    }

    @Test func releasingOnTheOnlyWindowDoesNothingWhenItIsTheCurrentOne() {
        var state = started(["a"], focused: "a")
        #expect(state.tick(now: 0.2, optionDown: true, frontmostPID: 1) == .showPanel)
        #expect(state.tick(now: 0.3, optionDown: false, frontmostPID: 1) == .cancel)
        #expect(!state.isActive)
    }

    @Test func releasingOnTheOnlyWindowSwitchesWhenTheUserIsNotOnIt() {
        var state = started(["a"], focused: "dialog")
        #expect(state.tick(now: 0.2, optionDown: true, frontmostPID: 1) == .showPanel)
        #expect(state.tick(now: 0.3, optionDown: false, frontmostPID: 1) == .commit("a"))
    }

    @Test func clickingTheOnlyCurrentWindowEndsTheSwitch() {
        var state = started(["a"], focused: "a")
        #expect(state.tick(now: 0.2, optionDown: true, frontmostPID: 1) == .showPanel)
        #expect(state.choose(0) == .cancel)
        #expect(!state.isActive)
    }

    @Test func escapeEndsASwitchWithOneWindow() {
        var state = started(["a"], focused: "a")
        #expect(state.tick(now: 0.2, optionDown: true, frontmostPID: 1) == .showPanel)
        state.cancel()
        #expect(state.tick(now: 0.3, optionDown: false, frontmostPID: 1) == .none)
    }

    @Test(arguments: [0.05, 1])
    func theOnlyMinimisedWindowIsRestoredOnRelease(released: TimeInterval) {
        var state = started(["a"], focused: "a", minimised: ["a"])
        _ = state.tick(now: released - 0.01, optionDown: true, frontmostPID: 1)
        #expect(state.tick(now: released, optionDown: false, frontmostPID: 1) == .commit("a"))
    }

    // MARK: No window

    private let messageTime = Design.Panel.noWindowsDuration

    /// Said at once: a quick tap shows it too, so there is no flash to avoid.
    @Test func withoutWindowsThePanelOpensAtOnceAndClosesOnRelease() {
        var state = started([], focused: nil)
        #expect(state.tick(now: 0, optionDown: true, frontmostPID: 1) == .showPanel)
        #expect(state.tick(now: messageTime + 1, optionDown: true, frontmostPID: 1) == .none)
        #expect(state.isActive)
        #expect(state.tick(now: messageTime + 1.1, optionDown: false, frontmostPID: 1) == .cancel)
        #expect(!state.isActive)
        #expect(state.tick(now: messageTime + 1.2, optionDown: false, frontmostPID: 1) == .none)
    }

    /// The time counts from when the panel opened, which can be long after the key press in a slow app.
    @Test(arguments: [0, 3] as [TimeInterval])
    func aQuickTapWithoutWindowsShowsThePanelLongEnoughToRead(opened: TimeInterval) {
        var state = started([], focused: nil)
        #expect(state.tick(now: opened, optionDown: false, frontmostPID: 1) == .showPanel)
        #expect(state.tick(now: opened + messageTime - 0.01, optionDown: false, frontmostPID: 1) == .none)
        #expect(state.isActive)
        #expect(state.tick(now: opened + messageTime, optionDown: false, frontmostPID: 1) == .cancel)
        #expect(!state.isActive)
    }

    @Test(arguments: [Direction.next, .previous])
    func pressingAgainWithoutWindowsKeepsTheSamePanel(direction: Direction) {
        var state = started([], focused: nil, direction)
        #expect(state.tick(now: 0, optionDown: false, frontmostPID: 1) == .showPanel)
        state.move(direction)
        #expect(state.isActive)
        #expect(state.tick(now: 0.5, optionDown: true, frontmostPID: 1) == .none)
        #expect(state.tick(now: messageTime + 1, optionDown: true, frontmostPID: 1) == .none)
        #expect(state.tick(now: messageTime + 2, optionDown: false, frontmostPID: 1) == .cancel)
    }

    @Test func escapeEndsTheMessageAtOnce() {
        var state = started([], focused: nil)
        #expect(state.tick(now: 0, optionDown: false, frontmostPID: 1) == .showPanel)
        state.cancel()
        #expect(!state.isActive)
        #expect(state.tick(now: 0.1, optionDown: false, frontmostPID: 1) == .none)
    }

    @Test(arguments: [true, false], [nil, 2] as [pid_t?])
    func anotherAppInFrontEndsTheMessageAtOnce(optionDown: Bool, frontmost: pid_t?) {
        var state = started([], focused: nil)
        #expect(state.tick(now: 0, optionDown: optionDown, frontmostPID: 1) == .showPanel)
        #expect(state.tick(now: 0.1, optionDown: optionDown, frontmostPID: frontmost) == .cancel)
        #expect(!state.isActive)
    }

    @Test func nothingCanBeChosenWithoutWindows() {
        var state = started([], focused: nil)
        #expect(state.tick(now: 0, optionDown: true, frontmostPID: 1) == .showPanel)
        state.panelOpened(pointer: .zero)
        let changed = state.point(at: 0, location: CGPoint(x: 0, y: 100))
        #expect(!changed)
        #expect(state.choose(0) == .none)
        #expect(state.isActive)
        #expect(!state.hasCurrent)
        #expect(state.commit() == nil)
        #expect(!state.isActive)
    }

    @Test func theGearWorksWithoutWindows() {
        var state = started([], focused: nil)
        #expect(state.tick(now: 0, optionDown: true, frontmostPID: 1) == .showPanel)
        let opened = [state.openSettings(), state.openSettings()]
        #expect(opened == [true, false])
        #expect(!state.isActive)
    }

    @Test func onlyMinimisedWindowsCountAsNoneWhenTheSettingIsOff() {
        var state = started(["a", "b"], focused: "a", minimised: ["a", "b"], include: false)
        #expect(state.windows.isEmpty)
        #expect(state.tick(now: 0, optionDown: false, frontmostPID: 1) == .showPanel)
    }

    /// Windows that could not be read may exist, so there is nothing true to say.
    @Test func anIncompleteReadWithoutWindowsStartsNothing() {
        #expect(!started([], focused: nil, isComplete: false).isActive)
        #expect(!started(["a"], focused: nil, minimised: ["a"], include: false, isComplete: false).isActive)
        #expect(selected(started(["a", "b"], focused: "a", isComplete: false)) == "b")
    }

    @Test func aSwitchAfterTheMessageIsAnOrdinaryOne() {
        var state = started([], focused: nil)
        #expect(state.tick(now: 0, optionDown: false, frontmostPID: 1) == .showPanel)
        #expect(state.tick(now: messageTime, optionDown: false, frontmostPID: 1) == .cancel)
        let began = state.begin(
            pid: 1, windows: ["a", "b"], focused: "a", direction: .next, includeMinimised: true, now: 5,
            isMinimised: { _ in false })
        #expect(began)
        #expect(state.tick(now: 5.1, optionDown: true, frontmostPID: 1) == .none)
        #expect(state.tick(now: 5.12, optionDown: false, frontmostPID: 1) == .commit("b"))
    }

    // MARK: Pointer

    private let slop = Design.Panel.pointerSlop

    /// Five windows with "a" as the current one and "b" selected. The pointer rests at 0, 0.
    private func shown() -> State {
        var state = started(["a", "b", "c", "d", "e"], focused: "a")
        #expect(state.tick(now: 0.2, optionDown: true, frontmostPID: 1) == .showPanel)
        state.panelOpened(pointer: .zero)
        return state
    }

    @Test func thePointerSelectsOnlyAfterItMovedFurtherThanTheSlop() {
        var state = shown()
        for x in [0, slop / 2, slop] {
            let changed = state.point(at: 3, location: CGPoint(x: x, y: 0))
            #expect(!changed)
            #expect(selected(state) == "b")
        }
        let changed = state.point(at: 3, location: CGPoint(x: slop + 1, y: 0))
        #expect(changed)
        #expect(selected(state) == "d")
        #expect(state.tick(now: 1, optionDown: false, frontmostPID: 1) == .commit("d"))
    }

    /// The slop is for starting. After it, each row reacts at once.
    @Test func aMovingPointerSelectsEveryRowItReaches() {
        var state = shown()
        var visited: [String?] = []
        for (step, row) in [2, 3, 4].enumerated() {
            _ = state.point(at: row, location: CGPoint(x: slop + 1, y: CGFloat(step)))
            visited.append(selected(state))
        }
        #expect(visited == ["c", "d", "e"])
    }

    @Test(arguments: [Direction.next, .previous])
    func theKeysMoveOnFromThePointersRowAndWinUntilItMovesAgain(direction: Direction) {
        var state = shown()
        let resting = CGPoint(x: 0, y: 100)
        _ = state.point(at: 2, location: resting)
        state.move(direction)
        let expected = direction == .next ? "d" : "b"
        #expect(selected(state) == expected)

        for y in [100, 100 + slop] {
            let changed = state.point(at: 2, location: CGPoint(x: 0, y: y))
            #expect(!changed)
            #expect(selected(state) == expected)
        }
        let changed = state.point(at: 2, location: CGPoint(x: 0, y: 101 + slop))
        #expect(changed)
        #expect(selected(state) == "c")
    }

    @Test func scrollingUnderARestingPointerSelectsNothing() {
        var state = shown()
        _ = state.point(at: 2, location: CGPoint(x: 0, y: 100))
        state.listScrolled()
        let changed = state.point(at: 4, location: CGPoint(x: 0, y: 100 + slop))
        #expect(!changed)
        #expect(selected(state) == "c")
        let moved = state.point(at: 4, location: CGPoint(x: 0, y: 101 + slop))
        #expect(moved)
        #expect(selected(state) == "e")
    }

    @Test func leavingTheRowsKeepsTheSelection() {
        var state = shown()
        _ = state.point(at: 3, location: CGPoint(x: 0, y: 100))
        for row in [nil, -1, 5] {
            let changed = state.point(at: row, location: CGPoint(x: 0, y: 300))
            #expect(!changed)
            #expect(selected(state) == "d")
        }
    }

    /// The old panel can still be fading out under the pointer when the next switch starts.
    @Test func thePointerCountsOnlyWhileThePanelIsShown() {
        var state = shown()
        _ = state.point(at: 3, location: CGPoint(x: 0, y: 100))
        state.cancel()
        let afterEnd = state.point(at: 2, location: CGPoint(x: 0, y: 200))
        #expect(!afterEnd)

        let began = state.begin(
            pid: 1, windows: ["a", "b", "c"], focused: "a", direction: .next,
            includeMinimised: true, now: 5, isMinimised: { _ in false })
        #expect(began)
        let beforeShown = state.point(at: 2, location: CGPoint(x: 0, y: 300))
        #expect(!beforeShown)
        #expect(selected(state) == "b")
    }

    // MARK: Lifecycle

    @Test func quickTapCommitsWithoutShowingThePanel() {
        var state = started(["a", "b"], focused: "a")
        #expect(state.tick(now: 0.01, optionDown: true, frontmostPID: 1) == .none)
        #expect(state.tick(now: 0.05, optionDown: false, frontmostPID: 1) == .commit("b"))
        #expect(!state.isActive)
    }

    /// The first tick may come late, after both the delay and the release.
    @Test func releaseWinsOverShowing() {
        var state = started(["a", "b"], focused: "a")
        #expect(state.tick(now: 1, optionDown: false, frontmostPID: 1) == .commit("b"))
    }

    @Test func panelIsShownOnceThenReleaseCommitsTheSelection() {
        var state = started(["a", "b", "c"], focused: "a")
        #expect(state.tick(now: 0.2, optionDown: true, frontmostPID: 1) == .showPanel)
        #expect(state.tick(now: 0.3, optionDown: true, frontmostPID: 1) == .none)
        state.move(.next)
        #expect(state.tick(now: 0.4, optionDown: false, frontmostPID: 1) == .commit("c"))
    }

    @Test func cancelEndsTheSwitchWithoutCommitting() {
        var state = started(["a", "b"], focused: "a")
        state.cancel()
        #expect(!state.isActive)
        #expect(state.windows.isEmpty)
        #expect(state.tick(now: 1, optionDown: false, frontmostPID: 1) == .none)
        #expect(state.commit() == nil)
    }

    @Test(arguments: [nil, 2] as [pid_t?])
    func appGoneCancelsEvenWhenOptionIsReleased(frontmost: pid_t?) {
        var state = started(["a", "b"], focused: "a")
        #expect(state.tick(now: 1, optionDown: false, frontmostPID: frontmost) == .cancel)
        #expect(!state.isActive)
    }

    @Test func clickCommitsThatRowAndIgnoresInvalidRows() {
        var state = started(["a", "b", "c"], focused: "a")
        #expect(state.choose(-1) == .none)
        #expect(state.choose(3) == .none)
        #expect(state.isActive)
        #expect(state.choose(2) == .commit("c"))
        #expect(!state.isActive)
        #expect(state.choose(0) == .none)
    }

    @Test func canStartAgainAfterEnding() {
        var state = started(["a", "b"], focused: "a")
        #expect(state.tick(now: 0.2, optionDown: true, frontmostPID: 1) == .showPanel)
        #expect(state.commit() == "b")
        let began = state.begin(
            pid: 2, windows: ["x", "y"], focused: "x", direction: .next,
            includeMinimised: true, now: 10, isMinimised: { _ in false })
        #expect(began)
        #expect(state.tick(now: 10.2, optionDown: true, frontmostPID: 2) == .showPanel)
    }

    /// The gear can be pressed again while the panel fades out, and Option is released after it.
    @Test func openingTheSettingsCancelsTheSwitchAndCountsOnce() {
        var state = SwitchState<String>()
        let began = state.begin(
            pid: 1, windows: ["a", "b"], focused: "a", direction: .next,
            includeMinimised: true, now: 0, isMinimised: { _ in false })
        let shown = state.tick(now: 1, optionDown: true, frontmostPID: 1)
        #expect(began && shown == .showPanel)

        let opened = [state.openSettings(), state.openSettings()]
        #expect(opened == [true, false])
        #expect(!state.isActive)
        let released = state.tick(now: 2, optionDown: false, frontmostPID: 1)
        #expect(released == .none)
    }
}
