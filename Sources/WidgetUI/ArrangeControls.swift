import AppKit
import WidgetCore

/// The outline, delete button and resize handles drawn around a widget while widgets are being arranged.
/// It only draws: the widget's view handles the mouse, asking this where things are.
///
/// A widget can be resized by pulling its edges. The square on an edge appears when the pointer comes near.
final class ArrangeControls: NSView {
    enum Control: Equatable {
        case delete
        /// A handle, with the sides it changes.
        case resize(width: Bool, height: Bool)
    }

    /// Transparent room needed around a widget, for the controls that stick out of it.
    static let room: CGFloat = 12

    private static let deleteDiameter: CGFloat = 20
    /// How far from an edge, or from the corner, it can still be grabbed.
    private static let edgeReach: CGFloat = 8
    private static let cornerReach: CGFloat = 10
    /// How close the pointer comes before a square appears.
    private static let nearEdge: CGFloat = 20
    private static let nearCorner: CGFloat = 16

    private static let both = Control.resize(width: true, height: true)
    private static let widthOnly = Control.resize(width: true, height: false)
    private static let heightOnly = Control.resize(width: false, height: true)

    private let squares = [both, widthOnly, heightOnly].map { (control: $0, view: HandleSquare()) }

    /// Where the widget is, in this view's coordinates.
    var widget = CGRect.zero { didSet { placeSquares(); needsDisplay = true } }
    /// The corner the resize handles meet in; `nil` if the widget cannot be resized.
    var corner: Resizing.Corner? { didSet { placeSquares(); showSquares() } }
    var canDelete = false { didSet { needsDisplay = true } }
    /// Where the pointer is, in this view's coordinates; `nil` when it is elsewhere.
    var pointer: CGPoint? { didSet { showSquares() } }
    /// The handle being dragged, the only one shown meanwhile.
    var dragged: Control? { didSet { showSquares() } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for square in squares {
            square.view.alphaValue = 0
            addSubview(square.view)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    /// Clicks go through to the widget below.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Where the two edges that can be pulled meet.
    private var cornerPoint: CGPoint? {
        corner.map { CGPoint(x: $0.isLeading ? widget.minX : widget.maxX, y: $0.isTop ? widget.minY : widget.maxY) }
    }

    private func center(of control: Control) -> CGPoint? {
        guard let point = cornerPoint else { return nil }
        switch control {
        case Self.widthOnly: return CGPoint(x: point.x, y: widget.midY)
        case Self.heightOnly: return CGPoint(x: widget.midX, y: point.y)
        default: return point
        }
    }

    /// The handles whose squares are showing.
    var shownHandles: [Control] {
        if let dragged { return [dragged] }
        guard let pointer, let point = cornerPoint else { return [] }
        let dx = abs(pointer.x - point.x), dy = abs(pointer.y - point.y)
        let around = widget.insetBy(dx: -Self.nearEdge, dy: -Self.nearEdge)
        guard around.contains(pointer) else { return [] }
        let nearSide = dx <= Self.nearEdge, nearBase = dy <= Self.nearEdge
        // On a small widget everything is near everything: show them all.
        if min(widget.width, widget.height) < 3 * Self.nearEdge {
            return nearSide || nearBase ? [Self.both, Self.widthOnly, Self.heightOnly] : []
        }
        if dx <= Self.nearCorner && dy <= Self.nearCorner { return [Self.both] }
        return (nearSide ? [Self.widthOnly] : []) + (nearBase ? [Self.heightOnly] : [])
    }

    private func placeSquares() {
        for square in squares {
            guard let center = center(of: square.control) else { continue }
            square.view.frame.origin = CGPoint(x: center.x - HandleSquare.side / 2, y: center.y - HandleSquare.side / 2)
        }
    }

    private func showSquares() {
        let shown = shownHandles
        for square in squares {
            let alpha: CGFloat = shown.contains(square.control) ? 1 : 0
            guard square.view.target != alpha else { continue }
            square.view.target = alpha
            NSAnimationContext.runAnimationGroup { context in
                context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.12
                square.view.animator().alphaValue = alpha
            }
        }
    }

    private var deleteCenter: CGPoint {
        // Just outside a top corner, on the other side from the handles.
        let isLeading = corner?.isLeading != true
        return CGPoint(x: isLeading ? widget.minX - 1 : widget.maxX + 1, y: widget.minY - 1)
    }

    /// - Parameter point: In this view's coordinates.
    func control(at point: CGPoint) -> Control? {
        func isNear(_ center: CGPoint, _ distance: CGFloat) -> Bool {
            abs(point.x - center.x) <= distance && abs(point.y - center.y) <= distance
        }
        if canDelete, isNear(deleteCenter, Self.deleteDiameter / 2 + 1) { return .delete }
        guard let meet = cornerPoint else { return nil }
        if isNear(meet, Self.cornerReach) { return Self.both }
        let around = widget.insetBy(dx: -Self.edgeReach, dy: -Self.edgeReach)
        guard around.contains(point) else { return nil }
        if abs(point.x - meet.x) <= Self.edgeReach { return Self.widthOnly }
        if abs(point.y - meet.y) <= Self.edgeReach { return Self.heightOnly }
        return nil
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

/// The classic white square of a resize handle.
private final class HandleSquare: NSView {
    static let side: CGFloat = 9
    /// The opacity it has or is fading to.
    var target: CGFloat = 0

    init() { super.init(frame: CGRect(x: 0, y: 0, width: Self.side, height: Self.side)) }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let square = NSBezierPath(rect: bounds.insetBy(dx: 0.75, dy: 0.75))
        NSColor.white.setFill()
        square.fill()
        NSColor.controlAccentColor.setStroke()
        square.lineWidth = 1.5
        square.stroke()
    }
}
