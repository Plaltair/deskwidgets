import CoreGraphics

/// The math of resizing a widget by its edges and corners. A side is either a fixed number of points
/// or `nil`, as big as the content: dragging down to the content's size goes back to `nil`.
public enum Resizing {
    /// How close to the content's size a side must come to follow the content again.
    public static let reach: CGFloat = 8

    /// An edge or a corner of a widget that can be pulled.
    public struct Handle: Equatable, Sendable {
        public enum Horizontal: Sendable { case left, right }
        public enum Vertical: Sendable { case top, bottom }
        /// The side pulled to change the width, if this handle changes it.
        public let horizontal: Horizontal?
        /// The side pulled to change the height, if this handle changes it.
        public let vertical: Vertical?

        public init(_ horizontal: Horizontal?, _ vertical: Vertical?) {
            self.horizontal = horizontal
            self.vertical = vertical
        }

        public static let left = Handle(.left, nil)
        public static let right = Handle(.right, nil)
        public static let top = Handle(nil, .top)
        public static let bottom = Handle(nil, .bottom)
        public static let topLeft = Handle(.left, .top)
        public static let topRight = Handle(.right, .top)
        public static let bottomLeft = Handle(.left, .bottom)
        public static let bottomRight = Handle(.right, .bottom)

        public static let corners = [topLeft, topRight, bottomLeft, bottomRight]
        /// Corners first: where one overlaps an edge, it wins.
        public static let all = corners + [left, right, top, bottom]
    }

    /// How far from an edge, or from a corner, it can still be grabbed.
    private static let edgeGrab: CGFloat = 8
    private static let cornerGrab: CGFloat = 10
    /// How close the pointer comes before a handle shows itself.
    private static let nearEdge: CGFloat = 20
    private static let nearCorner: CGFloat = 16

    // The next three use coordinates with `y` going down.

    /// Where the square of a handle goes: a corner, or the middle of an edge.
    public static func position(of handle: Handle, in widget: CGRect) -> CGPoint {
        let x: CGFloat = handle.horizontal.map { $0 == .left ? widget.minX : widget.maxX } ?? widget.midX
        let y: CGFloat = handle.vertical.map { $0 == .top ? widget.minY : widget.maxY } ?? widget.midY
        return CGPoint(x: x, y: y)
    }

    /// What pulling at `point` would resize.
    public static func grab(at point: CGPoint, widget: CGRect) -> Handle? {
        if let corner = corner(near: point, widget: widget, within: cornerGrab) { return corner }
        guard widget.insetBy(dx: -edgeGrab, dy: -edgeGrab).contains(point) else { return nil }
        // On a tiny widget two opposite edges are both in reach: the nearer one counts.
        let edges: [(handle: Handle, distance: CGFloat)] = [
            (.left, abs(point.x - widget.minX)), (.right, abs(point.x - widget.maxX)),
            (.top, abs(point.y - widget.minY)), (.bottom, abs(point.y - widget.maxY)),
        ]
        return edges.filter { $0.distance <= edgeGrab }.min { $0.distance < $1.distance }?.handle
    }

    /// The handles to show while the pointer is at `point`: those it is coming near.
    public static func handles(near point: CGPoint, widget: CGRect) -> [Handle] {
        guard widget.insetBy(dx: -nearEdge, dy: -nearEdge).contains(point) else { return [] }
        let left = abs(point.x - widget.minX) <= nearEdge, right = abs(point.x - widget.maxX) <= nearEdge
        let top = abs(point.y - widget.minY) <= nearEdge, bottom = abs(point.y - widget.maxY) <= nearEdge
        // On a small widget everything is near everything: show them all.
        if min(widget.width, widget.height) < 3 * nearEdge {
            return left || right || top || bottom ? Handle.all : []
        }
        if let corner = corner(near: point, widget: widget, within: nearCorner) { return [corner] }
        return [(left, Handle.left), (right, .right), (top, .top), (bottom, .bottom)].filter(\.0).map(\.1)
    }

    private static func corner(near point: CGPoint, widget: CGRect, within distance: CGFloat) -> Handle? {
        Handle.corners
            .map { (handle: $0, at: position(of: $0, in: widget)) }
            .filter { abs(point.x - $0.at.x) <= distance && abs(point.y - $0.at.y) <= distance }
            .min { hypot(point.x - $0.at.x, point.y - $0.at.y) < hypot(point.x - $1.at.x, point.y - $1.at.y) }?
            .handle
    }

    /// How much the size changes when a handle is moved by `drag` (`x` right, `y` down).
    /// - Parameter centered: The widget stays centered, so it grows on both sides, twice as fast.
    public static func growth(_ handle: Handle, drag: CGSize, centered: Bool = false) -> CGSize {
        let factor: CGFloat = centered ? 2 : 1
        let width = handle.horizontal.map { $0 == .left ? -drag.width : drag.width } ?? 0
        let height = handle.vertical.map { $0 == .top ? -drag.height : drag.height } ?? 0
        return CGSize(width: width * factor, height: height * factor)
    }

    /// Where a widget is after `handle` gave it a new size: the opposite side stays where it was.
    /// Coordinates are AppKit's, with `y` going up.
    public static func frame(_ start: CGRect, resizedTo size: CGSize, by handle: Handle) -> CGRect {
        CGRect(x: handle.horizontal == .left ? start.maxX - size.width : start.minX,
               // Without a vertical side to pull, the top stays.
               y: handle.vertical == .top ? start.minY : start.maxY - size.height,
               width: size.width, height: size.height)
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
