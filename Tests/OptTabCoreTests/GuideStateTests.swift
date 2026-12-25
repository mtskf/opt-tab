import OptTabCore
import Testing

struct GuideStateTests {
    private func app(isAllowed: Bool, hasBundleID: Bool = true, hasRefused: Bool = false) -> GuideState.App {
        .init(name: "Finder", isAllowed: isAllowed, hasBundleID: hasBundleID, hasRefused: hasRefused)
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
            == .needsAllApps("Finder"))
        #expect(GuideState.current(hasAnyAccess: false, app: app(isAllowed: false, hasBundleID: false))
            == .needsPermission)
    }

    /// The report of macOS is advisory: the app itself can still refuse.
    @Test func refusalIsNotReadyAlthoughMacOSReportsAccess() {
        #expect(GuideState.current(hasAnyAccess: true, app: app(isAllowed: true, hasRefused: true))
            == .refused("Finder"))
    }

    @Test func missingAccessIsExplainedBeforeARefusal() {
        #expect(GuideState.current(hasAnyAccess: true, app: app(isAllowed: false, hasRefused: true))
            == .needsApp("Finder"))
    }

    private let finder = Refusals.App(bundleID: "com.apple.finder", pid: 1)
    private let other = Refusals.App(bundleID: "com.example.other", pid: 2)

    @Test func refusalOutlastsRepeatedChecks() {
        var refusals = Refusals()
        refusals.add(finder)
        for _ in 1...3 { refusals.update(finder, isAllowed: true) }
        #expect(refusals.contains(finder))
        #expect(!refusals.contains(other))
    }

    @Test func refusalEndsOnlyWhenThatAppAnswers() {
        var refusals = Refusals()
        refusals.add(finder)
        refusals.remove(other)
        #expect(refusals.contains(finder))
        refusals.remove(finder)
        #expect(!refusals.contains(finder))
    }

    @Test func refusalEndsWhenThePermissionChanges() {
        var refusals = Refusals()
        refusals.add(finder)
        #expect(refusals.contains(finder))
        refusals.update(finder, isAllowed: false)
        refusals.update(finder, isAllowed: true)
        #expect(!refusals.contains(finder))
    }

    /// A restarted app has a new process, but the permission and the guide are about the app.
    @Test func refusalEndsWhenTheAppAnswersAfterARestart() {
        var refusals = Refusals()
        refusals.add(finder)
        let restarted = Refusals.App(bundleID: "com.apple.finder", pid: 3)
        #expect(refusals.contains(restarted))
        refusals.remove(restarted)
        #expect(!refusals.contains(finder))
    }

    @Test func appsWithoutBundleIdentifierAreToldApartByProcess() {
        var refusals = Refusals()
        refusals.add(.init(bundleID: nil, pid: 1))
        #expect(refusals.contains(.init(bundleID: nil, pid: 1)))
        #expect(!refusals.contains(.init(bundleID: nil, pid: 2)))
    }
}
