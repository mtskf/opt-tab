import OptTabCore
import Testing

struct GuideStateTests {
    private func app(isAllowed: Bool, hasBundleID: Bool = true) -> GuideState.App {
        .init(name: "Finder", isAllowed: isAllowed, hasBundleID: hasBundleID)
    }

    @Test func withoutAnyAccessTheGuideExplainsThePermission() {
        #expect(GuideState.current(hasAnyAccess: false, app: nil) == .needsPermission)
        #expect(GuideState.current(hasAnyAccess: false, app: app(isAllowed: false)) == .needsPermission)
    }

    @Test func missingAppIsNamedInsteadOfReportingReady() {
        #expect(GuideState.current(hasAnyAccess: true, app: app(isAllowed: false)) == .needsApp("Finder"))
    }

    @Test func readyWhenTheAppIsAllowedOrNoAppIsConcerned() {
        #expect(GuideState.current(hasAnyAccess: true, app: app(isAllowed: true)) == .ready)
        #expect(GuideState.current(hasAnyAccess: true, app: nil) == .ready)
    }

    /// macOS lists only apps with a bundle identifier, so this one needs access to all apps.
    @Test func appWithoutBundleIdentifierNeedsTheFullPermission() {
        #expect(GuideState.current(hasAnyAccess: true, app: app(isAllowed: false, hasBundleID: false))
            == .needsPermission)
    }
}
