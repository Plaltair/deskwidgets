import AppKit
import SwiftUI

/// The panel at the bottom of the screen while widgets are being edited: every widget is in it, ready to
/// be put on the desktop, and a widget dragged back into it is taken off.
@MainActor
final class WidgetShelf {
    private let panel: ShelfPanel

    init(model: ShelfModel) {
        let screen = NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
        let size = CGSize(width: min(1080, screen.width - 40), height: min(500, screen.height * 0.6))
        panel = ShelfPanel(contentRect: CGRect(origin: .zero, size: size),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.appearance = NSAppearance(named: .darkAqua)
        // Above the widgets and the alignment lines.
        panel.level = Self.level
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        let host = FirstClickHostingView(rootView: WidgetShelfView(model: model))
        host.sizingOptions = []
        panel.contentView = host
        panel.setContentSize(size)
        panel.onDone = { [weak model] in model?.onDone() }
    }

    static let level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)

    var frame: CGRect { panel.frame }

    /// Shows it on the main display and gives it the keyboard, so Esc works right away.
    func show() {
        if let screen = NSScreen.screens.first?.visibleFrame {
            panel.setFrameOrigin(CGPoint(x: (screen.midX - panel.frame.width / 2).rounded(), y: screen.minY + 12))
        }
        panel.orderFrontRegardless()
        panel.makeKey()
        panel.makeFirstResponder(nil)
    }

    func close() { panel.close() }

    /// Esc, Return or Enter.
    static func isDoneKey(_ event: NSEvent) -> Bool {
        event.type == .keyDown && [53, 36, 76].contains(event.keyCode)
    }
}

private final class ShelfPanel: NSPanel {
    var onDone: (() -> Void)?

    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        // Only Esc: Return belongs to the search field.
        if event.type == .keyDown, event.keyCode == 53 { onDone?() } else { super.sendEvent(event) }
    }
}

/// The app is usually not the active one, so the first click must already act.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
