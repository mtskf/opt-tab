import AppKit

/// Light or dark, in the order of System Settings. The raw values are stored.
enum Appearance: String, CaseIterable {
    case auto, light, dark

    /// The English text, which is the key of the translations.
    var title: String {
        switch self {
        case .auto: "Auto"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// Nil follows the system.
    var system: NSAppearance? {
        switch self {
        case .auto: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// The only data this app stores. macOS itself also remembers whether the menu bar icon is visible.
enum SettingsStore {
    /// Replaced only in the tests, so that they do not touch real settings.
    nonisolated(unsafe) static var defaults = UserDefaults.standard

    private static let includeMinimisedKey = "includeMinimised"
    private static let showsIconKey = "showsMenuBarIcon"
    private static let appearanceKey = "appearance"

    static var includeMinimised: Bool {
        get { isOn(includeMinimisedKey) }
        set { defaults.set(newValue, forKey: includeMinimisedKey) }
    }

    static var showsIcon: Bool {
        get { isOn(showsIconKey) }
        set { defaults.set(newValue, forKey: showsIconKey) }
    }

    /// Follows the system until another one is chosen, and if the stored value is unknown.
    static var appearance: Appearance {
        get { defaults.string(forKey: appearanceKey).flatMap(Appearance.init) ?? .auto }
        set { defaults.set(newValue.rawValue, forKey: appearanceKey) }
    }

    /// Including minimised windows and showing the icon are on until they are turned off.
    private static func isOn(_ key: String) -> Bool {
        defaults.object(forKey: key) as? Bool ?? true
    }
}
