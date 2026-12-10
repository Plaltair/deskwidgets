import AppKit
import WidgetCore

/// The delete button and resize handle drawn on a widget while widgets are being arranged.
/// It only draws: the widget's view handles the mouse, asking this where things are.
final class ArrangeControls: NSView {
    enum Control { case delete, resize }

    private static let diameter: CGFloat = 18
    private static let inset: CGFloat = 3

    /// The corner the handle is in; `nil` if the widget cannot be resized.
    var handle: Resizing.Corner? { didSet { needsDisplay = true } }
    var canDelete = false { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }

    /// Clicks go through to the widget below.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func frame(in corner: Resizing.Corner) -> CGRect {
        CGRect(x: corner.isLeading ? Self.inset : bounds.width - Self.diameter - Self.inset,
               y: corner.isTop ? Self.inset : bounds.height - Self.diameter - Self.inset,
               width: Self.diameter, height: Self.diameter)
    }

    /// At the top, on the other side from the handle, so they stay apart even on a small widget.
    private var deleteFrame: CGRect {
        frame(in: Resizing.Corner(isLeading: handle?.isLeading != true, isTop: true))
    }

    /// - Parameter point: In this view's coordinates.
    func control(at point: CGPoint) -> Control? {
        // A little more than what is drawn is easier to hit.
        if canDelete, deleteFrame.insetBy(dx: -3, dy: -3).contains(point) { return .delete }
        if let handle, frame(in: handle).insetBy(dx: -3, dy: -3).contains(point) { return .resize }
        return nil
    }

    override func draw(_ dirtyRect: NSRect) {
        if canDelete { draw("xmark", on: .systemRed, in: deleteFrame) }
        if let handle {
            // The arrows point along the diagonal the corner can be dragged on.
            let symbol = handle.isLeading == handle.isTop
                ? "arrow.up.left.and.arrow.down.right" : "arrow.down.left.and.arrow.up.right"
            draw(symbol, on: .controlAccentColor, in: frame(in: handle))
        }
    }

    private func draw(_ symbol: String, on color: NSColor, in frame: CGRect) {
        let circle = NSBezierPath(ovalIn: frame.insetBy(dx: 0.75, dy: 0.75))
        color.setFill()
        circle.fill()
        NSColor.white.setStroke()
        circle.lineWidth = 1.5
        circle.stroke()
        let configuration = NSImage.SymbolConfiguration(pointSize: 9, weight: .bold)
            .applying(.init(paletteColors: [.white]))
        guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }
        image.draw(in: CGRect(x: frame.midX - image.size.width / 2, y: frame.midY - image.size.height / 2,
                              width: image.size.width, height: image.size.height),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}
