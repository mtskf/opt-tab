import AppKit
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
}
