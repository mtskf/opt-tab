import ApplicationServices
import Foundation
import Testing
@testable import OptTabCore

struct FolderPlaceTests {
    // MARK: The text

    @Test(arguments: [
        ("file:///Users/anna/Dev/kimusubi/", "~/Dev/kimusubi/"),
        ("file:///Users/anna/", "~/"),
        ("file:///Users/", "/Users/"),
        // Starts with the same letters, but is another home.
        ("file:///Users/annabel/Dev", "/Users/annabel/Dev/"),
        ("file:///", "/"),
        ("file:///Volumes/USB/", "/Volumes/USB/"),
        ("file:///Users/anna/%E6%9B%B8%E9%A1%9E/2026%20%E5%B9%B4/", "~/書類/2026 年/"),
        ("https://example.com/Users/anna/", nil),
    ] as [(String, String?)])
    func aPlaceIsWrittenFromTheHomeFolder(url: String, text: String?) throws {
        #expect(FolderPlace.text(for: try #require(URL(string: url)), home: "/Users/anna") == text)
    }

    // MARK: The item in the path bar

    @Test(arguments: [
        ("Plan", ["Disk", "Users", "Plan"], 1),
        // A selected file, or one in a subfolder that is open in the list, follows the folder.
        ("Plan", ["Disk", "Users", "Plan", "a.txt"], 1),
        ("Plan", ["Disk", "Users", "Plan", "Sub", "a.txt"], 1),
        ("Plan", ["Disk", "Plan", "Sub", "Plan"], 2),
        // The folder with a selected item of its name, or a folder in one of its name.
        ("Plan", ["Disk", "Plan", "Plan"], nil),
        ("Plan", ["Disk", "Plan", "Plan", "a.txt"], nil),
        ("Plan", ["Disk", "Plan", "Plan", "Sub", "Plan"], nil),
        // The disk itself has no parent.
        ("Disk", ["Disk"], nil),
        ("Disk", ["Disk", "a.txt"], nil),
        // Search results and Recents show the path of the selected file.
        ("Recents", ["Disk", "Users", "a.txt"], nil),
        // A tag window called like the folder of the selected file looks the same as that folder.
        ("Work", ["Disk", "anna", "Work", "a.txt"], 1),
        ("Plan", [], nil),
        ("", ["Disk", ""], nil),
    ] as [(String, [String], Int?)])
    func theParentComesBeforeTheItemWithTheTitle(title: String, pathBar: [String], parent: Int?) {
        #expect(FolderPlace.parent(of: title, in: pathBar) == parent)
    }

    // MARK: Reading Finder

    /// Answers as Finder did on macOS 27.3: window, split group, split group, list, one text for each folder.
    private final class FakeFinder {
        private var attributes: [AXUIElement: [String: Any]] = [:]
        private var lastPID: pid_t = 900_000
        private var time: TimeInterval = 0
        private(set) var requests: [(element: AXUIElement, name: String)] = []
        /// Requests to this element never come back in time.
        var hanging: AXUIElement?

        func element(_ role: String, _ values: [String: Any] = [:], _ children: [AXUIElement] = []) -> AXUIElement {
            lastPID += 1
            let new = AXUIElementCreateApplication(lastPID)
            attributes[new] = values.merging([kAXRoleAttribute: role, kAXChildrenAttribute: children]) { $1 }
            return new
        }

        /// `path` is the folders from the disk on. Nil for a window whose path bar is hidden.
        func window(_ path: [String]?) -> AppWindow {
            var parts = [element(kAXSplitGroupRole, [:], [element(kAXScrollAreaRole)])]
            if let path {
                let texts = path.indices.map { index in
                    element(kAXStaticTextRole, [
                        kAXValueAttribute: index == 0 ? "Disk" : path[index],
                        kAXURLAttribute: URL(fileURLWithPath: "/" + path[...index].dropFirst().joined(separator: "/")),
                    ])
                }
                parts = [element(kAXSplitGroupRole, [:], [
                    element(kAXScrollAreaRole), element(kAXListRole, [:], texts),
                ])]
            }
            return AppWindow(
                element: element(kAXWindowRole, [:], [
                    element(kAXToolbarRole), element(kAXSplitGroupRole, [:], [element(kAXScrollAreaRole)] + parts),
                ]), pid: 1, isMinimised: false)
        }

