/// How the guide is reached: by itself, or from the menu.
public enum GuideEntry {
    /// When OptTab is opened, for the first time or again from Finder or Spotlight. Someone who already
    /// allowed it opens the guide from the menu.
    public static func opensByItself(hasAnyAccess: Bool) -> Bool { !hasAnyAccess }

    /// The menu items that open the guide, as keys for `L10n`. Before macOS 27.3 there is one
    /// permission for all apps, so its status is shown too.
    public static func menuTitles(isPerApp: Bool, hasAnyAccess: Bool) -> [String] {
        let guide = "OptTab Guide…"
        if isPerApp { return [guide] }
        return [guide, hasAnyAccess ? "Accessibility: Allowed" : "Accessibility: Not Allowed…"]
    }
}
