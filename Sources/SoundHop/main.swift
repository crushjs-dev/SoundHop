import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = Store()
    private let updater = Updater()
    private let hud = HUD()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = Self.menuBarImage
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: MenuPanel(
            store: store, updater: updater,
            openSettings: { [weak self] in self?.showSettings() },
            close: { [popover] in popover.performClose(nil) }
        ))

        store.onResult = { [hud] result in
            switch result {
            case .switched(let device): hud.show(symbol: device.symbol, text: device.name)
            case .failed(let reason): hud.show(symbol: "exclamationmark.triangle", text: reason)
            }
        }
        store.onSwitcher = { [hud] state in
            if let state { hud.showSwitcher(state.devices, index: state.index) } else { hud.hide() }
        }
        hud.onHover = { [store] in store.highlight($0) }
        hud.onPick = { [store] in store.choose($0) }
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

    /// The app icon's mark, drawn as a template so it suits light and dark menu bars.
    private static let menuBarImage: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()
            for radius in [2.6, 6.0] {
                let arc = NSBezierPath()
                arc.appendArc(withCenter: NSPoint(x: 9, y: 6), radius: radius, startAngle: 160, endAngle: 20, clockwise: true)
                arc.lineWidth = 1.6
                arc.lineCapStyle = .round
                arc.stroke()
            }
            let ring = NSBezierPath(ovalIn: NSRect(x: 1.5, y: 3.5, width: 3.6, height: 3.6))
            ring.lineWidth = 1.4
            ring.stroke()
            NSBezierPath(ovalIn: NSRect(x: 12.4, y: 2.8, width: 5, height: 5)).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "SoundHop"
        return image
    }()

    @objc private func togglePanel() {
        guard let button = statusItem.button else { return }
        if popover.isShown { return popover.performClose(nil) }
        store.refresh()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    @objc private func showSettings() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(store: store, updater: updater).ignoresSafeArea()))
            window.title = "SoundHop"
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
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
