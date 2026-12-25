import AppKit
import ServiceManagement
import OptTabCore
import os

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let log = Logger(subsystem: "local.opttab", category: "app")
    private var statusItem: NSStatusItem?
    private var controller: SwitchController?
    private lazy var guide = PermissionGuide(
        openSettings: { [weak self] in self?.openSettings() },
        onChange: { [weak self] in self?.updateIcon() })
    /// The last active app other than this one, for the menu commands.
    private var lastApp: NSRunningApplication?

    func applicationDidFinishLaunching(_ notification: Notification) {
        WindowCycler.setMessagingTimeout()
        controller = SwitchController(onMissingPermission: { [weak self] in
            self?.updateIcon()
            self?.guide.show()
        })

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

        if !AXIsProcessTrusted() {
            log.error("Accessibility permission is missing")
            guide.show()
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
        let trusted = AXIsProcessTrusted()

        menu.addItem(label("Next: ⌥⇥    Previous: ⌥⇧⇥"))
        if controller?.hotkeysRegistered != true {
            menu.addItem(label("Hotkeys could not be registered"))
        }
        menu.addItem(item("Next Window Now", #selector(nextNow), enabled: trusted))
        menu.addItem(item("Previous Window Now", #selector(previousNow), enabled: trusted))
        menu.addItem(.separator())
        menu.addItem(item("Include Minimised Windows", #selector(toggleMinimised),
                          on: SettingsStore.includeMinimised))
        menu.addItem(item("Launch at Login", #selector(toggleLogin),
                          on: SMAppService.mainApp.status == .enabled))
        menu.addItem(.separator())
        menu.addItem(item(
            trusted ? "Accessibility: Allowed" : "Accessibility: Not Allowed…", #selector(showGuide)))
        menu.addItem(.separator())
        menu.addItem(item("Quit OptTab", #selector(quit)))
    }

    private func label(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: L10n.text(title), action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func item(
        _ title: String, _ action: Selector, enabled: Bool = true, on: Bool = false
    ) -> NSMenuItem {
        let item = NSMenuItem(title: L10n.text(title), action: enabled ? action : nil, keyEquivalent: "")
        item.target = self
        item.state = on ? .on : .off
        return item
    }

    private func updateIcon() {
        let ready = AXIsProcessTrusted() && controller?.hotkeysRegistered == true
        statusItem?.button?.image = ready ? Glyph.menuBarImage() : NSImage(
            systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
        statusItem?.button?.setAccessibilityLabel("OptTab")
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

    @objc private func showGuide() { guide.show() }

    private func openSettings() {
        // Asking with the prompt makes macOS add this app to the list, so it can be switched on.
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        if let url = URL(string: pane) { NSWorkspace.shared.open(url) }
    }
}
