import AppKit
import WidgetCore

/// The outline, delete button and resize handles drawn around a widget while widgets are being arranged.
/// It only draws: the widget's view handles the mouse, asking this where things are.
final class ArrangeControls: NSView {
    enum Control: Equatable {
        case delete
        /// A handle, with the sides it changes.
        case resize(width: Bool, height: Bool)
    }

    /// Transparent room needed around a widget, for the controls that stick out of it.
    static let room: CGFloat = 12

    private static let deleteDiameter: CGFloat = 20
    private static let handleSide: CGFloat = 9
    /// How far from a handle's center it can still be grabbed.
    private static let reach: CGFloat = 10

    /// Where the widget is, in this view's coordinates.
    var widget = CGRect.zero { didSet { needsDisplay = true } }
    /// The corner the resize handles meet in; `nil` if the widget cannot be resized.
    var corner: Resizing.Corner? { didSet { needsDisplay = true } }
    var canDelete = false { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }

    /// Clicks go through to the widget below.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// A handle for both sides in the corner, and one for each side in the middle of the edges that meet there.
    private var handles: [(control: Control, center: CGPoint)] {
        guard let corner else { return [] }
        let x = corner.isLeading ? widget.minX : widget.maxX
        let y = corner.isTop ? widget.minY : widget.maxY
        // The corner is first: on a tiny widget it wins over the others.
        return [(.resize(width: true, height: true), CGPoint(x: x, y: y)),
                (.resize(width: true, height: false), CGPoint(x: x, y: widget.midY)),
                (.resize(width: false, height: true), CGPoint(x: widget.midX, y: y))]
    }

    /// Just outside a top corner, on the other side from the handles.
    private var deleteCenter: CGPoint {
        let isLeading = corner?.isLeading != true
        return CGPoint(x: isLeading ? widget.minX - 1 : widget.maxX + 1, y: widget.minY - 1)
    }

    /// - Parameter point: In this view's coordinates.
    func control(at point: CGPoint) -> Control? {
        func isNear(_ center: CGPoint, _ distance: CGFloat) -> Bool {
            abs(point.x - center.x) <= distance && abs(point.y - center.y) <= distance
        }
        if canDelete, isNear(deleteCenter, Self.deleteDiameter / 2 + 1) { return .delete }
        return handles.first { isNear($0.center, Self.reach) }?.control
    }

    /// The pointer that says what dragging or clicking at `point` would do.
    func cursor(at point: CGPoint) -> NSCursor {
        switch control(at: point) {
        case .delete: return .pointingHand
        case .resize(let width, let height): return resizeCursor(width: width, height: height)
        case nil: return widget.contains(point) ? .openHand : .arrow
        }
    }

    private func resizeCursor(width: Bool, height: Bool) -> NSCursor {
        guard let corner else { return .arrow }
        if #available(macOS 15.0, *) {
            let position: NSCursor.FrameResizePosition
            switch (width, height) {
            case (true, false): position = corner.isLeading ? .left : .right
            case (false, true): position = corner.isTop ? .top : .bottom
            default:
                position = corner.isTop ? (corner.isLeading ? .topLeft : .topRight)
                    : (corner.isLeading ? .bottomLeft : .bottomRight)
            }
            return .frameResize(position: position, directions: .all)
        }
        // macOS 14 has no diagonal resize pointer.
        if width && height { return .crosshair }
        return width ? .resizeLeftRight : .resizeUpDown
    }

    override func draw(_ dirtyRect: NSRect) {
        let outline = NSBezierPath(roundedRect: widget.insetBy(dx: 0.75, dy: 0.75), xRadius: 4, yRadius: 4)
        NSColor.controlAccentColor.setStroke()
        outline.lineWidth = 1.5
        outline.stroke()

        for handle in handles {
            let square = NSBezierPath(rect: CGRect(x: handle.center.x - Self.handleSide / 2,
                                                   y: handle.center.y - Self.handleSide / 2,
                                                   width: Self.handleSide, height: Self.handleSide))
            NSColor.white.setFill()
            square.fill()
            NSColor.controlAccentColor.setStroke()
            square.lineWidth = 1.5
            square.stroke()
        }
        if canDelete { drawDelete() }
    }

    private func drawDelete() {
        let frame = CGRect(x: deleteCenter.x - Self.deleteDiameter / 2, y: deleteCenter.y - Self.deleteDiameter / 2,
                           width: Self.deleteDiameter, height: Self.deleteDiameter)
        let circle = NSBezierPath(ovalIn: frame.insetBy(dx: 0.75, dy: 0.75))
        NSColor.systemRed.setFill()
        circle.fill()
        NSColor.white.setStroke()
        circle.lineWidth = 1.5
        circle.stroke()
        let configuration = NSImage.SymbolConfiguration(pointSize: 9, weight: .bold)
            .applying(.init(paletteColors: [.white]))
        guard let image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }
        image.draw(in: CGRect(x: frame.midX - image.size.width / 2, y: frame.midY - image.size.height / 2,
                              width: image.size.width, height: image.size.height),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}
