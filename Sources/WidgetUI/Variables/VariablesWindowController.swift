import AppKit
import SwiftUI

/// The window that lists the variables DeskWidgets provides. One window, brought forward when asked again.
/// Closing it forgets everything, so the next time every card starts closed.
@MainActor
public final class VariablesWindowController: NSObject, NSWindowDelegate {
    public static let shared = VariablesWindowController()
    private var window: NSWindow?

    private override init() { super.init() }

    public func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
        } else {
            let window = NSWindow(contentViewController: NSHostingController(rootView: VariablesView()))
            window.title = L("Variables")
            window.styleMask = [.titled, .closable, .resizable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.setContentSize(NSSize(width: 620, height: 680))
            window.center()
            self.window = window
            window.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    public func windowWillClose(_ notification: Notification) {
        window = nil
    }
}
