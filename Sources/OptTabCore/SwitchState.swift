import Foundation

public enum Direction {
    case next, previous
}

/// Pure state of one window switch: a frozen window list and the selected window.
///
/// The list is read once when the switch starts, because the live accessibility order
/// follows focus and would shift under the selection.
public struct SwitchState<Window: Equatable> {
    public enum Action: Equatable {
        case none
        case showPanel
        case commit(Window)
        case cancel
    }

    public private(set) var windows: [Window] = []
    public private(set) var selectedIndex = 0
    /// Whether the first window is the one the user is on. False when that window is not in the list.
    public private(set) var hasCurrent = false
    /// The app has no window to show, and the panel says so. Nothing can be selected then.
    private var hasNoWindows = false
    /// The app that the windows are from.
    public private(set) var pid: pid_t = 0
    private var startedAt: TimeInterval = 0
    private var isShown = false
    private var shownAt: TimeInterval = 0
    /// One window that is already in sight, so that there is nothing to switch to.
    private var isSingleOpenWindow = false
    /// Where the pointer was last seen, in the coordinates that the panel reports.
    private var pointer = CGPoint.zero
    /// Where the pointer was when the panel opened, the list scrolled or a key moved the selection. Nil
    /// once it has moved away from there and selects rows.
    private var pointerRest: CGPoint?
    private let showDelay: TimeInterval

    public var isActive: Bool { !windows.isEmpty || hasNoWindows }

    /// `showDelay` keeps a quick tap from flashing the panel.
    public init(showDelay: TimeInterval = 0.15) {
        self.showDelay = showDelay
    }

    /// Starts a switch. Without a window to show, the switch only says so. But if `isComplete` is false, some
    /// windows could not be read and may exist: then this returns false and stays inactive.
    /// The order is the current window, the other open ones on this Space, those in full screen or on another
    /// Space, then the minimised ones, each group as in `live`.
    /// `behind` is the main window while the user is on something that is not in the list, such as a
    /// dialog. It counts as the current one, so that the switch goes past it, unless it is the only one:
    /// then it is where the user can go.
    public mutating func begin(
        pid: pid_t, windows live: [Window], focused: Window?, behind: Window? = nil,
        isComplete: Bool = true, direction: Direction, includeMinimised: Bool, now: TimeInterval,
        isMinimised: (Window) -> Bool, isFullScreen: (Window) -> Bool = { _ in false },
        isOnOtherSpace: (Window) -> Bool = { _ in false }
    ) -> Bool {
        cancel()
        // Minimised windows go last, so that a quick tap does not restore one while another window is open.
        let open = live.filter { !isMinimised($0) }
        func isAway(_ window: Window) -> Bool { isFullScreen(window) || isOnOtherSpace(window) }
        var candidates = open.filter { !isAway($0) } + open.filter(isAway)
        if includeMinimised { candidates += live.filter(isMinimised) }
        self.pid = pid
        startedAt = now
        isShown = false
        guard !candidates.isEmpty else {
            hasNoWindows = isComplete
            return isComplete
        }
        isSingleOpenWindow = candidates.count == 1 && !isMinimised(candidates[0])
            && !isOnOtherSpace(candidates[0])

        // A minimised window is not the one the user is on, even if the app reports it.
        let current = focused ?? (candidates.count > 1 ? behind : nil)
        if let current, !isMinimised(current), let index = candidates.firstIndex(of: current) {
            candidates.insert(candidates.remove(at: index), at: 0)
            hasCurrent = true
        }
        windows = candidates
        switch direction {
        case .next: selectedIndex = hasCurrent && candidates.count > 1 ? 1 : 0
        case .previous: selectedIndex = candidates.count - 1
        }
        return true
    }

    public mutating func move(_ direction: Direction) {
        guard !windows.isEmpty else { return }
        let step = direction == .next ? 1 : windows.count - 1
        selectedIndex = (selectedIndex + step) % windows.count
        // The last input wins: the row under a resting pointer does not take the selection back.
        pointerRest = pointer
    }

    /// The row that happens to be under the pointer when the panel opens is not selected.
    public mutating func panelOpened(pointer location: CGPoint) {
        pointer = location
        pointerRest = location
    }

    /// Neither is a row that scrolls under the pointer.
    public mutating func listScrolled() {
        pointerRest = pointer
    }

    /// The pointer was seen at `location`, over the row `index` or none. Returns whether that changed the
    /// selection. Small movements of a resting pointer are ignored.
    public mutating func point(at index: Int?, location: CGPoint) -> Bool {
        guard isActive, isShown else { return false }
        pointer = location
        if let rest = pointerRest {
            let distance = hypot(location.x - rest.x, location.y - rest.y)
            guard distance > Design.Panel.pointerSlop else { return false }
            pointerRest = nil
        }
        guard let index, windows.indices.contains(index), index != selectedIndex else { return false }
        selectedIndex = index
        return true
    }

    /// Selects a clicked window and ends the switch.
    public mutating func choose(_ index: Int) -> Action {
        guard windows.indices.contains(index) else { return .none }
        selectedIndex = index
        return end()
    }

    private mutating func end() -> Action {
        commit().map(Action.commit) ?? .cancel
    }

    /// Ends the switch without changing the window. False if it had already ended, so that a press on the gear
    /// while the panel fades out, for example after Esc, does not open the settings.
    public mutating func openSettings() -> Bool {
        guard isActive else { return false }
        cancel()
        return true
    }

    /// Ends the switch and returns the window to switch to. Nil if there is nothing to do: with one open
    /// window, a quick tap changes nothing, and neither does choosing the window the user is on.
    public mutating func commit() -> Window? {
        guard isActive else { return nil }
        defer { cancel() }
        if hasNoWindows { return nil }
        if isSingleOpenWindow, !isShown || hasCurrent { return nil }
        return windows[selectedIndex]
    }

    public mutating func cancel() {
        windows = []
        selectedIndex = 0
        hasCurrent = false
        hasNoWindows = false
    }

    /// Called repeatedly while active with the current system state, so that a missed
    /// event can never leave the panel open.
    public mutating func tick(now: TimeInterval, optionDown: Bool, frontmostPID: pid_t?) -> Action {
        guard isActive else { return .none }
        guard frontmostPID == pid else {
            cancel()
            return .cancel
        }
        // Without windows, a quick tap shows the panel too, so there is no reason to wait. It then stays long
        // enough to read, also when Option is already up.
        let keepsOpen = hasNoWindows && (!isShown || now - shownAt < Design.Panel.noWindowsDuration)
        if !optionDown, !keepsOpen {
            return end()
        }
        if !isShown, hasNoWindows || now - startedAt >= showDelay {
            isShown = true
            shownAt = now
            return .showPanel
        }
        return .none
    }
}
