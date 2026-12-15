import AppKit
import SwiftUI

/// The window that lists the variables DeskWidgets provides. One window, brought forward when asked again.
@MainActor
public final class VariablesWindowController {
    public static let shared = VariablesWindowController()
    private var window: NSWindow?

    private init() {}

    public func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
        } else {
            let window = NSWindow(contentViewController: NSHostingController(rootView: VariablesView()))
            window.title = L("Variables")
            window.styleMask = [.titled, .closable, .resizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 620, height: 680))
            window.center()
            self.window = window
            window.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
    }
}
