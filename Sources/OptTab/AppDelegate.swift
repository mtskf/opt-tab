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
        quit: { NSApp.terminate(nil) },
        onChange: { [weak self] in self?.updateIcon() })
    /// The last active app other than this one.
    private var lastApp: NSRunningApplication?

    func applicationDidFinishLaunching(_ notification: Notification) {
        WindowCycler.setMessagingTimeout()
        controller = SwitchController(
            targetApp: { [weak self] in self?.targetApp },
            showGuide: { [weak self] app, refused in
                self?.updateIcon()
                self?.guide.show(for: app, takingFocus: false, refused: refused)
            },
            appAnswered: { [weak self] in self?.guide.appAnswered($0) })

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appActivated),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        updateIcon()

        showGuideWithoutAccess()
    }

    /// Opening the app again, from Finder or Spotlight, is like starting it.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showGuideWithoutAccess()
        return false
    }

    private func showGuideWithoutAccess() {
        guard GuideEntry.opensByItself(hasAnyAccess: AXIsProcessTrusted()) else { return }
        log.info("No access to any app yet")
        showGuide()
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
        menu.addItem(.separator())
        menu.addItem(item("Include Minimised Windows", #selector(toggleMinimised),
                          on: SettingsStore.includeMinimised))
        menu.addItem(item("Launch at Login", #selector(toggleLogin),
                          on: SMAppService.mainApp.status == .enabled))
        menu.addItem(.separator())
        for title in GuideEntry.menuTitles(
            isPerApp: SystemAccess.isPerApp, hasAnyAccess: AXIsProcessTrusted()
        ) {
            menu.addItem(item(title, #selector(showGuide)))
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
        let ready = AXIsProcessTrusted() && controller?.hotkeysRegistered == true
        statusItem?.button?.image = ready ? Glyph.menuBarImage() : NSImage(
            systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
        statusItem?.button?.setAccessibilityLabel("OptTab")
    }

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

    @objc private func showGuide() { guide.show(for: targetApp, takingFocus: true) }
}
