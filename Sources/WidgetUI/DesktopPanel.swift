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

    /// A desktop widget never takes the keyboard. While widgets are being arranged it may, because only
    /// the key window can change the pointer.
    var allowsKey = false

    /// Set for a widget with a text field: it takes the keyboard when clicked, so the user can type.
    var wantsKeyboard = false

    public override var canBecomeKey: Bool { allowsKey || wantsKeyboard }

    /// Called when Esc or Return is pressed while widgets are being arranged.
    var onDoneKey: (() -> Void)?

    public override func sendEvent(_ event: NSEvent) {
        if let onDoneKey, WidgetShelf.isDoneKey(event) { onDoneKey() } else { super.sendEvent(event) }
    }
    public override var canBecomeMain: Bool { false }
}
