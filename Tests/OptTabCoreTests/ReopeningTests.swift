import OptTabCore
import Testing

/// Opening OptTab again while it runs.
struct ReopeningTests {
    @Test(arguments: [
        // access, icon shown, guide opens, icon comes back
        (true, true, false, false), (true, false, false, true),
        (false, true, true, false), (false, false, true, true),
    ])
    func bringsBackAHiddenIconAndOpensTheGuideOnlyWithoutAccess(
        hasAnyAccess: Bool, showsIcon: Bool, opensGuide: Bool, restoresIcon: Bool
    ) {
        let reopening = Reopening(hasAnyAccess: hasAnyAccess, showsIcon: showsIcon)
        #expect(reopening.opensGuide == opensGuide)
        #expect(reopening.restoresIcon == restoresIcon)
    }
}