        /// Makes one attribute of a folder in the path bar unreadable.
        func forget(_ name: String, ofFolder index: Int, in window: AppWindow) {
            func children(_ element: AXUIElement, _ role: String) -> [AXUIElement] {
                (attributes[element]?[kAXChildrenAttribute] as? [AXUIElement] ?? [])
                    .filter { attributes[$0]?[kAXRoleAttribute] as? String == role }
            }
            let folders = children(window.element, kAXSplitGroupRole).flatMap { children($0, kAXSplitGroupRole) }
                .flatMap { children($0, kAXListRole) }.flatMap { children($0, kAXStaticTextRole) }
            attributes[folders[index]]?[name] = nil
        }

        var reader: WindowCycler.Reader {
            .init(
                copy: { [self] element, name in
                    requests.append((element, name))
                    if element == hanging {
                        time += 1
                        return (.cannotComplete, nil)
                    }
                    guard let value = attributes[element]?[name] else { return (.attributeUnsupported, nil) }
                    return (.success, value as CFTypeRef)
                },
                now: { [self] in time }, press: { _ in .failure }, pid: { _ in 1 })
        }
    }

    private func read(
        _ windows: [AppWindow], _ titles: [String], from finder: FakeFinder, isCancelled: () -> Bool = { false }
    ) -> [Int: String] {
        var places: [Int: String] = [:]
        WindowCycler.readFolders(
            of: windows, titles: titles, isCancelled: isCancelled, reader: finder.reader, home: "/Users/anna"
        ) { places[$0] = $1 }
        return places
    }

    @Test func eachWindowGetsThePlaceFromItsPathBar() {
        let finder = FakeFinder()
        let windows = [
            finder.window(["/", "Users", "anna", "Dev", "Plan"]), finder.window(nil),
            finder.window(["/", "Users", "anna", "書類 1", "Plan", "a.txt"]), finder.window(["/", "Users", "a.txt"]),
        ]
        #expect(read(windows, ["Plan", "Plan", "Plan", "Recents"], from: finder) == [0: "~/Dev/", 2: "~/書類 1/"])
    }

    /// The names are enough to find the parent, so the other places, such as that of a selected file, stay unread.
    @Test func onlyThePlaceOfTheParentIsRead() {
        let finder = FakeFinder()
        _ = read([finder.window(["/", "Users", "Plan", "a.txt"])], ["Plan"], from: finder)
        #expect(finder.requests.filter { $0.name == kAXURLAttribute }.count == 1)
    }

    @Test func afterATimeOutTheRestIsNotRead() {
        let finder = FakeFinder()
        let windows = (1...3).map { _ in finder.window(["/", "Users", "Plan"]) }
        finder.hanging = windows[1].element
        #expect(read(windows, ["Plan", "Plan", "Plan"], from: finder) == [0: "/Users/"])
        #expect(finder.requests.last?.element == windows[1].element)
    }

    /// A path with a gap could lead to a wrong place. In the first window, the selected item has the name of the
    /// folder; in the second, "Dev" is missing.
    @Test(arguments: [kAXValueAttribute, kAXRoleAttribute])
    func aPathBarThatWasOnlyPartlyReadGivesNoPlace(attribute: String) {
        let finder = FakeFinder()
        let windows = [
            finder.window(["/", "Users", "Plan", "Plan"]), finder.window(["/", "Users", "Dev", "Plan"]),
            finder.window(["/", "Users", "Plan"]),
        ]
        finder.forget(attribute, ofFolder: 3, in: windows[0])
        finder.forget(attribute, ofFolder: 2, in: windows[1])
        #expect(read(windows, ["Plan", "Plan", "Plan"], from: finder) == [2: "/Users/"])
    }

    /// The switch to the chosen window waits in the same queue.
    @Test func nothingMoreIsAskedOnceTheSwitchIsOver() {
        let finder = FakeFinder()
        let windows = [finder.window(["/", "Users", "Plan"])]
        #expect(read(windows, ["Plan"], from: finder) { finder.requests.count >= 3 }.isEmpty)
        #expect(finder.requests.count == 3)
    }

    /// Without a title nothing can match, and a menu item has no path bar.
    @Test func windowsWithoutATitleOrKnownOnlyFromTheMenuAreNotAsked() {
        let finder = FakeFinder()
        var item = finder.window(["/", "Users", "Plan"])
        item.menuTitle = "Plan"
        #expect(read([finder.window(["/", "Users", "Plan"]), item], ["", "Plan"], from: finder).isEmpty)
        #expect(finder.requests.isEmpty)
    }
}
