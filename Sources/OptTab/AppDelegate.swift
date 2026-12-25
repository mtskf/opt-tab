import AppKit
import ServiceManagement
import OptTabCore
import os

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let log = Logger(subsystem: "local.opttab", category: "app")
    private var statusItem: NSStatusItem?
    private var controller: SwitchController?
    /// The last active app other than this one, for the menu commands.
    private var lastApp: NSRunningApplication?

    func applicationDidFinishLaunching(_ notification: Notification) {
        WindowCycler.setMessagingTimeout()
        controller = SwitchController()

        lastApp = NSWorkspace.shared.frontmostApplication
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appActivated),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        updateIcon()

        if !isTrusted(prompt: false) {
            log.error("Accessibility permission is missing")
            // After launch has finished, because the alert blocks until it is answered.
            DispatchQueue.main.async { self.showPermissionAlert() }
        }
    }

    @objc private func appActivated(_ notification: Notification) {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if let app, app != .current { lastApp = app }
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        updateIcon()
        menu.removeAllItems()
        let trusted = isTrusted(prompt: false)

        menu.addItem(label("Next: ⌥⇥    Previous: ⌥⇧⇥"))
        if controller?.hotkeysRegistered != true {
            menu.addItem(label("⚠ Hotkeys could not be registered"))
        }
        menu.addItem(item("Next Window Now", #selector(nextNow), enabled: trusted))
        menu.addItem(item("Previous Window Now", #selector(previousNow), enabled: trusted))
        menu.addItem(.separator())
        menu.addItem(item("Include Minimised Windows", #selector(toggleMinimised),
                          on: SettingsStore.includeMinimised))
        menu.addItem(item("Launch at Login", #selector(toggleLogin),
                          on: SMAppService.mainApp.status == .enabled))
        menu.addItem(.separator())
        menu.addItem(label(trusted ? "Accessibility: Allowed" : "⚠ Accessibility: Not Allowed"))
        menu.addItem(item("Open Accessibility Settings…", #selector(openSettings)))
        menu.addItem(item("Recheck Permission", #selector(recheck)))
        menu.addItem(.separator())
        menu.addItem(item("Quit OptTab", #selector(quit)))
    }

    private func label(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func item(
        _ title: String, _ action: Selector, enabled: Bool = true, on: Bool = false
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: enabled ? action : nil, keyEquivalent: "")
        item.target = self
        item.state = on ? .on : .off
        return item
    }

    private func updateIcon() {
        let name = isTrusted(prompt: false) && controller?.hotkeysRegistered == true
            ? "macwindow.on.rectangle" : "exclamationmark.triangle"
        statusItem?.button?.image = NSImage(
            systemSymbolName: name, accessibilityDescription: "OptTab")
    }

    @objc private func nextNow() { controller?.switchNow(.next, in: targetApp) }
    @objc private func previousNow() { controller?.switchNow(.previous, in: targetApp) }

    private var targetApp: NSRunningApplication? {
        let front = NSWorkspace.shared.frontmostApplication
        return front == .current ? lastApp : front
    }

    @objc private func toggleMinimised() {
        SettingsStore.includeMinimised.toggle()
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            log.error("Changing the login item failed: \(error.localizedDescription, privacy: .public)")
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: Permission

    private func isTrusted(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    @objc private func openSettings() {
        // Asking with the prompt makes macOS add this app to the list, so it can be switched on.
        if !isTrusted(prompt: true) { log.info("Requested the Accessibility permission") }
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        if let url = URL(string: pane) { NSWorkspace.shared.open(url) }
    }

    @objc private func recheck() {
        updateIcon()
        if !isTrusted(prompt: false) { showPermissionAlert() }
    }

    private func showPermissionAlert() {
        let alert = NSAlert()
        alert.messageText = "OptTab needs the Accessibility permission"
        alert.informativeText = """
            It is used to list the current app's windows and switch between them. Turn on \
            OptTab in System Settings > Privacy & Security > Accessibility, then recheck.
            """
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Recheck")
        alert.addButton(withTitle: "Later")
        // Only once, so that System Settings stays in front after it is opened.
        NSApp.activate()
        while !isTrusted(prompt: false) {
            switch alert.runModal() {
            case .alertFirstButtonReturn: openSettings()
            case .alertSecondButtonReturn: continue
            default: return
            }
        }
        updateIcon()
    }
}
