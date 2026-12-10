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
        level = Self.desktopLevel
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        self.appearance = appearance
        self.contentView = view
    }

    /// Just above the desktop icons, well below normal windows (level 0).
    static let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }
}
