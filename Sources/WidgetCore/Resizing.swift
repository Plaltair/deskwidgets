import CoreGraphics

/// The math of resizing a widget on the desktop. A side is either a fixed number of points or `nil`,
/// as big as the content: dragging down to the content's size goes back to `nil`.
public enum Resizing {
    /// How close to the content's size a side must come to follow the content again.
    public static let reach: CGFloat = 8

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
