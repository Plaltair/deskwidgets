import CoreGraphics

/// Screen anchor used to place a widget relative to a display's visible frame.
public enum WidgetAnchor: String, CaseIterable, Sendable {
    case topLeft = "top-left"
    case topRight = "top-right"
    case bottomLeft = "bottom-left"
    case bottomRight = "bottom-right"
    case center
}

/// Pure placement math, kept free of AppKit so it can be unit tested.
public enum Placement {
    /// Computes the window frame for a widget of `size`.
    ///
    /// - Parameters:
    ///   - anchor: Corner or center of `visibleFrame` the widget attaches to.
    ///   - offset: Offset in points. Screen convention: positive `x` moves right,
    ///     positive `y` moves down (so `y: 24` on `top-right` leaves a 24pt margin).
    ///   - size: Widget size in points.
    ///   - visibleFrame: Display visible frame in AppKit coordinates (origin bottom-left).
    public static func frame(anchor: WidgetAnchor, offset: CGPoint, size: CGSize, in visibleFrame: CGRect) -> CGRect {
        let x: CGFloat
        let y: CGFloat
        switch anchor {
        case .topLeft:
            x = visibleFrame.minX; y = visibleFrame.maxY - size.height
        case .topRight:
            x = visibleFrame.maxX - size.width; y = visibleFrame.maxY - size.height
        case .bottomLeft:
            x = visibleFrame.minX; y = visibleFrame.minY
        case .bottomRight:
            x = visibleFrame.maxX - size.width; y = visibleFrame.minY
        case .center:
            x = visibleFrame.midX - size.width / 2; y = visibleFrame.midY - size.height / 2
        }
        return CGRect(x: x + offset.x, y: y - offset.y, width: size.width, height: size.height)
    }
}
