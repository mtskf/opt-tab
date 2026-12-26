import ApplicationServices
import Testing
@testable import OptTabCore

/// Reads an app with windows on several Spaces. The stand-in app answers as AppKit apps did on macOS 27.3:
/// it lists only the windows of this Space, while its Window menu and its focused window know the others.
struct OtherSpacesTests {
    private final class FakeApp {
        /// Windows by title that the app still has, whatever the Space.
        var windows: [String: AXUIElement] = [:]
        var here: [String] = []
        var focused: String?
        /// "✓a" or "◆a" for a marked item, "!a" for a command, "✓" for one without a title. Nil for an app without such a menu.
        var menu: [String]? { didSet { _ = menuBar() } }
        /// How long each request takes.
        var delay: TimeInterval = 0
        /// Whether the clock jumps after children were read and that answer was found to be in time.
        var jumpsAfterChildren = false
        /// Looks at the clock until it jumps.
        private var looksLeft: Int?
        /// Slower for these attributes.
        var delays: [String: TimeInterval] = [:]
        /// Menus without items, to the right of the Window menu.
        var emptyMenus = 0
        /// Requests for these get no value.
        var unreadable: Set<String> = []
        /// Requests for these never come back in time.
        var hanging: Set<String> = []
        /// Titles of windows and menu items that are of another process.
        var foreign: Set<String> = []
        /// How long finding out the process of one of those takes.
        var foreignDelay: TimeInterval = 0
        /// The process whose menu bar this is.
        var pid: pid_t = 1
        /// Runs once, after the title was read.
        var afterTitle: (title: String, action: () -> Void)?
        /// The title of the item that was pressed.
        private(set) var pressed: String?
        private(set) var requests: [String] = []
        /// The elements that got a request.
        private(set) var asked: Set<AXUIElement> = []
        /// Items by position. A reference to an item means its place in the menu, not the item: seen on macOS 27.3.
        private var places: [AXUIElement] = []
        private var attributes: [AXUIElement: [String: Any]] = [:]
        private var time: TimeInterval = 0
        private var lastPID: pid_t = 900_000

        func add(_ title: String, fullScreen: Bool = false, minimised: Bool = false,
                 subrole: String = kAXStandardWindowSubrole, tabs: [String] = []) {
            var all: [String: Any] = [
                kAXTitleAttribute: title, kAXMinimizedAttribute: minimised, "AXFullScreen": fullScreen,
                kAXSubroleAttribute: minimised ? kAXDialogSubrole : subrole, kAXMainAttribute: false,
            ]
            if !tabs.isEmpty {
                let front = tabs.firstIndex(of: title)
                let buttons = tabs.enumerated().map { index, tab in
                    element([kAXTitleAttribute: tab, kAXSubroleAttribute: "AXTabButton",
                             kAXValueAttribute: index == front ? 1 : 0])
                }
                all[kAXChildrenAttribute] = [
                    element([kAXRoleAttribute: kAXButtonRole]),
                    element([kAXRoleAttribute: kAXTabGroupRole, kAXChildrenAttribute: buttons]),
                ]
            }
            windows[title] = element(all)
        }

        /// Elements that are never sent a request; the process ids do not have to exist.
        private func element(_ values: [String: Any]) -> AXUIElement {
            lastPID += 1
            let new = AXUIElementCreateApplication(lastPID)
            attributes[new] = values
            return new
        }

        func rename(_ title: String, to new: String) {
            guard let window = windows.removeValue(forKey: title) else { return }
            windows[new] = window
            attributes[window]?[kAXTitleAttribute] = new
        }

        func close(_ title: String) {
            if let window = windows.removeValue(forKey: title) { attributes[window] = nil }
            here.removeAll { $0 == title }
        }

