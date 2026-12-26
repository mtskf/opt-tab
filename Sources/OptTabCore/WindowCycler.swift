import ApplicationServices
import Foundation
import os

/// Sendable because AXUIElement is an immutable reference to something in another process.
public struct AppWindow: Equatable, @unchecked Sendable {
    /// The window. If only the Window menu knows it, the place of its item there.
    let element: AXUIElement
    /// The app whose windows were read, and the only one to act on when this window is chosen.
    let pid: pid_t
    public let isMinimised: Bool
    /// False also if that is not known.
    public var isFullScreen = false
    /// Not in sight: macOS did not list it with the windows of this Space.
    public var isOnOtherSpace = false
    /// Only for a window that the Window menu alone knows: the title of its item.
    var menuTitle: String?
    /// Its title is the one in the Window menu, which can lack what the title of a window has.
    public var isKnownOnlyFromMenu: Bool { menuTitle != nil }

    /// Same window, whatever its state. AXUIElement compares with CFEqual.
    public static func == (lhs: AppWindow, rhs: AppWindow) -> Bool {
        lhs.element == rhs.element
    }
}

/// Reads and switches one app's windows through the Accessibility API.
/// Every failure is logged and ends in a no-op. Window titles are never logged.
public enum WindowCycler {
    private static let log = Logger(subsystem: "local.opttab", category: "windows")

    /// Seconds. Long enough for an app to answer while its window animates out of the Dock.
    private static let messagingTimeout: Float = 1

    /// Seconds. The search for the Window menu asks for each menu item, usually in 10 to 60 ms.
    private static let menuTimeLimit: TimeInterval = 0.3
    /// When a window has been chosen, nothing on screen waits for the menu, and giving up would do nothing.
    private static let pressTimeLimit: TimeInterval = 2

