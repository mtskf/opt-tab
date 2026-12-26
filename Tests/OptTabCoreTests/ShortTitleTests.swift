import Testing
@testable import OptTabCore

/// The formats are those that the apps really used, except where a test says otherwise.
struct ShortTitleTests {
    private let chrome = "com.google.Chrome"

    /// The whole texts of the rows, as VoiceOver reads them.
    private func short(_ titles: [String], _ appName: String, _ bundleID: String? = nil) -> [String] {
        ShortTitle.list(of: titles, appName: appName, bundleID: bundleID).map { $0.page + $0.incognito + $0.ending }
    }

    private func chrome(_ titles: String...) -> [String] { short(titles, "Google Chrome", chrome) }
    private func safari(_ titles: String...) -> [String] { short(titles, "Safari", "com.apple.Safari") }

    // MARK: Any app

    @Test(arguments: ["Plan - Editor", "Plan – Editor", "Plan — Editor", "Plan - Editor 1.16.2", "Plan - Editor 2"])
    func theAppNameAtTheEndGoesWithItsVersion(title: String) {
        #expect(short([title], "Editor") == ["Plan"])
    }

    @Test func onlyTheLastAppNameGoes() {
        #expect(short(["Plan - Editor - Notes - Editor"], "Editor") == ["Plan - Editor - Notes"])
    }

    @Test func theAppNameAtTheStartGoesOnlyBeforeAnEmDash() {
        #expect(short(["cmux — opt-tab", "cmux — a — b"], "cmux") == ["opt-tab", "a — b"])
        #expect(short(["cmux - a", "cmux – a", "cmux: a"], "cmux") == ["cmux - a", "cmux – a", "cmux: a"])
    }

    @Test func aTitleLosesTheAppNameAtOneEndOnly() {
        #expect(short(["Editor — Plan - Editor"], "Editor") == ["Editor — Plan"])
    }

    /// Characters that mean something in a pattern.
    @Test func theAppNameIsTakenLiterally() {
        #expect(short(["Plan - C++ (x.y)", "Plan - C++ (xzy)"], "C++ (x.y)") == ["Plan", "Plan - C++ (xzy)"])
    }

    @Test(arguments: [
        "", " ", "Editor", " - Editor", "  - Editor", "Editor — ", "Plan-Editor", "Plan - editor", "Plan - Editors",
        "Plan - My Editor", "2026 - Budget", "Plan - Editor beta", "Plan - Editor (old)", "Plan - Editor - Notes",
        "Plan – 1 page", "Plan [Compatibility Mode]",
    ])
    func otherTitlesStay(title: String) {
        #expect(short([title], "Editor") == [title])
    }

    @Test func withoutAnAppNameNothingChanges() {
        #expect(short(["Plan - ", " — Plan"], "") == ["Plan - ", " — Plan"])
        #expect(short(["Me — a", "Me — b"], "", "com.apple.Safari") == ["Me — a", "Me — b"])
    }

    // MARK: Chrome and its relatives

    @Test func aProfileThatAllWindowsShareGoes() {
        #expect(chrome("a - Google Chrome – Anna") == ["a"])
        #expect(chrome("a - Google Chrome – Anna", "b - Google Chrome – Anna") == ["a", "b"])
        // A format that Chrome has among its texts.
        #expect(chrome("a - Google Chrome - Anna") == ["a"])
    }

    @Test func theSameProfileAfterAnotherDashIsStillTheSame() {
        #expect(chrome("a - Google Chrome – Anna", "b - Google Chrome - Anna") == ["a", "b"])
    }

    @Test(arguments: [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.dev", "com.google.Chrome.canary",
        "com.microsoft.edgemac", "com.microsoft.edgemac.Beta", "com.microsoft.edgemac.Dev",
        "com.microsoft.edgemac.Canary",
    ])
    func everyReleaseChannelHasProfiles(bundleID: String) {
        #expect(short(["a - Browser – Anna"], "Browser", bundleID) == ["a"])
    }

    /// The last one is a web app that Chrome installed.
    @Test(arguments: [nil, "com.apple.Safari", "com.google.Chrome.app.abc"])
    func otherAppsHaveNoProfileAfterTheirName(bundleID: String?) {
        #expect(short(["a - Browser – Anna"], "Browser", bundleID) == ["a - Browser – Anna"])
    }

