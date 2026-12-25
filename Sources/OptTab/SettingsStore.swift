import Foundation

/// The only data this app stores. macOS itself also remembers whether the menu bar icon is visible.
enum SettingsStore {
    /// Replaced only in the tests, so that they do not touch real settings.
    nonisolated(unsafe) static var defaults = UserDefaults.standard

    private static let includeMinimisedKey = "includeMinimised"
    private static let showsIconKey = "showsMenuBarIcon"

    static var includeMinimised: Bool {
        get { isOn(includeMinimisedKey) }
        set { defaults.set(newValue, forKey: includeMinimisedKey) }
    }

    static var showsIcon: Bool {
        get { isOn(showsIconKey) }
        set { defaults.set(newValue, forKey: showsIconKey) }
    }

    /// Every setting is on until it is turned off.
    private static func isOn(_ key: String) -> Bool {
        defaults.object(forKey: key) as? Bool ?? true
    }
}
