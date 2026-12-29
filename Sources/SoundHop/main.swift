import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let store = Store()
    private let updater = Updater()
    private let hud = HUD()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = NSImage(systemSymbolName: "hifispeaker.2", accessibilityDescription: "SoundHop")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        store.onResult = { [hud] result in
            switch result {
            case .switched(let device): hud.show(symbol: device.symbol, text: device.name)
            case .failed(let reason): hud.show(symbol: "exclamationmark.triangle", text: reason)
            }
        }
        store.onSwitcher = { [hud] state in
            if let state { hud.showSwitcher(state.devices, index: state.index) } else { hud.hide() }
        }
        store.start()
        updater.start()

        // Open at login by default, once, and only from Applications so a build folder is never registered.
        if !UserDefaults.standard.bool(forKey: "didSetLoginItem"), Bundle.main.bundlePath.hasPrefix("/Applications/") {
            UserDefaults.standard.set(true, forKey: "didSetLoginItem")
            try? SMAppService.mainApp.register()
        }

        if !UserDefaults.standard.bool(forKey: "hasLaunched") {
            UserDefaults.standard.set(true, forKey: "hasLaunched")
            showSettings()
        }
    }

    /// Opening the app again shows Settings, in case the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        store.refresh()
        menu.removeAllItems()
        for device in store.devices {
            let item = add(device.name, #selector(pickDevice(_:)), to: menu, action: device.uid)
            item.image = NSImage(systemSymbolName: device.symbol, accessibilityDescription: nil)
            item.state = device.objectID == store.currentID ? .on : .off
        }
        menu.addItem(.separator())
        if case .available(let version, _) = updater.state {
            add("Download Version \(version)…", #selector(downloadUpdate), to: menu)
        }
        add("Settings…", #selector(showSettings), to: menu)
        add("Quit SoundHop", #selector(quit), to: menu)
    }

    @discardableResult
    private func add(_ title: String, _ selector: Selector, to menu: NSMenu, action: String? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        item.representedObject = action
        if let action, let shortcut = store.prefs.shortcuts[action] {
            item.badge = NSMenuItemBadge(string: shortcut.label)
        }
        menu.addItem(item)
        return item
    }

    @objc private func pickDevice(_ sender: NSMenuItem) {
        if let action = sender.representedObject as? String { store.perform(action) }
    }

    @objc private func showSettings() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(store: store, updater: updater)))
            window.title = "SoundHop"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) { store.stopRecording() }
    func windowWillClose(_ notification: Notification) { store.stopRecording() }

    @objc private func downloadUpdate() { updater.openDownloadPage() }
    @objc private func quit() { NSApp.terminate(nil) }
}

/// `SoundHop --list` and `SoundHop --next`, for scripts.
@MainActor
func runCommand(_ command: String) -> Int32 {
    let store = Store()
    switch command {
    case "--list":
        for device in store.devices { print(device.objectID == store.currentID ? "*" : " ", device.name) }
        return 0
    case "--next":
        var status: Int32 = 1
        store.onResult = { result in
            switch result {
            case .switched(let device): print(device.name); status = 0
            case .failed(let reason): print(reason)
            }
        }
        store.cycle()
        return status
    default:
        print("Usage: SoundHop [--list | --next]")
        return 2
    }
}

MainActor.assumeIsolated {
    if let command = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("--") }) {
        exit(runCommand(command))
    }
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
