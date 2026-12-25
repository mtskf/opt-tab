import Foundation

/// The only data this app stores.
enum SettingsStore {
    private static let includeMinimisedKey = "includeMinimised"

    static var includeMinimised: Bool {
        get { UserDefaults.standard.object(forKey: includeMinimisedKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: includeMinimisedKey) }
    }
}
