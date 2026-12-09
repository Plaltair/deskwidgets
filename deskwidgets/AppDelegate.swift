import AppKit
import SwiftUI
import WidgetCore
import WidgetUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let windows = DesktopWindowManager()
    private var statusItem: NSStatusItem?
    private let clockID = "clock"

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "clock", accessibilityDescription: "DeskWidgets")
        statusItem = item
        rebuildMenu()
        showClock()
    }

    private func showClock() {
        windows.show(id: clockID, anchor: .topRight, offset: CGPoint(x: -24, y: 24)) {
            ClockWidgetView()
        }
    }

    private func rebuildMenu() {
        let menu = NSMenu()
        let toggle = NSMenuItem(title: "Clock", action: #selector(toggleClock), keyEquivalent: "")
        toggle.target = self
        toggle.state = windows.isVisible(id: clockID) ? .on : .off
        menu.addItem(toggle)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit DeskWidgets", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        statusItem?.menu = menu
    }

    @objc private func toggleClock() {
        if windows.isVisible(id: clockID) { windows.hide(id: clockID) } else { showClock() }
        rebuildMenu()
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