    /// Limits every Accessibility call in this process. The limit is per request, so the reads below
    /// also stop at the first time-out. An app that answers slowly can still take longer in total.
    public static func setMessagingTimeout() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), messagingTimeout)
    }

    /// The system calls behind a read or a press, so that tests can stand in for a hung app.
    struct Reader {
        var copy: (AXUIElement, String) -> (error: AXError, value: CFTypeRef?)
        /// Seconds on a clock that never goes back.
        var now: () -> TimeInterval
        var press: (AXUIElement) -> AXError
        /// The process that an element belongs to, nil if that is not known. Asks this process only, not the app.
        var pid: (AXUIElement) -> pid_t?

        static let system = Reader(
            copy: { element, name in
                var value: CFTypeRef?
                let error = AXUIElementCopyAttributeValue(element, name as CFString, &value)
                return (error, value)
            },
            now: { ProcessInfo.processInfo.systemUptime },
            press: { AXUIElementPerformAction($0, kAXPressAction as CFString) },
            pid: { element in
                var pid: pid_t = 0
                return AXUIElementGetPid(element, &pid) == .success ? pid : nil
            })
    }

    public enum ReadError: Error {
        /// This app may not control the target app.
        case notAllowed
        /// The window list could not be read, or the app stopped answering.
        case failed
    }

    /// `isComplete` is false if something could not be read, so that a window may be missing from `all`.
    public typealias Reading = (
        all: [AppWindow], focused: AppWindow?, behind: AppWindow?, isComplete: Bool)

    /// The app's standard windows, and the one the user is on. If that is something that is not in the
    /// list, such as a dialog, `focused` is nil and `behind` is the app's main window.
    /// macOS lists only the windows of this Space. The others are found through `seen`, the windows of this
    /// app that earlier reads returned, which this read updates, and through the app's Window menu.
    public static func windows(
        pid: pid_t, seen: inout [AXUIElement]
    ) throws -> Reading {
        try windows(pid: pid, seen: &seen, reader: .system)
    }

    static func windows(
        pid: pid_t, seen: inout [AXUIElement], reader: Reader
    ) throws -> Reading {
        var hasFailure = false, gaveUp = false
        let copy = reader.copy
        let owner = reader.pid
        var reader = reader
        reader.copy = { element, name in
            let answer = copy(element, name)
            if !isOrdinary(answer.error) { hasFailure = true }
            return answer
        }
        reader.pid = { element in
            let answer = owner(element)
            if answer == nil { hasFailure = true }
            return answer
        }
        let app = AXUIElementCreateApplication(pid)
        let (error, value) = reader.copy(app, kAXWindowsAttribute)
        guard error == .success, let answered = value as? [AXUIElement] else {
            log.error("Reading windows of pid \(pid) failed: AXError \(error.rawValue)")
            throw error == .apiDisabled ? ReadError.notAllowed : .failed
        }
        let elements = answered.filter { belongs($0, to: pid, reader) }
        var here = try elements
            .map { AppWindow(element: $0, pid: pid, isMinimised: try isMinimised($0, reader)) }
            .filter { try isSwitchable($0, reader) }

        let focusedElement = try attribute(app, kAXFocusedWindowAttribute, reader).flatMap(element)
        let focused = here.first { $0.element == focusedElement }
        let main = try focused == nil
            ? here.first { try attribute($0.element, kAXMainAttribute, reader) as? Bool == true } : nil

        var away: [AppWindow] = []
        do {
            var marked = here
            for index in marked.indices {
                marked[index].isFullScreen = try isFullScreen(marked[index].element, reader)
            }
            away = try windowsElsewhere(
                pid, here: marked, listed: elements, focused: focusedElement, seen: seen,
                gaveUp: &gaveUp, reader)
            here = marked
            seen = (here + away.filter { $0.menuTitle == nil }).map(\.element)
        } catch {
            // The windows of this Space are known, and still good for a switch.
            seen += here.map(\.element).filter { !seen.contains($0) }
        }
        let all = here + away
        log.info("""
            pid \(pid): \(elements.count) windows, \(all.count) listed, \(away.count) on other Spaces, \
            \(all.filter(\.isMinimised).count) minimised
            """)
        let isComplete = !hasFailure && !gaveUp
        // Without an answer about the focus, the main window is the best guess for it.
        return focusedElement == nil ? (all, focused ?? main, nil, isComplete) : (all, focused, main, isComplete)
    }

    /// The windows that macOS did not list: those seen before that still exist, then those that only the
    /// Window menu has. `listed` is all that macOS did list, with the dialogs that are not in `here`.
    /// Sets `gaveUp` if reading the menu took too long.
    private static func windowsElsewhere(
        _ pid: pid_t, here: [AppWindow], listed: [AXUIElement], focused: AXUIElement?,
        seen: [AXUIElement], gaveUp: inout Bool, _ reader: Reader
    ) throws -> [AppWindow] {
        var away: [AppWindow] = []
        // An app also reports its focused window when that is on another Space.
        for element in seen + [focused].compactMap({ $0 })
        where !listed.contains(element) && !away.contains(where: { $0.element == element })
            && belongs(element, to: pid, reader) {
            var window = AppWindow(element: element, pid: pid, isMinimised: try isMinimised(element, reader))
            // A closed window has no subrole any more.
            guard try isSwitchable(window, reader) else { continue }
            window.isFullScreen = try isFullScreen(element, reader)
            window.isOnOtherSpace = true
            away.append(window)
        }
        let readMenu = try windowMenu(of: pid, within: menuTimeLimit, reader)
        if readMenu == nil { gaveUp = true }
        let menu = readMenu ?? []
        guard !menu.isEmpty || !away.isEmpty else { return [] }

        let shown = away + here
        let leftOut = listed.filter { element in !here.contains { $0.element == element } }
        let windows = try shown.map { window in
            WindowMenu.Window(
                title: try title(window.element, reader), isFocused: window.element == focused,
                isMinimised: window.isMinimised, isListed: true)
        } + leftOut.map {
            WindowMenu.Window(
                title: try title($0, reader), isFocused: $0 == focused, isMinimised: false, isListed: false)
        }
        let matches = WindowMenu.match(menu.map(\.item), to: windows)
        // Only the title can tell later that an item still stands for the same window.
        var rest = menu.indices.filter { !matches.contains($0) && !menu[$0].item.title.isEmpty }
        guard !rest.isEmpty || !away.isEmpty else { return [] }

        // The tabs of a window are windows to AppKit: they are in the menu, and one that was in front before
        // still answers. Only the tab in front counts as a window here.
        var hidden: [(window: Int, title: String)] = []
        for (index, window) in shown.enumerated() {
            hidden += try titlesOfOtherTabs(of: window.element, reader).map { (index, $0) }
        }
        func takeHidden(_ title: String, exceptIn window: Int? = nil) -> Bool {
            hidden.firstIndex { $0.title == title && $0.window != window }.map { hidden.remove(at: $0) } != nil
        }
        rest.removeAll { takeHidden(menu[$0].item.title) }
        // A window can have a tab with its own title, and is not that tab.
        let isTab = away.indices.map { takeHidden(windows[$0].title, exceptIn: $0) }
        return zip(away, isTab).filter { !$1 }.map(\.0) + rest.map { index in
            var window = AppWindow(
                element: menu[index].element, pid: pid, isMinimised: menu[index].item.isMinimised)
            window.isOnOtherSpace = true
            window.menuTitle = menu[index].item.title
            return window
        }
    }

    private typealias MenuItem = (element: AXUIElement, item: WindowMenu.Item)
    private struct TooSlow: Error {}

    /// The items of the app's Window menu that stand for windows, found by what they do, because the name of the
    /// menu depends on the language. Empty if there are none, nil if finding them takes longer than `limit`.
    /// Nothing is asked after that, but the answer to the last question can still take its own time.
    private static func windowMenu(
        of pid: pid_t, within limit: TimeInterval, _ reader: Reader
    ) throws -> [MenuItem]? {
        let end = reader.now() + limit
        func inTime<T>(_ request: @autoclosure () throws -> T) throws -> T {
            guard reader.now() < end else { throw TooSlow() }
            let answer = try request()
            guard reader.now() < end else { throw TooSlow() }
            return answer
        }
        func items(of title: AXUIElement) throws -> [AXUIElement] {
            try inTime(children(of: title, reader)).flatMap { try inTime(children(of: $0, reader)) }
        }
        do {
            let app = AXUIElementCreateApplication(pid)
            guard let bar = try inTime(attribute(app, kAXMenuBarAttribute, reader)).flatMap(element)
            else { return [] }
            // From the right, because the menu is near that end. The first one is the Apple menu.
            for title in try inTime(children(of: bar, reader)).dropFirst().reversed() {
                let found: [MenuItem] = try items(of: title).compactMap { item in
                    guard try inTime(belongs(item, to: pid, reader)), try inTime(isWindowItem(item, reader))
                    else { return nil }
                    let mark = try inTime(attribute(item, kAXMenuItemMarkCharAttribute, reader)) as? String
                    return (item, .init(title: try inTime(Self.title(item, reader)), mark: mark))
                }
                if !found.isEmpty { return found }
            }
        } catch is TooSlow {
            log.info("Looking for the Window menu took too long")
            return nil
        }
        return []
    }

    /// An app answers with any element it likes. One of another process is left out before anything is asked of it,
    /// or an app could bring another app's window to the front. No app has been seen doing this.
    private static func belongs(_ element: AXUIElement, to pid: pid_t, _ reader: Reader) -> Bool {
        let owner = reader.pid(element)
        if owner != pid { log.error("Left out an element of pid \(owner ?? -1) in the answer of pid \(pid)") }
        return owner == pid
    }

    /// Whether a menu item brings a window to the front, and is not another command.
    private static func isWindowItem(_ item: AXUIElement, _ reader: Reader) throws -> Bool {
        try attribute(item, kAXIdentifierAttribute, reader) as? String == "makeKeyAndOrderFront:"
    }

    /// The tabs of a window that are not in front. Empty for tabs that the app draws itself, as Chrome does.
    private static func titlesOfOtherTabs(of window: AXUIElement, _ reader: Reader) throws -> [String] {
        try children(of: window, reader)
            .filter { try attribute($0, kAXRoleAttribute, reader) as? String == kAXTabGroupRole }
            .flatMap { try children(of: $0, reader) }
            .filter {
                try attribute($0, kAXSubroleAttribute, reader) as? String == "AXTabButton"
                    && attribute($0, kAXValueAttribute, reader) as? Int != 1
            }
            .map { try title($0, reader) }
    }

    /// AppKit windows report AXDialog instead of AXStandardWindow while they are minimised
    /// (seen on macOS 27.3). Without the exception they would be missing from the list. The cost
    /// is that a real dialog is listed too while it is minimised.
    private static func isSwitchable(_ window: AppWindow, _ reader: Reader) throws -> Bool {
        let subrole = try attribute(window.element, kAXSubroleAttribute, reader) as? String
        return subrole == kAXStandardWindowSubrole
            || (window.isMinimised && subrole == kAXDialogSubrole)
    }

    public static func title(of window: AppWindow) -> String {
        titles(of: [window])[0]
    }

    /// One title per window, empty if it cannot be read. After a time-out the rest stay empty.
    public static func titles(of windows: [AppWindow]) -> [String] {
        titles(of: windows, reader: .system)
    }

    static func titles(of windows: [AppWindow], reader: Reader) -> [String] {
        var titles = [String](repeating: "", count: windows.count)
        for (index, window) in windows.enumerated() {
            do {
                titles[index] = try window.menuTitle ?? title(window.element, reader)
            } catch {
                break
            }
        }
        return titles
    }

    /// Finds out where the folders of Finder windows are, and reports each place as soon as it is known. `titles`
    /// are the whole titles of the windows. Stops at the first time-out, and before the next request once
    /// `isCancelled` says so. Places are never logged.
    public static func readFolders(
        of windows: [AppWindow], titles: [String], isCancelled: () -> Bool, found: (_ index: Int, _ place: String) -> Void
    ) {
        readFolders(of: windows, titles: titles, isCancelled: isCancelled, reader: .system, found: found)
    }

    static func readFolders(
        of windows: [AppWindow], titles: [String], isCancelled: () -> Bool, reader: Reader,
        home: String = NSHomeDirectory(), found: (_ index: Int, _ place: String) -> Void
    ) {
        func read(_ element: AXUIElement, _ name: String) throws -> CFTypeRef? {
            if isCancelled() { throw CancellationError() }
            return try attribute(element, name, reader)
        }
        func children(_ element: AXUIElement, _ role: String) throws -> [AXUIElement] {
            try (read(element, kAXChildrenAttribute) as? [AXUIElement] ?? [])
                .filter { try read($0, kAXRoleAttribute) as? String == role }
        }
        /// The folders and their names. Only the way to the path bar (seen on macOS 27.3), because looking through
        /// the whole window is slow. Nil if a part of it cannot be read, because a gap could lead to a wrong place.
        func pathBar(of window: AXUIElement) throws -> [(element: AXUIElement, name: String)]? {
            for outer in try children(window, kAXSplitGroupRole) {
                for inner in try children(outer, kAXSplitGroupRole) {
                    for list in try children(inner, kAXListRole) {
                        var folders: [(element: AXUIElement, name: String)] = []
                        for item in try read(list, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
                            guard let role = try read(item, kAXRoleAttribute) as? String else { return nil }
                            guard role == kAXStaticTextRole else { continue }
                            guard let name = try read(item, kAXValueAttribute) as? String else { return nil }
                            folders.append((item, name))
                        }
                        return folders
                    }
                }
            }
            return nil
        }
        for (index, (window, title)) in zip(windows, titles).enumerated()
        where window.menuTitle == nil && !title.isEmpty {
            do {
                guard let folders = try pathBar(of: window.element),
                      let parent = FolderPlace.parent(of: title, in: folders.map(\.name)),
                      let url = try read(folders[parent].element, kAXURLAttribute) as? URL,
                      let place = FolderPlace.text(for: url, home: home) else { continue }
                found(index, place)
            } catch {
                return
            }
        }
    }

    /// Restores the window if it is minimised, then makes it main and raises it, which also moves to its Space.
    /// For a window that only the Window menu knows, presses its item, without opening the menu.
    @discardableResult
    public static func activate(_ window: AppWindow) -> Bool {
        if window.menuTitle != nil { return pressItem(of: window, reader: .system) }
        // Read again: the state may have changed while the panel was open.
        if (try? isMinimised(window.element, .system)) ?? false,
           !set(window.element, kAXMinimizedAttribute, false) { return false }
        let isMain = set(window.element, kAXMainAttribute, true)
        let error = AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
        if error != .success { log.error("Raising a window failed: AXError \(error.rawValue)") }
        return isMain && error == .success
    }

    /// A reference to a menu item means a place in the menu (seen on macOS 27.3). While the panel was open, a
    /// window can have been opened, closed or renamed, and the place can now be that of another window, or of a
    /// command such as Merge All Windows. So this reads the menu again and looks for the title. Without it, it
    /// does nothing: the menu does not tell whether the window was renamed or closed.
    static func pressItem(of window: AppWindow, reader: Reader) -> Bool {
        guard let chosenTitle = window.menuTitle, !chosenTitle.isEmpty else { return false }
        let items = ((try? windowMenu(of: window.pid, within: pressTimeLimit, reader)) ?? [])
            .filter { $0.item.title == chosenTitle }.map(\.element)
        // Of several with the title, the one that was chosen, if it is still in its place. The menu can also
        // change while it is read, so the item is read once more, last of all what it does.
        guard let item = items.first(where: { $0 == window.element }) ?? items.first,
              (try? title(item, reader)) == chosenTitle, (try? isWindowItem(item, reader)) == true
        else {
            log.error("The chosen window was not found in the menu any more")
            return false
        }
        let error = reader.press(item)
        if error != .success { log.error("Pressing a menu item failed: AXError \(error.rawValue)") }
        return error == .success
    }

    private static func isMinimised(_ element: AXUIElement, _ reader: Reader) throws -> Bool {
        try attribute(element, kAXMinimizedAttribute, reader) as? Bool ?? false
    }

    private static func isFullScreen(_ element: AXUIElement, _ reader: Reader) throws -> Bool {
        try attribute(element, "AXFullScreen", reader) as? Bool ?? false
    }

    private static func title(_ element: AXUIElement, _ reader: Reader) throws -> String {
        try attribute(element, kAXTitleAttribute, reader) as? String ?? ""
    }

    private static func children(of element: AXUIElement, _ reader: Reader) throws -> [AXUIElement] {
        try attribute(element, kAXChildrenAttribute, reader) as? [AXUIElement] ?? []
    }

    /// A conditional cast to a Core Foundation type always succeeds, so this checks the type itself.
    private static func element(_ value: CFTypeRef) -> AXUIElement? {
        CFGetTypeID(value) == AXUIElementGetTypeID() ? (value as! AXUIElement) : nil
    }

    /// A window that was closed, or an attribute that an element does not have, is nothing unusual.
    private static func isOrdinary(_ error: AXError) -> Bool {
        [.success, .noValue, .attributeUnsupported, .invalidUIElement].contains(error)
    }

    /// Nil if the attribute cannot be read. Throws only if the app did not answer in time.
    private static func attribute(
        _ element: AXUIElement, _ name: String, _ reader: Reader
    ) throws -> CFTypeRef? {
        let start = reader.now()
        let (error, value) = reader.copy(element, name)
        let elapsed = reader.now() - start
        if !isOrdinary(error) {
            log.error("Reading \(name, privacy: .public) failed: AXError \(error.rawValue)")
        }
        // This error can also come back at once, for other reasons. Only the time taken tells the
        // two apart; the margin allows for a time-out that fires a little early.
        if error == .cannotComplete, elapsed >= Double(messagingTimeout) * 0.9 {
            throw ReadError.failed
        }
        return error == .success ? value : nil
    }

    private static func set(_ element: AXUIElement, _ name: String, _ value: Bool) -> Bool {
        let error = AXUIElementSetAttributeValue(element, name as CFString, value as CFBoolean)
        if error != .success {
            log.error("Setting \(name, privacy: .public) failed: AXError \(error.rawValue)")
        }
        return error == .success
    }
}
