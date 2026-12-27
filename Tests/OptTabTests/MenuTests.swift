import AppKit
import OptTabCore
import Testing
@testable import OptTab

/// The settings in the menu and the menu bar icon, with settings of their own and no real icon.
@MainActor
@Suite(.serialized)
final class MenuTests {
    private let suite = "local.opttab.tests.\(UUID().uuidString)"
    private let app = AppDelegate()
    private var iconShown: [Bool] = []

    init() throws {
        SettingsStore.defaults = try #require(UserDefaults(suiteName: suite))
        app.showIcon = { [weak self] in self?.iconShown.append($0) }
    }

    deinit {
        SettingsStore.defaults.removePersistentDomain(forName: suite)
        SettingsStore.defaults = .standard
    }

    private func menu() -> NSMenu {
        let menu = NSMenu()
        app.menuNeedsUpdate(menu)
        return menu
    }

    private func item(_ title: String) throws -> NSMenuItem {
        try #require(menu().items.first { $0.title == title })
    }

    private func choose(_ title: String) throws {
        let item = try item(title)
        let target = try #require(item.target as? NSObject), action = try #require(item.action)
        target.perform(action)
    }

    @Test func theIconSettingIsUnderTheMinimisedOneAndOnAtFirst() throws {
        let titles = menu().items.map(\.title)
        let minimised = try #require(titles.firstIndex(of: "Include Minimised Windows"))
        #expect(titles[minimised + 1] == "Show Icon in Menu Bar")
        #expect(try item("Show Icon in Menu Bar").state == .on)
        #expect(!titles.contains { $0.contains("⇥") })
    }

    @Test func choosingTheIconSettingHidesAndShowsTheIconAndIsStored() throws {
        try choose("Show Icon in Menu Bar")
        #expect(iconShown == [false])
        #expect(try item("Show Icon in Menu Bar").state == .off)
        // Read as another start of the app would.
        #expect(UserDefaults(suiteName: suite)?.object(forKey: "showsMenuBarIcon") as? Bool == false)
        #expect(SettingsStore.includeMinimised)

        try choose("Show Icon in Menu Bar")
        #expect(iconShown == [false, true])
        #expect(try item("Show Icon in Menu Bar").state == .on)
    }

    @Test func openingTheAppAgainBringsBackAHiddenIconOnce() throws {
        app.reopen(hasAnyAccess: true)
        #expect(iconShown.isEmpty)
        try choose("Show Icon in Menu Bar")
        app.reopen(hasAnyAccess: true)
        app.reopen(hasAnyAccess: true)
        #expect(iconShown == [false, true])
        #expect(try item("Show Icon in Menu Bar").state == .on)
    }

    /// The titles of the appearance submenu, and those with a check mark.
    private func appearances() throws -> (all: [String], checked: [String]) {
        let items = try #require(try item("Appearance").submenu).items
        return (items.map(\.title), items.filter { $0.state == .on }.map(\.title))
    }

    /// The first step of a launch, which AppKit runs before the app shows anything.
    private func start(_ app: AppDelegate) {
        let delegate: any NSApplicationDelegate = app
        delegate.applicationWillFinishLaunching?(
            Notification(name: NSApplication.willFinishLaunchingNotification))
    }

    /// A missing translation silently falls back to English.
    @Test(arguments: [
        ("ja", "外観モード", ["自動", "ライト", "ダーク"]), ("zh-Hans", "外观", ["自动", "浅色", "深色"]),
    ])
    func theAppearancesAreTranslated(language: String, title: String, choices: [String]) throws {
        let original = L10n.bundle
        defer { L10n.bundle = original }
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Resources/\(language).lproj").standardizedFileURL
        L10n.bundle = try #require(Bundle(path: resources.path))
        #expect(try item(title).submenu?.items.map(\.title) == choices)
    }

    @Test func theAppearanceIsUnderTheIconSettingAndAutoAtFirst() throws {
        let titles = menu().items.map(\.title)
        let icon = try #require(titles.firstIndex(of: "Show Icon in Menu Bar"))
        #expect(titles[icon + 1] == "Appearance")
        #expect(try appearances() == (["Auto", "Light", "Dark"], ["Auto"]))
    }

    @Test(arguments: [
        ("Light", "light", NSAppearance.Name.aqua), ("Dark", "dark", .darkAqua), ("Auto", "auto", nil),
    ])
    func choosingAnAppearanceAppliesAndStoresIt(
        title: String, stored: String, name: NSAppearance.Name?
    ) throws {
        // This is the real appearance of the test process. No other test runs before it is reset.
        let application = NSApplication.shared
        defer { application.appearance = nil }
        // Another one first, so that choosing has something to change.
        let other = title == "Dark" ? "Light" : "Dark"
        for title in [other, title] {
            let item = try #require(try item("Appearance").submenu?.item(withTitle: title))
            _ = try #require(item.target as? NSObject).perform(try #require(item.action), with: item)
        }
        #expect(application.appearance?.name == name)
        #expect(try appearances().checked == [title])
        #expect(UserDefaults(suiteName: suite)?.string(forKey: "appearance") == stored)

        // Another start of the app.
        application.appearance = nil
        start(AppDelegate())
        #expect(application.appearance?.name == name)
    }

    @Test(arguments: ["sepia", 1] as [any Sendable])
    func anUnknownStoredAppearanceIsAuto(value: any Sendable) throws {
        let application = NSApplication.shared
        defer { application.appearance = nil }
        SettingsStore.defaults.set(value, forKey: "appearance")
        application.appearance = NSAppearance(named: .darkAqua)
        start(app)
        #expect(application.appearance == nil)
        #expect(try appearances().checked == ["Auto"])
    }
}
