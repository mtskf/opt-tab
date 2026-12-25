import Foundation
import Testing
import OptTabCore

struct SwitchStateTests {
    private typealias State = SwitchState<String>

    /// Starts at time 0 for pid 1 with a 0.15 s show delay.
    private func started(
        _ windows: [String], focused: String?, _ direction: Direction = .next,
        minimised: Set<String> = [], include: Bool = true
    ) -> State {
        var state = State(showDelay: 0.15)
        let began = state.begin(
            pid: 1, windows: windows, focused: focused, direction: direction,
            includeMinimised: include, now: 0, isMinimised: minimised.contains)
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

    @Test func movingWrapsBothWays() {
        var state = started(["a", "b", "c"], focused: "a")
        var visited: [String?] = []
        for _ in 0..<3 { state.move(.next); visited.append(selected(state)) }
        #expect(visited == ["c", "a", "b"])
        visited = []
        for _ in 0..<3 { state.move(.previous); visited.append(selected(state)) }
        #expect(visited == ["a", "c", "b"])
    }

    @Test func nothingToSwitchTo() {
        #expect(!started([], focused: nil).isActive)
        #expect(!started(["a"], focused: "a").isActive)
        #expect(!started(["a"], focused: nil).isActive)
    }

    @Test func onlyMinimisedWindowIsSelected() {
        #expect(selected(started(["a"], focused: nil, minimised: ["a"])) == "a")
        #expect(selected(started(["a"], focused: "a", .previous, minimised: ["a"])) == "a")
    }

    @Test func minimisedWindowsAreLeftOutWhenTheSettingIsOff() {
        let state = started(["a", "b", "c"], focused: "a", minimised: ["b"], include: false)
        #expect(state.windows == ["a", "c"])
        #expect(!started(["a", "b"], focused: "a", minimised: ["b"], include: false).isActive)
        #expect(!started(["a"], focused: nil, minimised: ["a"], include: false).isActive)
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
        #expect(state.choose(-1) == nil)
        #expect(state.choose(3) == nil)
        #expect(state.isActive)
        #expect(state.choose(2) == "c")
        #expect(!state.isActive)
        #expect(state.choose(0) == nil)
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
