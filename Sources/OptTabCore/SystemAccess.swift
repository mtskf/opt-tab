import AppKit
import ApplicationServices

/// The macOS side of the permission. Results can change at any time, so they are never cached.
public enum SystemAccess {
    /// From macOS 27.3, the user can allow control of single apps, and an app can ask for that.
    /// Before, the permission covered all apps and was switched on in System Settings.
    public static var isPerApp: Bool {
        if #available(macOS 27.3, *) { return true }
        return false
    }

    /// Whether this app may control the given app; nil means every app.
    public static func isAllowed(bundleID: String?) -> Bool {
        guard #available(macOS 27.3, *) else { return AXIsProcessTrusted() }
        return check(bundleID: bundleID, prompt: false)
    }

    /// Makes macOS ask the user about one app; nil means every app. Does not wait for the answer.
    @available(macOS 27.3, *)
    public static func ask(bundleID: String?) {
        _ = check(bundleID: bundleID, prompt: true)
    }

    @available(macOS 27.3, *)
    private static func check(bundleID: String?, prompt: Bool) -> Bool {
        let target = bundleID.map { $0 as CFString } ?? kAXTrustedCheckTargetAllApplications
        let options: [CFString: Any] = [
            kAXTrustedCheckOptionTargetBundleIdentifier: target,
            kAXTrustedCheckOptionPrompt.takeUnretainedValue(): prompt,
        ]
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    public static func openSettings() {
        if !isPerApp {
            // Asking with the prompt makes macOS add this app to the list, to be switched on.
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        if let url = URL(string: pane) { NSWorkspace.shared.open(url) }
    }
}
