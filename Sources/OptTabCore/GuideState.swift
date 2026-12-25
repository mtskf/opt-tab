/// What the guide has to explain.
public enum GuideState: Equatable {
    /// No access at all, or an app that cannot be added on its own.
    case needsPermission
    /// Other apps are allowed, but not the one with this name.
    case needsApp(String)
    case ready

    /// The app the user tried to switch windows in.
    public struct App {
        let name: String
        let isAllowed: Bool
        let hasBundleID: Bool

        public init(name: String, isAllowed: Bool, hasBundleID: Bool) {
            self.name = name
            self.isAllowed = isAllowed
            self.hasBundleID = hasBundleID
        }
    }

    public static func current(hasAnyAccess: Bool, app: App?) -> GuideState {
        if let app {
            if app.isAllowed { return .ready }
            return hasAnyAccess && app.hasBundleID ? .needsApp(app.name) : .needsPermission
        }
        return hasAnyAccess ? .ready : .needsPermission
    }
}
