import Foundation

/// Decides what a switch does about the permission for its app. Pure; the system calls are
/// made by the caller.
public struct AccessGate {
    public enum Decision: Equatable {
        case allowed
        /// Ask macOS about this app. `again` is true if an earlier question did not lead to access.
        case ask(bundleID: String, again: Bool)
        /// The user is probably still answering.
        case wait
        /// macOS cannot be asked about this app.
        case unavailable
    }

    /// While a question is likely to be open, further presses do not ask again.
    public static let waitingTime: TimeInterval = 10
    private var askedAt: [String: TimeInterval] = [:]

    public init() {}

    /// `bundleID` is nil for an app that has none. `canAsk` is false for system agents, such as
    /// the one that shows the macOS question itself.
    public mutating func decide(
        bundleID: String?, canAsk: Bool, isAllowed: Bool, now: TimeInterval
    ) -> Decision {
        if isAllowed {
            if let bundleID { askedAt[bundleID] = nil }
            return .allowed
        }
        func isRecent(_ time: TimeInterval) -> Bool { now - time < Self.waitingTime }
        guard let bundleID, canAsk else {
            return askedAt.values.contains(where: isRecent) ? .wait : .unavailable
        }
        let last = askedAt[bundleID]
        if let last, isRecent(last) { return .wait }
        askedAt[bundleID] = now
        return .ask(bundleID: bundleID, again: last != nil)
    }
}
