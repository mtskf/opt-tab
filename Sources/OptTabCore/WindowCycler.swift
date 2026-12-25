import ApplicationServices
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

    /// Limits every Accessibility call in this process, so a hung app cannot freeze it.
    /// Long enough for an app to answer while its window animates out of the Dock.
    public static func setMessagingTimeout() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1)
    }

    public enum ReadError: Error {
        /// This app may not control the target app.
        case notAllowed
        case failed
    }

    /// The app's standard windows, and the one the user is on.
    public static func windows(pid: pid_t) throws -> (all: [AppWindow], focused: AppWindow?) {
        let app = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value)
        guard error == .success, let elements = value as? [AXUIElement] else {
            log.error("Reading windows of pid \(pid) failed: AXError \(error.rawValue)")
            throw error == .apiDisabled ? ReadError.notAllowed : .failed
        }
        let all = elements
            .map { AppWindow(element: $0, isMinimised: isMinimised($0)) }
            .filter(isSwitchable)

        // The focused window can be a dialog that is not in the list; then use the main window.
        let focusedElement = attribute(app, kAXFocusedWindowAttribute)
        let focused = all.first { focusedElement != nil && CFEqual($0.element, focusedElement) }
            ?? all.first { attribute($0.element, kAXMainAttribute) as? Bool == true }
        log.info("pid \(pid): \(elements.count) windows, \(all.count) listed, \(all.filter(\.isMinimised).count) minimised")
        return (all, focused)
    }

    /// AppKit windows report AXDialog instead of AXStandardWindow while they are minimised
    /// (seen on macOS 27.3). Without the exception they would be missing from the list. The cost
    /// is that a real dialog is listed too while it is minimised.
    private static func isSwitchable(_ window: AppWindow) -> Bool {
        let subrole = attribute(window.element, kAXSubroleAttribute) as? String
        return subrole == kAXStandardWindowSubrole
            || (window.isMinimised && subrole == kAXDialogSubrole)
    }

    public static func title(of window: AppWindow) -> String {
        attribute(window.element, kAXTitleAttribute) as? String ?? ""
    }

    /// Restores the window if it is minimised, then makes it main and raises it.
    @discardableResult
    public static func activate(_ window: AppWindow) -> Bool {
        // Read again: the state may have changed while the panel was open.
        if isMinimised(window.element),
           !set(window.element, kAXMinimizedAttribute, false) { return false }
        let isMain = set(window.element, kAXMainAttribute, true)
        let error = AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
        if error != .success { log.error("Raising a window failed: AXError \(error.rawValue)") }
        return isMain && error == .success
    }

    private static func isMinimised(_ element: AXUIElement) -> Bool {
        attribute(element, kAXMinimizedAttribute) as? Bool ?? false
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, name as CFString, &value)
        if error != .success, error != .noValue {
            log.error("Reading \(name, privacy: .public) failed: AXError \(error.rawValue)")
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
