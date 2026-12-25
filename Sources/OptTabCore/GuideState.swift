import Darwin

/// What the guide has to explain.
public enum GuideState: Equatable {
    /// No access at all.
    case needsPermission
    /// Other apps are allowed, but not the one with this name.
    case needsApp(String)
    /// Other apps are allowed, but the one with this name cannot be added on its own.
    case needsAllApps(String)
    /// macOS reports access, but the app with this name refused a request.
    case refused(String)
    case ready

    /// The app the user tried to switch windows in.
    public struct App {
        let name: String
        let isAllowed: Bool
        let hasBundleID: Bool
        let hasRefused: Bool

        public init(name: String, isAllowed: Bool, hasBundleID: Bool, hasRefused: Bool) {
            self.name = name
            self.isAllowed = isAllowed
            self.hasBundleID = hasBundleID
            self.hasRefused = hasRefused
        }
    }

    public static func current(hasAnyAccess: Bool, app: App?) -> GuideState {
        if let app {
            if app.isAllowed { return app.hasRefused ? .refused(app.name) : .ready }
            guard hasAnyAccess else { return .needsPermission }
            return app.hasBundleID ? .needsApp(app.name) : .needsAllApps(app.name)
        }
        return hasAnyAccess ? .ready : .needsPermission
    }
}

/// The apps that refused a request although macOS reported access. The report is only advisory, so
/// asking macOS again cannot show this; it has to be remembered.
public struct Refusals {
    /// The bundle identifier, so that a restarted app is still the same one, as it is for the
    /// permission. An app without one is known only by its process.
    public struct App: Hashable {
        private let bundleID: String?
        private let pid: pid_t?

        public init(bundleID: String?, pid: pid_t) {
            self.bundleID = bundleID
            self.pid = bundleID == nil ? pid : nil
        }
    }

    private var apps: Set<App> = []

    public init() {}

    public mutating func add(_ app: App) { apps.insert(app) }

    /// Call when the app answered a request.
    public mutating func remove(_ app: App) { apps.remove(app) }

    /// Call with what macOS reports now. Without access the refusal is explained, and it is
    /// forgotten: the permission granted next is a new one. A change that nobody passes here is
    /// missed; then the refusal lasts until the app answers.
    public mutating func update(_ app: App, isAllowed: Bool) {
        if !isAllowed { remove(app) }
    }

    public func contains(_ app: App) -> Bool { apps.contains(app) }
}
