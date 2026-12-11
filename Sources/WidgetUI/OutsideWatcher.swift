import AppKit

/// Notices that the user turned to something else while editing widgets: a click on the desktop or on
/// another app's window, or another app brought to the front.
@MainActor
final class OutsideWatcher {
    private var clicks: Any?
    private var activations: NSObjectProtocol?

    init(onLeave: @escaping @MainActor () -> Void) {
        // A global monitor only gets what happens outside this app, and for the mouse needs no permission.
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in
            MainActor.assumeIsolated {
                // Not the menu bar, where our own menu is.
                if !Self.isInMenuBar(NSEvent.mouseLocation) { onLeave() }
            }
        }
        activations = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            // Not the helpers that show a permission prompt, which have no Dock icon.
            guard let app, app != .current, app.activationPolicy == .regular else { return }
            MainActor.assumeIsolated { onLeave() }
        }
    }

    func stop() {
        if let clicks { NSEvent.removeMonitor(clicks) }
        if let activations { NSWorkspace.shared.notificationCenter.removeObserver(activations) }
        clicks = nil
        activations = nil
    }

    private static func isInMenuBar(_ point: CGPoint) -> Bool {
        NSScreen.screens.contains {
            point.x >= $0.frame.minX && point.x <= $0.frame.maxX
                && point.y > $0.visibleFrame.maxY && point.y <= $0.frame.maxY
        }
    }
}
