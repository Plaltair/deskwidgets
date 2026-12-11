import CoreGraphics

/// Which side of a widget its edit and remove buttons go on while widgets are being arranged.
public enum ButtonSide {
    /// The side toward the middle of the screen, where there is room, unless another widget is in the way
    /// there and the other side is free.
    /// - Parameters:
    ///   - widget: Where the widget is.
    ///   - others: Where the other widgets on its display are.
    ///   - reach: How far from the widget the buttons stick out.
    ///   - visible: The usable area of the display.
    public static func isLeft(of widget: CGRect, others: [CGRect], reach: CGFloat, in visible: CGRect) -> Bool {
        func isFree(left: Bool) -> Bool {
            let strip = CGRect(x: left ? widget.minX - reach : widget.maxX, y: widget.minY,
                               width: reach, height: widget.height)
            return strip.minX >= visible.minX && strip.maxX <= visible.maxX
                && !others.contains { $0.intersects(strip) }
        }
        let preferred = widget.midX > visible.midX
        if isFree(left: preferred) { return preferred }
        return isFree(left: !preferred) ? !preferred : preferred
    }
}
