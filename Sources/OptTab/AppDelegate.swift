import AppKit
import ServiceManagement
import OptTabCore
import os

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let log = Logger(subsystem: "local.opttab", category: "app")
    private var statusItem: NSStatusItem?
    /// Shows or hides the menu bar icon. Set at launch, or by the tests.
    var showIcon: (Bool) -> Void = { _ in }
    private var controller: SwitchController?
    private lazy var guide = PermissionGuide(
        openSettings: SystemAccess.openSettings,
        quit: { NSApp.terminate(nil) },
        onChange: { [weak self] in self?.updateIcon() })
    /// The last active app other than this one.
    private var lastApp: NSRunningApplication?

    /// Before anything is shown.
    func applicationWillFinishLaunching(_ notification: Notification) { applyAppearance() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        WindowCycler.setMessagingTimeout()
        controller = SwitchController(
            targetApp: { [weak self] in self?.targetApp },
            showGuide: { [weak self] app, refused in
                self?.updateIcon()
                self?.guide.show(for: app, takingFocus: false, refused: refused)
            },
            appAnswered: { [weak self] in self?.guide.appAnswered($0) },
            showMenu: { [weak self] in self?.showMenu(withTopRightAt: $0) })

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appActivated),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.menu = makeMenu()
        showIcon = { item.isVisible = $0 }
        showIcon(SettingsStore.showsIcon)
        statusItem = item
        updateIcon()

        if GuideEntry.opensByItself(hasAnyAccess: AXIsProcessTrusted()) { showGuideWithoutAccess() }
    }

    /// Opening the app again, from Finder or Spotlight.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        reopen(hasAnyAccess: AXIsProcessTrusted())
        return false
    }

    func reopen(hasAnyAccess: Bool) {
        let reopening = Reopening(hasAnyAccess: hasAnyAccess, showsIcon: SettingsStore.showsIcon)
        if reopening.restoresIcon { setIconVisible(true) }
        if reopening.opensGuide { showGuideWithoutAccess() }
    }

    private func showGuideWithoutAccess() {
        log.info("No access to any app yet")
        showGuide()
    }

    @objc private func appActivated(_ notification: Notification) {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if let app, app != .current { lastApp = app }
    }

    // MARK: Menu

    /// The same menu for the menu bar and the panel. `menuNeedsUpdate` fills it.
    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        return menu
    }

    /// Opens the menu of the panel's gear, without activating this app.
    private func showMenu(withTopRightAt corner: NSPoint) {
        // The menu blocks until it closes, so the press that opens it has to end first. Unlike the
        // main queue, a run loop block does not hold up other work on that queue meanwhile.
        RunLoop.main.perform { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                let menu = self.makeMenu()
                // Filled now, because its width decides where it starts.
                self.menuNeedsUpdate(menu)
                menu.popUp(
                    positioning: nil, at: NSPoint(x: corner.x - menu.size.width, y: corner.y), in: nil)
            }
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        updateIcon()
        menu.removeAllItems()

        if controller?.hotkeysRegistered != true {
            menu.addItem(label("Hotkeys could not be registered"))
            menu.addItem(.separator())
        }
        menu.addItem(item("Include Minimised Windows", #selector(toggleMinimised),
                          on: SettingsStore.includeMinimised))
        menu.addItem(item("Show Icon in Menu Bar", #selector(toggleIcon), on: SettingsStore.showsIcon))
        menu.addItem(appearanceItem())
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

    private func appearanceItem() -> NSMenuItem {
        let parent = NSMenuItem(title: L10n.text("Appearance"), action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for appearance in Appearance.allCases {
            let choice = item(appearance.title, #selector(chooseAppearance),
                              on: appearance == SettingsStore.appearance)
            choice.representedObject = appearance
            submenu.addItem(choice)
        }
        parent.submenu = submenu
        return parent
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

    @objc private func toggleIcon() { setIconVisible(!SettingsStore.showsIcon) }

    private func setIconVisible(_ visible: Bool) {
        SettingsStore.showsIcon = visible
        showIcon(visible)
    }

    @objc private func chooseAppearance(_ sender: NSMenuItem) {
        guard let appearance = sender.representedObject as? Appearance else { return }
        SettingsStore.appearance = appearance
        applyAppearance()
    }

    /// Changes the panel, the guide and the menus together.
    private func applyAppearance() {
        NSApp.appearance = SettingsStore.appearance.system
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
