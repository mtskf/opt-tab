/// What happens when OptTab is opened again, from Finder or Spotlight, while it runs.
public struct Reopening {
    public let opensGuide: Bool
    /// The way back to a hidden icon that always works: the gear needs a panel, and none opens
    /// when there is nothing to switch to, without access, or if the hotkeys could not be registered.
    public let restoresIcon: Bool

    public init(hasAnyAccess: Bool, showsIcon: Bool) {
        opensGuide = GuideEntry.opensByItself(hasAnyAccess: hasAnyAccess)
        restoresIcon = !showsIcon
    }
}
