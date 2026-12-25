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
        openSettings: SystemAccess.openSettings,
        onChange: { [weak self] in self?.updateIcon() })
    /// The last active app other than this one.
    private var lastApp: NSRunningApplication?

    func applicationDidFinishLaunching(_ notification: Notification) {
        WindowCycler.setMessagingTimeout()
        controller = SwitchController(
            targetApp: { [weak self] in self?.targetApp },
            showGuide: { [weak self] in
                self?.updateIcon()
                self?.guide.show(takingFocus: false)
            })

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
            log.info("No access to any app yet")
            guide.show(takingFocus: true)
        }
    }

    /// Opening the app again, from Finder or Spotlight, leads back to the guide.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guide.show(takingFocus: true)
        return false
    }

    @objc private func appActivated(_ notification: Notification) {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if let app, app != .current { lastApp = app }
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        updateIcon()
        menu.removeAllItems()

        menu.addItem(label("Next: ⌥⇥    Previous: ⌥⇧⇥"))
        if controller?.hotkeysRegistered != true {
            menu.addItem(label("Hotkeys could not be registered"))
        }
        menu.addItem(item("Next Window Now", #selector(nextNow)))
        menu.addItem(item("Previous Window Now", #selector(previousNow)))
        menu.addItem(.separator())
        menu.addItem(item("Include Minimised Windows", #selector(toggleMinimised),
                          on: SettingsStore.includeMinimised))
        menu.addItem(item("Launch at Login", #selector(toggleLogin),
                          on: SMAppService.mainApp.status == .enabled))
        menu.addItem(.separator())
        if SystemAccess.isPerApp {
            menu.addItem(item("Allow for All Apps…", #selector(allowAllApps),
                              on: SystemAccess.isAllowed(bundleID: nil)))
            menu.addItem(item("OptTab Guide…", #selector(showGuide)))
        } else {
            menu.addItem(item(
                AXIsProcessTrusted() ? "Accessibility: Allowed" : "Accessibility: Not Allowed…",
                #selector(showGuide)))
        }
        menu.addItem(.separator())
        menu.addItem(item("Quit OptTab", #selector(quit)))
    }

    private func label(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: L10n.text(title), action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func item(_ title: String, _ action: Selector, on: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: L10n.text(title), action: action, keyEquivalent: "")
        item.target = self
        item.state = on ? .on : .off
        return item
    }

    private func updateIcon() {
        // Where access is given app by app, having none yet is not a fault.
        let ready = (SystemAccess.isPerApp || AXIsProcessTrusted())
            && controller?.hotkeysRegistered == true
        statusItem?.button?.image = ready ? Glyph.menuBarImage() : NSImage(
            systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
        statusItem?.button?.setAccessibilityLabel("OptTab")
    }

    @objc private func nextNow() { controller?.switchNow(.next) }
    @objc private func previousNow() { controller?.switchNow(.previous) }

    private var targetApp: NSRunningApplication? {
        let workspace = NSWorkspace.shared
        guard workspace.frontmostApplication == .current else { return workspace.frontmostApplication }
        // Before any other app was activated: a menu bar app does not take over the menu bar.
        let app = lastApp ?? workspace.menuBarOwningApplication
        return app == .current ? nil : app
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

    @objc private func showGuide() { guide.show(takingFocus: true) }

    @objc private func allowAllApps() {
        guard #available(macOS 27.3, *) else { return }
        if SystemAccess.isAllowed(bundleID: nil) {
            SystemAccess.openSettings()
        } else {
            SystemAccess.ask(bundleID: nil)
        }
    }
}
