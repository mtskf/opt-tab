import OptTabCore
import Testing

/// How the guide is reached from the app.
struct GuideEntryTests {
    @Test func opensByItselfOnlyWithoutAnyAccess() {
        #expect(GuideEntry.opensByItself(hasAnyAccess: false))
        #expect(!GuideEntry.opensByItself(hasAnyAccess: true))
    }

    /// The guide tells people to look for it in the menu.
    @Test(arguments: [true, false], [true, false])
    func menuAlwaysHasTheGuide(isPerApp: Bool, hasAnyAccess: Bool) {
        let titles = GuideEntry.menuTitles(isPerApp: isPerApp, hasAnyAccess: hasAnyAccess)
        #expect(titles.first == "OptTab Guide…")
        // One permission for all apps has a status to show.
        let status = hasAnyAccess ? "Accessibility: Allowed" : "Accessibility: Not Allowed…"
        #expect(titles.dropFirst() == (isPerApp ? [] : [status]))
    }
}