        /// In the order of a menu bar: an app menu, the Window menu, a Help menu.
        private func menuBar() -> AXUIElement {
            func menu(_ items: [AXUIElement]) -> AXUIElement {
                element([kAXChildrenAttribute: [element([kAXChildrenAttribute: items])]])
            }
            places.forEach { attributes[$0] = nil }
            let items = (self.menu ?? []).enumerated().map { place, text -> AXUIElement in
                if places.count == place { places.append(element([:])) }
                let isCommand = text.hasPrefix("!")
                let mark = ["✓", "◆"].first(where: text.hasPrefix)
                let title = mark == nil && !isCommand ? text : String(text.dropFirst())
                var values: [String: Any] = [
                    kAXIdentifierAttribute: isCommand ? "mergeAllWindows:" : "makeKeyAndOrderFront:",
                ]
                values[kAXTitleAttribute] = title.isEmpty ? nil : title
                values[kAXMenuItemMarkCharAttribute] = mark
                attributes[places[place]] = values
                return places[place]
            }
            return element([kAXChildrenAttribute: [
                menu([element([kAXTitleAttribute: "Quit"])]), menu(items), menu([element([:])]),
            ] + (0..<emptyMenus).map { _ in menu([]) }])
        }

        var reader: WindowCycler.Reader {
            .init(copy: { self.answer($0, $1) }, now: { self.look() }, press: {
                self.pressed = self.title($0)
                return .success
            }, pid: {
                guard let title = self.title($0), self.foreign.contains(title) else { return 1 }
                self.time += self.foreignDelay
                return 2
            })
        }

        private func title(_ element: AXUIElement) -> String? { attributes[element]?[kAXTitleAttribute] as? String }

        func place(_ index: Int) -> AXUIElement { places[index] }

        private func look() -> TimeInterval {
            defer {
                looksLeft = looksLeft.map { $0 - 1 }
                if looksLeft == 0 { time += 1 }
            }
            return time
        }

        private func answer(_ element: AXUIElement, _ name: String) -> (error: AXError, value: CFTypeRef?) {
            requests.append(name)
            asked.insert(element)
            if hanging.contains(name) {
                time += 1
                return (.cannotComplete, nil)
            }
            time += delays[name] ?? delay
            if unreadable.contains(name) { return (.noValue, nil) }
            // One for the duration of the request, one for the limit.
            if jumpsAfterChildren, name == kAXChildrenAttribute { looksLeft = 2 }
            switch name {
            case kAXWindowsAttribute: return (.success, here.compactMap { windows[$0] } as CFArray)
            case kAXFocusedWindowAttribute:
                return focused.flatMap { windows[$0] }.map { (.success, $0) } ?? (.noValue, nil)
            case kAXMenuBarAttribute:
                guard element == AXUIElementCreateApplication(pid) else { return (.invalidUIElement, nil) }
                return menu == nil ? (.noValue, nil) : (.success, menuBar())
            default:
                guard let values = attributes[element] else { return (.invalidUIElement, nil) }
                if name == kAXTitleAttribute, let after = afterTitle, values[name] as? String == after.title {
                    afterTitle = nil
                    after.action()
                }
                return values[name].map { (.success, $0 as CFTypeRef) } ?? (.attributeUnsupported, nil)
            }
        }

        /// One switch: the listed windows as "title", with "@" if on another Space and "+" if in full screen.
        func list(_ seen: inout [AXUIElement]) throws -> [String] {
            try WindowCycler.windows(pid: 1, seen: &seen, reader: reader).all.map(describe)
        }

        func describe(_ window: AppWindow) -> String {
            (window.isOnOtherSpace ? "@" : "") + (window.isFullScreen ? "+" : "")
                + WindowCycler.titles(of: [window], reader: reader)[0]
        }
    }

    private func app(_ titles: [String], here: [String], focused: String?, menu: [String]?) -> FakeApp {
        let app = FakeApp()
        titles.forEach { app.add($0) }
        app.here = here
        app.focused = focused
        app.menu = menu
        return app
    }

    // MARK: The menu

    @Test func windowsThatOnlyTheMenuHasAreListed() throws {
        let app = app(["a"], here: ["a"], focused: "a", menu: ["!Zoom", "✓a", "b", "c"])
        var seen: [AXUIElement] = []
        #expect(try app.list(&seen) == ["a", "@b", "@c"])
        // An item means only a place in the menu, so it is never remembered as a window.
        #expect(seen == [app.windows["a"]!])
    }