    @Test func differentProfilesStay() {
        #expect(chrome("a - Google Chrome – Anna", "b - Google Chrome – Person 1")
            == ["a – Anna", "b – Person 1"])
        #expect(short(["a - Microsoft Edge", "b - Microsoft Edge - Profile 2"], "Microsoft Edge", "com.microsoft.edgemac")
            == ["a", "b - Profile 2"])
    }

    @Test(arguments: ["b - Google Chrome", "b - Google Chrome (Incognito)"])
    func aProfileStaysNextToAWindowWithoutOne(other: String) {
        #expect(chrome("a - Google Chrome – Anna", other)[0] == "a – Anna")
    }

    /// One that could not be read, and one from the Window menu, where Chrome names neither itself nor the profile.
    @Test(arguments: ["", "Mail"])
    func anUnknownProfileDoesNotCountAsAnotherOne(other: String) {
        #expect(chrome("a - Google Chrome – Anna", other) == ["a", other])
        #expect(chrome("a - Google Chrome – Anna", other, "b - Google Chrome – Work")
            == ["a – Anna", other, "b – Work"])
    }

    /// The Japanese ones are among Chrome's texts, but were not seen in a window.
    @Test(arguments: [
        ("a - Google Chrome (Incognito)", "a (Incognito)"), ("a - Google Chrome (Guest)", "a (Guest)"),
        ("a - Google Chrome（シークレット モード）", "a（シークレット モード）"),
        ("a - オーディオ再生中です - Google Chrome – Anna", "a - オーディオ再生中です"),
    ])
    func whatTellsMoreAboutTheWindowStays(title: String, expected: String) {
        #expect(chrome(title) == [expected])
    }

    @Test func aPageThatNamesTheBrowserKeepsItsName() {
        #expect(chrome("Get Google Chrome - Google Chrome - Google Chrome – Me") == ["Get Google Chrome - Google Chrome"])
        #expect(chrome(" - Google Chrome – Me") == [" - Google Chrome – Me"])
    }

    @Test(arguments: [
        ("com.google.Chrome", " (Incognito)"), ("com.google.Chrome", "（シークレット モード）"),
        ("com.google.Chrome", " (シークレット モード)"), ("com.microsoft.edgemac", " (InPrivate)"),
    ])
    func theMarkOfAPrivateWindowIsKeptApart(bundleID: String, mark: String) {
        let titles = ["a - Browser\(mark)", "b - Browser\(mark) – Anna", "c - Browser – Work"]
        #expect(ShortTitle.list(of: titles, appName: "Browser", bundleID: bundleID) == [
            .init(page: "a", incognito: mark), .init(page: "b", incognito: mark, ending: " – Anna"),
            .init(page: "c", ending: " – Work"),
        ])
    }

    @Test(arguments: [" (Guest)", " (Privat)", " (incognito)", " (Not Incognito)", "（ゲスト）"])
    func otherMarksStayAsText(mark: String) {
        #expect(ShortTitle.list(of: ["a - Google Chrome\(mark)"], appName: "Google Chrome", bundleID: chrome)
            == [.init(page: "a", ending: mark)])
    }

    /// In another app, or as a part of the page's name.
    @Test(arguments: [
        (nil, "a - Browser (Incognito)"), ("com.apple.Safari", "a - Browser (Incognito)"),
        ("com.google.Chrome", "How to browse (Incognito)"),
    ] as [(String?, String)])
    func aTitleThatOnlyLooksPrivateDoesNotChange(bundleID: String?, title: String) {
        #expect(ShortTitle.list(of: [title], appName: "Browser", bundleID: bundleID) == [.init(page: title)])
    }

    @Test func onlyTheMarkAndTheProfileAreKeptApartFromThePage() {
        let titles = ["a - b - Google Chrome – Me", "c - Google Chrome (Incognito)", "d - Google Chrome"]
        #expect(ShortTitle.list(of: titles, appName: "Google Chrome", bundleID: chrome) == [
            .init(page: "a - b", ending: " – Me"), .init(page: "c", incognito: " (Incognito)"), .init(page: "d"),
        ])
    }

    // MARK: Safari

    @Test func aSafariProfileThatAllWindowsShareGoes() {
        #expect(safari("Personal — a", "Personal — b — c", "") == ["a", "b — c", ""])
    }

    @Test func aSafariProfileStaysIfItTellsWindowsApartOrMayBePartOfThePage() {
        for titles in [["Personal — a", "Work — b"], ["Personal — a", "b"], ["Personal — a"], ["Personal — a", ""]] {
            #expect(short(titles, "Safari", "com.apple.Safari") == titles)
        }
    }

    @Test func aSharedStartStaysInOtherApps() {
        #expect(short(["Personal — a", "Personal — b"], "Editor") == ["Personal — a", "Personal — b"])
    }

    @Test func pagesAboutSafariKeepTheirNames() {
        #expect(safari("Safari - Apple", "News - Safari - Apple Developer")
            == ["Safari - Apple", "News - Safari - Apple Developer"])
        #expect(safari("Me — Safari", "Me — Safari — Guide", "Me — ") == ["Safari", "Safari — Guide", "Me — "])
    }
}
