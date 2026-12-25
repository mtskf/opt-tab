import Foundation

/// Which page the guide shows, what its buttons do, whether it covers other windows, and when it
/// closes by itself.
public struct GuideFlow {
    public enum Page: Equatable {
        /// The slides: how to use the keys, how to read the panel, how to allow OptTab.
        case welcome, choose, permission
        /// Something about one app, which `state` tells. OptTab works in others.
        case problem
        /// The permission was just granted.
        case ready
    }

    public enum Button: Equatable {
        case next, back, openSettings, close, quit
    }

    /// How long the guide stays open after the permission was granted.
    public static let readyDuration: TimeInterval = 2

    public private(set) var state: GuideState
    public private(set) var page: Page
    /// Whether the guide stays above the windows of other apps.
    public private(set) var isOnTop = true
    private var closingTime: TimeInterval?

    public init(opening state: GuideState) {
        self.state = state
        switch state {
        case .needsPermission, .ready: page = .welcome
        case .needsApp, .needsAllApps, .refused: page = .problem
        }
    }

    /// The pages to step through. Empty for a page that stands alone.
    public var slides: [Page] {
        switch page {
        case .problem, .ready: []
        case .welcome, .choose, .permission:
            state == .ready ? [.welcome, .choose] : [.welcome, .choose, .permission]
        }
    }

    public var mainButton: Button? {
        switch page {
        case .welcome: .next
        case .choose: state == .ready ? .close : .next
        case .permission, .problem: .openSettings
        case .ready: nil
        }
    }

    public var leadingButton: Button? {
        page == .choose || page == .permission ? .back : nil
    }

    public var trailingButton: Button? {
        switch page {
        case .welcome, .choose, .permission:
            // Without the permission OptTab does nothing, so leaving the guide quits it.
            if state == .needsPermission { .quit } else { mainButton == .close ? nil : .close }
        case .problem: .close
        case .ready: nil
        }
    }

    /// Whether the user can close the guide without quitting OptTab.
    public var canClose: Bool { mainButton == .close || trailingButton == .close }

    public mutating func goForward() { step(by: 1) }
    public mutating func goBack() { step(by: -1) }

    private mutating func step(by offset: Int) {
        guard let index = slides.firstIndex(of: page), slides.indices.contains(index + offset)
        else { return }
        page = slides[index + offset]
    }

    /// Call when the user went to System Settings, which the guide must not cover from then on.
    public mutating func openedSettings() { isOnTop = false }

    /// Call with every check while the guide is open. Turning ready means that access was granted.
    public mutating func update(_ newState: GuideState, now: TimeInterval) {
        guard newState != state else { return }
        state = newState
        closingTime = nil
        switch newState {
        case .ready:
            page = .ready
            isOnTop = true
            closingTime = now + Self.readyDuration
        case .needsApp, .needsAllApps, .refused:
            page = .problem
        case .needsPermission:
            // The other pages were for someone who already knows how to use OptTab.
            if page == .problem || page == .ready { page = .permission }
        }
    }

    /// Call when the user asks for the guide while it is open, maybe for another app. Turning ready
    /// here grants nothing, and a guide that was asked for must not close by itself.
    public mutating func reopen(with newState: GuideState) {
        isOnTop = true
        if newState != state || page == .ready { self = GuideFlow(opening: newState) }
    }

    public func shouldClose(now: TimeInterval) -> Bool {
        closingTime.map { now >= $0 } ?? false
    }
}
