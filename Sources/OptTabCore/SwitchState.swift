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
    private var pid: pid_t = 0
    private var startedAt: TimeInterval = 0
    private var isShown = false
    private let showDelay: TimeInterval

    public var isActive: Bool { !windows.isEmpty }

    /// `showDelay` keeps a quick tap from flashing the panel.
    public init(showDelay: TimeInterval = 0.15) {
        self.showDelay = showDelay
    }

    /// Starts a switch. Returns false, and stays inactive, when there is nothing to switch to.
    public mutating func begin(
        pid: pid_t, windows live: [Window], focused: Window?, direction: Direction,
        includeMinimised: Bool, now: TimeInterval, isMinimised: (Window) -> Bool
    ) -> Bool {
        cancel()
        var candidates = includeMinimised ? live : live.filter { !isMinimised($0) }
        if candidates.count == 1, !isMinimised(candidates[0]) { return false }
        guard !candidates.isEmpty else { return false }

        // A minimised window is not the one the user is on, even if the app reports it.
        if let focused, !isMinimised(focused), let index = candidates.firstIndex(of: focused) {
            candidates.insert(candidates.remove(at: index), at: 0)
            hasCurrent = true
        }
        windows = candidates
        switch direction {
        case .next: selectedIndex = hasCurrent ? 1 : 0
        case .previous: selectedIndex = candidates.count - 1
        }
        self.pid = pid
        startedAt = now
        isShown = false
        return true
    }

    public mutating func move(_ direction: Direction) {
        guard isActive else { return }
        let step = direction == .next ? 1 : windows.count - 1
        selectedIndex = (selectedIndex + step) % windows.count
    }

    /// Selects a clicked window and ends the switch.
    public mutating func choose(_ index: Int) -> Window? {
        guard windows.indices.contains(index) else { return nil }
        selectedIndex = index
        return commit()
    }

    /// Ends the switch without changing the window. False if it had already ended, so that a second
    /// press while the panel fades out does not open the settings again.
    public mutating func openSettings() -> Bool {
        guard isActive else { return false }
        cancel()
        return true
    }

    /// Ends the switch and returns the selected window.
    public mutating func commit() -> Window? {
        guard isActive else { return nil }
        defer { cancel() }
        return windows[selectedIndex]
    }

    public mutating func cancel() {
        windows = []
        selectedIndex = 0
        hasCurrent = false
    }

    /// Called repeatedly while active with the current system state, so that a missed
    /// event can never leave the panel open.
    public mutating func tick(now: TimeInterval, optionDown: Bool, frontmostPID: pid_t?) -> Action {
        guard isActive else { return .none }
        guard frontmostPID == pid else {
            cancel()
            return .cancel
        }
        if !optionDown {
            return commit().map(Action.commit) ?? .none
        }
        if !isShown, now - startedAt >= showDelay {
            isShown = true
            return .showPanel
        }
        return .none
    }
}