    /// The menu keeps a mark for a window in the Dock, wherever it came from.
    @Test func aMinimisedWindowThatOnlyTheMenuHasIsMinimised() throws {
        let app = app(["a"], here: ["a"], focused: "a", menu: ["✓a", "◆b"])
        var seen: [AXUIElement] = []
        let read = try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader)
        #expect(read.all.map(\.isMinimised) == [false, true])
    }

    /// An app whose windows are all elsewhere.
    @Test func aSpaceWithoutAWindowListsTheOthers() throws {
        let app = app(["b"], here: [], focused: "b", menu: ["a", "b"])
        app.add("b", fullScreen: true)
        var seen: [AXUIElement] = []
        let read = try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader)
        #expect(read.all.map(app.describe) == ["@+b", "@a"])
        // The app reports it as focused, but the user cannot see it.
        #expect(read.focused == nil)
        #expect(read.behind == nil)
    }

    @Test func aDialogOfThisSpaceDoesNotComeBackFromTheMenu() throws {
        let app = app(["a"], here: ["a", "Settings"], focused: "a", menu: ["✓a", "Settings"])
        app.add("Settings", subrole: kAXDialogSubrole)
        var seen: [AXUIElement] = []
        #expect(try app.list(&seen) == ["a"])
    }

    // MARK: Choosing an item

    /// The title of the item that is pressed for `title`, after the menu changed to `menu`, and to `late` once
    /// that was read.
    private func pressed(_ title: String, after menu: [String], late: [String]? = nil) throws -> String? {
        let app = app(["a"], here: ["a"], focused: "a", menu: ["✓a", "b", "c"])
        var seen: [AXUIElement] = []
        let all = try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader).all
        let window = try #require(all.first { app.describe($0) == "@" + title })
        app.menu = menu
        if let late { app.afterTitle = (menu.last!, { app.menu = late }) }
        let done = WindowCycler.pressItem(of: window, reader: app.reader)
        #expect(done == (app.pressed != nil))
        return app.pressed
    }

    @Test func theItemIsFoundAgainAfterTheMenuChanged() throws {
        #expect(try pressed("c", after: ["✓a", "b", "c"]) == "c")
        #expect(try pressed("c", after: ["✓a", "c"]) == "c")
        #expect(try pressed("b", after: ["!Merge All Windows", "!Show Tab Bar", "✓a", "b", "c"]) == "b")
    }

    /// Its place can now be that of a command, which must never be pressed.
    @Test func nothingIsPressedWhenTheWindowIsGone() throws {
        #expect(try pressed("c", after: ["✓a", "b"]) == nil)
        #expect(try pressed("b", after: ["✓a", "!Merge All Windows", "c"]) == nil)
        // The next window moved up, or another one opened as well.
        #expect(try pressed("b", after: ["✓a", "c"]) == nil)
        #expect(try pressed("b", after: ["✓a", "c", "d"]) == nil)
        // It was renamed, or it was closed and another one opened. The menu does not tell the two apart.
        #expect(try pressed("c", after: ["✓a", "b", "d"]) == nil)
    }

    /// Reading the menu takes many requests, and the menu can change between two of them.
    @Test func aMenuThatChangesWhileItIsReadIsNotPressedWrongly() throws {
        #expect(try pressed("b", after: ["✓a", "b", "c"], late: ["✓a", "!Merge All Windows", "b", "c"]) == nil)
        #expect(try pressed("b", after: ["✓a", "b", "c"], late: ["✓a", "c"]) == nil)
        #expect(try pressed("b", after: ["✓a", "b", "c"], late: ["✓a", "!b", "c"]) == nil)
        #expect(try pressed("b", after: ["✓a", "b", "c"], late: ["✓a", "b"]) == "b")
    }

    /// The last question before the press is whether it is a window, because another command could do harm.
    @Test func aWindowItemThatBecomesACommandOfTheSameNameIsNotPressed() throws {
        let app = app(["a"], here: ["a"], focused: "a", menu: ["✓a", "b"])
        var seen: [AXUIElement] = []
        let window = try #require(try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader).all.last)
        // Its title is read twice: with the menu, and again for the check.
        app.afterTitle = ("b", { app.afterTitle = ("b", { app.menu = ["✓a", "!b"] }) })
        #expect(!WindowCycler.pressItem(of: window, reader: app.reader))
        #expect(app.pressed == nil)
    }

    /// Nothing on screen waits for this search, so it gets more time than the one before the panel, but it also ends.
    @Test(arguments: [(0.05, true), (0.21, false)])
    func aSlowMenuIsSearchedLongerForAChosenWindow(delay: TimeInterval, isPressed: Bool) throws {
        let app = app(["a"], here: ["a"], focused: "a", menu: ["✓a", "b", "c"])
        var seen: [AXUIElement] = []
        let window = try #require(try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader).all.last)
        let before = app.requests.count
        app.delay = delay
        let done = WindowCycler.pressItem(of: window, reader: app.reader)
        #expect(done == isPressed)
        #expect(app.pressed == (isPressed ? "c" : nil))
        // Ten requests take more than the 2 seconds.
        if !isPressed { #expect(app.requests.count - before <= 10) }
    }

    /// Without a title there is no way to tell later that it is still the same window.
    @Test func anItemWhoseTitleCannotBeReadIsNeitherListedNorPressed() throws {
        let app = app(["a"], here: ["a"], focused: "a", menu: ["✓a", "b"])
        var seen: [AXUIElement] = []
        let window = try #require(try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader).all.last)
        app.unreadable = [kAXTitleAttribute]
        #expect(try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader).all.count == 1)
        var nameless = window
        nameless.menuTitle = ""
        for chosen in [window, nameless] {
            #expect(!WindowCycler.pressItem(of: chosen, reader: app.reader))
        }
        #expect(app.pressed == nil)
    }

    @Test func anItemWhoseTitleCannotBeReadHidesNoOtherWindow() throws {
        let app = app(["a"], here: ["a"], focused: "a", menu: ["✓", "b"])
        var seen: [AXUIElement] = []
        let all = try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader).all
        #expect(all.map(app.describe) == ["a", "@b"])
        let window = try #require(all.last)
        #expect(WindowCycler.pressItem(of: window, reader: app.reader))
        #expect(app.pressed == "b")
    }

    /// The panel shows what was read, although the reference now means another item.
    @Test func theTitleIsTheOneThatWasRead() throws {
        let app = app(["a"], here: ["a"], focused: "a", menu: ["✓a", "b"])
        var seen: [AXUIElement] = []
        let all = try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader).all
        app.menu = ["✓a", "other"]
        #expect(WindowCycler.titles(of: all, reader: app.reader) == ["a", "b"])
    }

    // MARK: Windows seen before

    /// There and back: the same two windows from both sides, and the full screen one is known as such.
    @Test(arguments: [["w", "f"], nil])
    func aFullScreenWindowAndAnotherAreListedFromBothSides(menu: [String]?) throws {
        let app = app(["w"], here: ["w"], focused: "w", menu: menu)
        app.add("f", fullScreen: true)
        var seen: [AXUIElement] = []
        _ = try app.list(&seen)
        app.here = ["f"]
        app.focused = "f"
        #expect(try app.list(&seen) == ["+f", "@w"])
        app.here = ["w"]
        app.focused = "w"
        #expect(try app.list(&seen) == ["w", "@+f"])
    }

    @Test func aClosedWindowIsForgotten() throws {
        let app = app(["a", "b"], here: ["b"], focused: "b", menu: nil)
        var seen: [AXUIElement] = []
        _ = try app.list(&seen)
        app.here = ["a"]
        app.focused = "a"
        #expect(try app.list(&seen) == ["a", "@b"])
        app.close("b")
        #expect(try app.list(&seen) == ["a"])
        #expect(seen == [app.windows["a"]!])
    }

    /// A new title does not make it another window.
    @Test func aSeenWindowWithANewTitleIsListedOnce() throws {
        let app = app(["a", "b"], here: ["b"], focused: "b", menu: ["a", "✓b"])
        var seen: [AXUIElement] = []
        _ = try app.list(&seen)
        app.rename("b", to: "new")
        app.here = ["a"]
        app.focused = "a"
        app.menu = ["✓a", "new"]
        #expect(try app.list(&seen) == ["a", "@new"])
    }

    // MARK: Elements of another process

    @Test func anItemOfAnotherProcessIsNeitherListedNorAsked() throws {
        let app = app(["a"], here: ["a"], focused: "a", menu: ["✓a", "b", "c"])
        app.foreign = ["b"]
        var seen: [AXUIElement] = []
        #expect(try app.list(&seen) == ["a", "@c"])
        #expect(!app.asked.contains(app.place(1)))
    }

    /// The limit for the menu also counts for items that are left out, even the last one.
    @Test func aMenuWhoseForeignItemsTakeTooLongIsNotUsed() throws {
        let app = app(["a"], here: ["a"], focused: "a", menu: ["✓a", "b", "c"])
        app.foreign = ["c"]
        app.foreignDelay = 0.4
        var seen: [AXUIElement] = []
        let read = try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader)
        #expect(read.all.map(app.describe) == ["a"])
        #expect(!read.isComplete)
    }

    /// Neither as a window that was seen before, nor as the focused one.
    @Test(arguments: [true, false])
    func aWindowOfAnotherProcessElsewhereIsNeitherListedNorAsked(isSeen: Bool) throws {
        let app = app(["a", "b"], here: ["a"], focused: isSeen ? "a" : "b", menu: nil)
        app.foreign = ["b"]
        let other = try #require(app.windows["b"])
        var seen = isSeen ? [other] : []
        #expect(try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader).all.map(\.element) == [app.windows["a"]!])
        #expect(!app.asked.contains(other))
        #expect(seen == [app.windows["a"]!])
    }

    /// The menu is read again just before the press.
    @Test func anItemThatIsNowOfAnotherProcessIsNotPressed() throws {
        let app = app(["a"], here: ["a"], focused: "a", menu: ["✓a", "b"])
        var seen: [AXUIElement] = []
        let window = try #require(try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader).all.last)
        app.foreign = ["b"]
        #expect(!WindowCycler.pressItem(of: window, reader: app.reader))
        #expect(app.pressed == nil)
    }

    /// Whatever process the element says it is of: the stand-in elements each have another one.
    @Test(arguments: [(1, true), (2, false)] as [(pid_t, Bool)])
    func onlyTheMenuOfTheAppThatWasReadIsUsed(menuOwner: pid_t, isPressed: Bool) throws {
        let app = app(["a"], here: ["a"], focused: "a", menu: ["✓a", "b"])
        var seen: [AXUIElement] = []
        let window = try #require(try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader).all.last)
        #expect(window.pid == 1)
        app.pid = menuOwner
        #expect(WindowCycler.pressItem(of: window, reader: app.reader) == isPressed)
        #expect(app.pressed == (isPressed ? "b" : nil))
    }

    // MARK: Tabs

    /// Each tab of a window is in the menu, but the panel lists windows, as before.
    @Test func theOtherTabsOfAWindowAreNotListed() throws {
        let app = app(["w"], here: ["w", "tab 1"], focused: "w", menu: ["✓w", "tab 1", "tab 2", "x"])
        app.add("tab 1", tabs: ["tab 1", "tab 2"])
        var seen: [AXUIElement] = []
        #expect(try app.list(&seen) == ["w", "tab 1", "@x"])
    }

    /// Its element stays valid when another tab comes to the front.
    @Test func aTabThatWasSeenInFrontIsNotListedBehindAnother() throws {
        let app = app([], here: ["tab 1"], focused: "tab 1", menu: ["✓tab 1", "tab 2"])
        app.add("tab 1", tabs: ["tab 1", "tab 2"])
        var seen: [AXUIElement] = []
        _ = try app.list(&seen)
        app.add("tab 2", tabs: ["tab 1", "tab 2"])
        app.here = ["tab 2"]
        app.focused = "tab 2"
        app.menu = ["tab 1", "✓tab 2"]
        #expect(try app.list(&seen) == ["tab 2"])
    }

    /// Two shells in one terminal window, for example. The window must not be taken for its own other tab.
    @Test(arguments: [true, false], [true, false])
    func aSeenWindowWithTwoTabsOfTheSameTitleStays(hasMenu: Bool, isOnlyWindow: Bool) throws {
        let app = app(["a"], here: ["sh"], focused: "sh", menu: nil)
        app.add("sh", fullScreen: true, tabs: ["sh", "sh"])
        var seen: [AXUIElement] = []
        _ = try app.list(&seen)
        app.here = isOnlyWindow ? [] : ["a"]
        app.focused = isOnlyWindow ? nil : "a"
        app.menu = hasMenu ? (isOnlyWindow ? [] : ["✓a"]) + ["sh", "sh"] : nil
        #expect(try app.list(&seen) == (isOnlyWindow ? [] : ["a"]) + ["@+sh"])
        #expect(seen.contains(app.windows["sh"]!))
    }

    // MARK: Slow apps

    /// The windows of this Space are known by then, so a switch between them still works.
    @Test(arguments: [kAXMenuBarAttribute, kAXChildrenAttribute, kAXIdentifierAttribute, "AXFullScreen"])
    func anAppThatStopsAnsweringKeepsTheWindowsOfThisSpace(attribute: String) throws {
        let app = app(["a", "b"], here: ["a", "b"], focused: "b", menu: ["a", "✓b", "c"])
        app.hanging = [attribute]
        var seen: [AXUIElement] = []
        let read = try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader)
        #expect(read.all == ["a", "b"].map { AppWindow(element: app.windows[$0]!, pid: 1, isMinimised: false) })
        #expect(read.focused == read.all[1])
        #expect(app.requests.filter { $0 == attribute }.count == 1)
    }

    /// Some apps have menus with hundreds of items.
    @Test func aSlowMenuIsGivenUp() throws {
        let app = app(["a"], here: ["a"], focused: "a", menu: ["✓a"] + (1...500).map { "w\($0)" })
        app.delay = 0.01
        var seen: [AXUIElement] = []
        #expect(try app.list(&seen) == ["a"])
        #expect(app.requests.count < 60)
    }

    /// The menu may have had a window of another Space, so the app cannot be said to have none.
    @Test(arguments: [(0, true), (0.01, false)] as [(TimeInterval, Bool)])
    func aReadThatGaveUpOnTheMenuIsIncomplete(delay: TimeInterval, isComplete: Bool) throws {
        let app = app([], here: [], focused: nil, menu: (1...500).map { "!Command \($0)" })
        app.delay = delay
        var seen: [AXUIElement] = []
        let read = try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader)
        #expect(read.all.isEmpty)
        #expect(read.isComplete == isComplete)
    }

    /// The limit also counts for menus without items, and for an answer to the last question that comes too late.
    @Test(arguments: [[], ["✓a", "b"]])
    func aMenuThatIsReadTooLateIsNotUsed(menu: [String]) throws {
        let app = app(["a"], here: ["a"], focused: "a", menu: menu)
        app.emptyMenus = menu.isEmpty ? 100 : 0
        app.delay = 0.01
        // Slow enough to pass the limit with the very last title.
        app.delays[kAXTitleAttribute] = menu.isEmpty ? nil : 0.12
        var seen: [AXUIElement] = []
        #expect(try app.list(&seen) == ["a"])
        #expect(app.requests.count < 60)
    }

    /// Time can also pass between two requests, for example while this Mac is busy.
    @Test func nothingIsAskedOnceTheLimitHasPassedBetweenTwoRequests() throws {
        let app = app(["a"], here: ["a"], focused: "a", menu: ["✓a", "b"])
        var seen: [AXUIElement] = []
        app.jumpsAfterChildren = true
        #expect(try app.list(&seen) == ["a"])
        #expect(app.requests.filter { $0 == kAXChildrenAttribute }.count == 1)
    }
}
