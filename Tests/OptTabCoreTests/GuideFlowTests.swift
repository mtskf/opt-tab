import OptTabCore
import Testing

/// The pages, buttons and closing of the guide, in the four cases it can open in or change to.
struct GuideFlowTests {
    private func buttons(_ flow: GuideFlow) -> [GuideFlow.Button?] {
        [flow.mainButton, flow.leadingButton, flow.trailingButton]
    }

    // MARK: Not allowed yet

    @Test func withoutPermissionThreeSlidesEndAtTheSettings() {
        var flow = GuideFlow(opening: .needsPermission)
        #expect(flow.slides == [.welcome, .choose, .permission])
        #expect(flow.page == .welcome)
        #expect(buttons(flow) == [.next, nil, .quit])
        flow.goForward()
        #expect(flow.page == .choose)
        #expect(buttons(flow) == [.next, .back, .quit])
        flow.goForward()
        #expect(flow.page == .permission)
        #expect(buttons(flow) == [.openSettings, .back, .quit])
        flow.goForward()
        #expect(flow.page == .permission)
        flow.goBack()
        flow.goBack()
        flow.goBack()
        #expect(flow.page == .welcome)
    }

    @Test func withoutPermissionTheGuideOnlyQuits() {
        var flow = GuideFlow(opening: .needsPermission)
        for _ in flow.slides {
            #expect(!flow.canClose)
            #expect(!flow.shouldClose(now: 1000))
            flow.goForward()
        }
    }

    @Test func repeatedChecksKeepThePage() {
        var flow = GuideFlow(opening: .needsPermission)
        flow.goForward()
        flow.update(.needsPermission, now: 1)
        #expect(flow.page == .choose)
        flow.reopen(with: .needsPermission)
        #expect(flow.page == .choose)
    }

    // MARK: Just allowed

    @Test(arguments: 0...2) func permissionOnAnySlideShowsReadyAndCloses(slide: Int) {
        var flow = GuideFlow(opening: .needsPermission)
        for _ in 0..<slide { flow.goForward() }
        flow.update(.ready, now: 10)
        #expect(flow.page == .ready)
        #expect(flow.slides.isEmpty)
        #expect(buttons(flow) == [nil, nil, nil])
        // Later checks do not start the time again.
        flow.update(.ready, now: 11)
        #expect(!flow.shouldClose(now: 11.9))
        #expect(flow.shouldClose(now: 12))
    }

    @Test func losingThePermissionAgainKeepsTheGuideOpen() {
        var flow = GuideFlow(opening: .needsPermission)
        flow.update(.ready, now: 10)
        flow.update(.needsPermission, now: 11)
        #expect(flow.page == .permission)
        #expect(!flow.shouldClose(now: 100))
    }

    // MARK: Opened when allowed

    @Test func whenAllowedTwoSlidesCanBeClosed() {
        var flow = GuideFlow(opening: .ready)
        #expect(flow.slides == [.welcome, .choose])
        #expect(buttons(flow) == [.next, nil, .close])
        #expect(flow.canClose)
        flow.goForward()
        #expect(flow.page == .choose)
        #expect(buttons(flow) == [.close, .back, nil])
        #expect(flow.canClose)
        flow.goForward()
        #expect(flow.page == .choose)
    }

    @Test func whenAllowedTheGuideStaysOpen() {
        var flow = GuideFlow(opening: .ready)
        flow.update(.ready, now: 1)
        #expect(flow.page == .welcome)
        #expect(!flow.shouldClose(now: 1000))
    }

    @Test func losingThePermissionAddsTheThirdSlide() {
        var flow = GuideFlow(opening: .ready)
        flow.goForward()
        flow.update(.needsPermission, now: 1)
        #expect(flow.page == .choose)
        #expect(flow.slides.count == 3)
        #expect(buttons(flow) == [.next, .back, .quit])
    }

    /// The user asked for the guide, so it must not disappear, also when it was about to.
    @Test func openingAgainWhenAllowedShowsTheSlides() {
        var flow = GuideFlow(opening: .needsPermission)
        flow.update(.ready, now: 10)
        flow.reopen(with: .ready)
        #expect(flow.page == .welcome)
        #expect(!flow.shouldClose(now: 1000))
    }

    /// Opened for another app, which is allowed: nothing was granted.
    @Test func openingForAnAllowedAppIsNotAGrant() {
        var flow = GuideFlow(opening: .needsApp("Finder"))
        flow.reopen(with: .ready)
        #expect(flow.page == .welcome)
        #expect(!flow.shouldClose(now: 1000))
    }

    // MARK: Above other windows

    private func afterOpeningSettings(_ state: GuideState = .needsPermission) -> GuideFlow {
        var flow = GuideFlow(opening: state)
        flow.openedSettings()
        return flow
    }

    @Test func staysOnTopUntilTheSettingsAreOpened() {
        var flow = GuideFlow(opening: .needsPermission)
        for _ in flow.slides {
            #expect(flow.isOnTop)
            flow.goForward()
        }
        flow.openedSettings()
        #expect(!flow.isOnTop)
        #expect(GuideFlow(opening: .ready).isOnTop)
        #expect(GuideFlow(opening: .needsApp("Finder")).isOnTop)
    }

    @Test func doesNotCoverTheSettingsWhileTheyAreInUse() {
        var flow = afterOpeningSettings()
        flow.update(.needsPermission, now: 1)
        flow.goBack()
        #expect(!flow.isOnTop)
        flow.update(.needsApp("Finder"), now: 2)
        #expect(!flow.isOnTop)
    }

    @Test(arguments: [GuideState.needsPermission, .needsApp("Finder"), .refused("Finder")])
    func returnsToTheTopWhenAllowed(state: GuideState) {
        var flow = afterOpeningSettings(state)
        flow.update(.ready, now: 1)
        #expect(flow.isOnTop)
    }

    @Test(arguments: [GuideState.needsPermission, .needsApp("Finder"), .ready])
    func returnsToTheTopWhenOpenedAgain(state: GuideState) {
        var flow = afterOpeningSettings()
        flow.goForward()
        flow.reopen(with: state)
        #expect(flow.isOnTop)
    }

    // MARK: A problem with one app

    /// OptTab works for other apps in all of these, so the guide must not only offer to quit it.
    @Test(arguments: [GuideState.needsApp("Finder"), .needsAllApps("Tool"), .refused("Finder")])
    func problemIsOnePageThatClosesWithoutQuitting(state: GuideState) {
        var flow = GuideFlow(opening: state)
        #expect(flow.page == .problem)
        #expect(flow.slides.isEmpty)
        #expect(buttons(flow) == [.openSettings, nil, .close])
        #expect(flow.canClose)
        #expect(!flow.shouldClose(now: 1000))
        flow.update(.ready, now: 1000)
        #expect(flow.page == .ready)
        #expect(!flow.shouldClose(now: 1001.9))
        #expect(flow.shouldClose(now: 1002))
    }

    @Test func problemReplacesASlide() {
        var flow = GuideFlow(opening: .needsPermission)
        flow.update(.needsApp("Finder"), now: 1)
        #expect(flow.page == .problem)
        flow.update(.needsPermission, now: 2)
        #expect(flow.page == .permission)
    }
}
