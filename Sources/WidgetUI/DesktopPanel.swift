import AppKit
import SwiftUI

/// Borderless, transparent panel that sits above desktop icons and below normal windows.
public final class DesktopPanel: NSPanel {
    public init(contentView view: NSView, clickThrough: Bool = false, appearance: NSAppearance? = nil) {
        super.init(contentRect: NSRect(origin: .zero, size: view.fittingSize),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isMovableByWindowBackground = false
        ignoresMouseEvents = clickThrough
        // Just above the desktop icons, well below normal windows (level 0).
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        self.appearance = appearance
        self.contentView = view
    }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }
}
