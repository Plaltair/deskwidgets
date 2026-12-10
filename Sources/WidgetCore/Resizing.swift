import CoreGraphics

/// The math of resizing a widget on the desktop. A side is either a fixed number of points or `nil`,
/// as big as the content: dragging down to the content's size goes back to `nil`.
public enum Resizing {
    /// How close to the content's size a side must come to follow the content again.
    public static let reach: CGFloat = 8

    /// The sides a handle changes.
    public struct Sides: Equatable, Sendable {
        public let width: Bool
        public let height: Bool

        public init(width: Bool, height: Bool) {
            self.width = width
            self.height = height
        }

        public static let both = Sides(width: true, height: true)
        public static let widthOnly = Sides(width: true, height: false)
        public static let heightOnly = Sides(width: false, height: true)
    }

    /// How far from an edge, or from the corner, it can still be grabbed.
    private static let edgeGrab: CGFloat = 8
    private static let cornerGrab: CGFloat = 10
    /// How close the pointer comes before a handle shows itself.
    private static let nearEdge: CGFloat = 20
    private static let nearCorner: CGFloat = 16

    /// What pulling at `point` would resize. Coordinates have `y` going down.
    /// - Parameters:
    ///   - widget: Where the widget is.
    ///   - corner: The corner where the two edges that can be pulled meet.
    public static func grab(at point: CGPoint, widget: CGRect, corner: Corner) -> Sides? {
        let meet = meeting(widget, corner)
        let dx = abs(point.x - meet.x), dy = abs(point.y - meet.y)
        if dx <= cornerGrab && dy <= cornerGrab { return .both }
        guard widget.insetBy(dx: -edgeGrab, dy: -edgeGrab).contains(point) else { return nil }
        if dx <= edgeGrab { return .widthOnly }
        if dy <= edgeGrab { return .heightOnly }
        return nil
    }

    /// The handles to show while the pointer is at `point`: those it is coming near.
    public static func handles(near point: CGPoint, widget: CGRect, corner: Corner) -> [Sides] {
        guard widget.insetBy(dx: -nearEdge, dy: -nearEdge).contains(point) else { return [] }
        let meet = meeting(widget, corner)
        let dx = abs(point.x - meet.x), dy = abs(point.y - meet.y)
        let nearSide = dx <= nearEdge, nearBase = dy <= nearEdge
        // On a small widget everything is near everything: show them all.
        if min(widget.width, widget.height) < 3 * nearEdge {
            return nearSide || nearBase ? [.both, .widthOnly, .heightOnly] : []
        }
        if dx <= nearCorner && dy <= nearCorner { return [.both] }
        return (nearSide ? [.widthOnly] : []) + (nearBase ? [.heightOnly] : [])
    }

    /// Where the square of a handle goes: the corner, or the middle of an edge.
    public static func position(of sides: Sides, widget: CGRect, corner: Corner) -> CGPoint {
        let meet = meeting(widget, corner)
        return CGPoint(x: sides.width ? meet.x : widget.midX, y: sides.height ? meet.y : widget.midY)
    }

    private static func meeting(_ widget: CGRect, _ corner: Corner) -> CGPoint {
        CGPoint(x: corner.isLeading ? widget.minX : widget.maxX, y: corner.isTop ? widget.minY : widget.maxY)
    }

    /// A corner of a widget.
    public struct Corner: Equatable, Sendable {
        public let isLeading: Bool
        public let isTop: Bool

        public init(isLeading: Bool, isTop: Bool) {
            self.isLeading = isLeading
            self.isTop = isTop
        }
    }

    /// Where the resize handle goes: away from the anchor, so the widget grows into the screen
    /// while the side it is anchored by stays still.
    public static func handle(for anchor: WidgetAnchor) -> Corner {
        Corner(isLeading: [.topRight, .rightCenter, .bottomRight].contains(anchor),
               isTop: [.bottomLeft, .bottomCenter, .bottomRight].contains(anchor))
    }

    /// How much the size changes when the handle is moved by `drag` (`x` right, `y` down).
    /// A widget centered in a direction grows on both sides, so twice as fast.
    public static func growth(anchor: WidgetAnchor, drag: CGSize) -> CGSize {
        let corner = handle(for: anchor)
        let across: CGFloat = [.topCenter, .center, .bottomCenter].contains(anchor) ? 2 : 1
        let down: CGFloat = [.leftCenter, .center, .rightCenter].contains(anchor) ? 2 : 1
        return CGSize(width: drag.width * across * (corner.isLeading ? -1 : 1),
                      height: drag.height * down * (corner.isTop ? -1 : 1))
    }

    /// One side after dragging.
    /// - Parameters:
    ///   - fixed: What it was set to before the drag.
    ///   - start: How long it was on screen then.
    ///   - growth: How much longer the drag makes it.
    ///   - content: How long the content needs it to be.
    ///   - limit: The longest it can be, such as the width of the screen.
    /// - Returns: The new fixed length, or `nil` to fit the content.
    public static func side(fixed: Double?, start: CGFloat, growth: CGFloat, content: CGFloat, limit: CGFloat) -> Double? {
        // A drag along the other side leaves this one alone.
        guard abs(growth) >= reach / 2 else { return fixed }
        let wanted = min(start + growth, limit)
        return wanted <= content + reach ? nil : Double(wanted.rounded())
    }
}
