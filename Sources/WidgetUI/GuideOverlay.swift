import AppKit
import WidgetCore

/// A see-through window over a whole screen that shows, while a widget is dragged, the lines it is
/// aligned with and the offset it would get.
@MainActor
final class GuideOverlay {
    private let panel: NSPanel
    private let view = GuideView()

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        // Above the widgets, which float while they are being moved.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.contentView = view
    }

    /// - Parameters:
    ///   - guides: Lines to draw, in screen coordinates.
    ///   - widget: Where the dragged widget is.
    ///   - label: Text shown next to it.
    func show(_ guides: [Snapping.Guide], widget: CGRect, label: String, on screen: CGRect) {
        if panel.frame != screen { panel.setFrame(screen, display: false) }
        view.guides = guides
        view.widget = widget
        view.label = label
        view.origin = screen.origin
        view.needsDisplay = true
        panel.orderFrontRegardless()
    }

    func close() { panel.close() }
}

private final class GuideView: NSView {
    var guides: [Snapping.Guide] = []
    var widget = CGRect.zero
    var label = ""
    var origin = CGPoint.zero

    override func draw(_ dirtyRect: NSRect) {
        // Pink stands out from the accent color of the widgets' outlines.
        NSColor.systemPink.setFill()
        for guide in guides {
            switch guide.axis {
            case .vertical:
                let x = min(max(guide.position - origin.x, 0), bounds.width - 1)
                NSRect(x: x, y: 0, width: 1, height: bounds.height).fill()
            case .horizontal:
                let y = min(max(guide.position - origin.y, 0), bounds.height - 1)
                NSRect(x: 0, y: y, width: bounds.width, height: 1).fill()
            }
        }

        let text = NSAttributedString(string: label, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white,
        ])
        let size = text.size()
        var box = CGRect(x: widget.midX - origin.x - size.width / 2 - 8, y: widget.minY - origin.y - size.height - 14,
                         width: size.width + 16, height: size.height + 6)
        // Below the widget, or above it when there is no room.
        if box.minY < 0 { box.origin.y = widget.maxY - origin.y + 8 }
        box.origin.x = min(max(box.minX, 4), bounds.width - box.width - 4)
        NSColor.black.withAlphaComponent(0.8).setFill()
        NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6).fill()
        text.draw(at: CGPoint(x: box.minX + 8, y: box.minY + 3))
    }
}
