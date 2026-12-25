import ApplicationServices
import Foundation
import os

/// Sendable because AXUIElement is an immutable reference to a window in another process.
public struct AppWindow: Equatable, @unchecked Sendable {
    let element: AXUIElement
    public let isMinimised: Bool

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

    /// Limits every Accessibility call in this process. The limit is per request, so the reads below
    /// also stop at the first time-out. An app that answers slowly can still take longer in total.
    public static func setMessagingTimeout() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), messagingTimeout)
    }

    /// The system calls behind a read, so that tests can stand in for a hung app.
    struct Reader {
        var copy: (AXUIElement, String) -> (error: AXError, value: CFTypeRef?)
        /// Seconds on a clock that never goes back.
        var now: () -> TimeInterval

        static let system = Reader(
            copy: { element, name in
                var value: CFTypeRef?
                let error = AXUIElementCopyAttributeValue(element, name as CFString, &value)
                return (error, value)
            },
            now: { ProcessInfo.processInfo.systemUptime })
    }

    public enum ReadError: Error {
        /// This app may not control the target app.
        case notAllowed
        /// The window list could not be read, or the app stopped answering.
        case failed
    }

    /// The app's standard windows, and the one the user is on. If that is something that is not in the
    /// list, such as a dialog, `focused` is nil and `behind` is the app's main window.
    public static func windows(pid: pid_t) throws -> (all: [AppWindow], focused: AppWindow?, behind: AppWindow?) {
        try windows(pid: pid, reader: .system)
    }

    static func windows(pid: pid_t, reader: Reader) throws -> (all: [AppWindow], focused: AppWindow?, behind: AppWindow?) {
        let app = AXUIElementCreateApplication(pid)
        let (error, value) = reader.copy(app, kAXWindowsAttribute)
        guard error == .success, let elements = value as? [AXUIElement] else {
            log.error("Reading windows of pid \(pid) failed: AXError \(error.rawValue)")
            throw error == .apiDisabled ? ReadError.notAllowed : .failed
        }
        let all = try elements
            .map { AppWindow(element: $0, isMinimised: try isMinimised($0, reader)) }
            .filter { try isSwitchable($0, reader) }

        let focusedElement = try attribute(app, kAXFocusedWindowAttribute, reader)
        let focused = all.first { focusedElement != nil && CFEqual($0.element, focusedElement) }
        let main = try focused == nil
            ? all.first { try attribute($0.element, kAXMainAttribute, reader) as? Bool == true } : nil
        log.info("pid \(pid): \(elements.count) windows, \(all.count) listed, \(all.filter(\.isMinimised).count) minimised")
        // Without an answer about the focus, the main window is the best guess for it.
        return focusedElement == nil ? (all, focused ?? main, nil) : (all, focused, main)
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
                titles[index] = try attribute(window.element, kAXTitleAttribute, reader) as? String ?? ""
            } catch {
                break
            }
        }
        return titles
    }

    /// Restores the window if it is minimised, then makes it main and raises it.
    @discardableResult
    public static func activate(_ window: AppWindow) -> Bool {
        // Read again: the state may have changed while the panel was open.
        if (try? isMinimised(window.element, .system)) ?? false,
           !set(window.element, kAXMinimizedAttribute, false) { return false }
        let isMain = set(window.element, kAXMainAttribute, true)
        let error = AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
        if error != .success { log.error("Raising a window failed: AXError \(error.rawValue)") }
        return isMain && error == .success
    }

    private static func isMinimised(_ element: AXUIElement, _ reader: Reader) throws -> Bool {
        try attribute(element, kAXMinimizedAttribute, reader) as? Bool ?? false
    }

    /// Nil if the attribute cannot be read. Throws only if the app did not answer in time.
    private static func attribute(
        _ element: AXUIElement, _ name: String, _ reader: Reader
    ) throws -> CFTypeRef? {
        let start = reader.now()
        let (error, value) = reader.copy(element, name)
        let elapsed = reader.now() - start
        if error != .success, error != .noValue {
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
