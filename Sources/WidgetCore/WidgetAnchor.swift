import CoreGraphics

/// Screen anchor used to place a widget relative to a display's visible frame.
public enum WidgetAnchor: String, CaseIterable, Sendable {
    case topLeft = "top-left"
    case topRight = "top-right"
    case bottomLeft = "bottom-left"
    case bottomRight = "bottom-right"
    case center
    /// Centered horizontally, against the top edge.
    case topCenter = "top-center"
    /// Centered horizontally, against the bottom edge.
    case bottomCenter = "bottom-center"
    /// Centered vertically, against the left edge.
    case leftCenter = "left-center"
    /// Centered vertically, against the right edge.
    case rightCenter = "right-center"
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
    /// The window frame for a widget whose visible content sits at `contentFrame` and whose window
    /// reaches `margins` further out on each side (room for shadows). `y` is up, as in AppKit.
    public static func windowFrame(contentFrame: CGRect, margins: Insets) -> CGRect {
        CGRect(x: contentFrame.minX - margins.leading, y: contentFrame.minY - margins.bottom,
               width: contentFrame.width + margins.leading + margins.trailing,
               height: contentFrame.height + margins.top + margins.bottom)
    }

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
        case .topCenter:
            x = visibleFrame.midX - size.width / 2; y = visibleFrame.maxY - size.height
        case .bottomCenter:
            x = visibleFrame.midX - size.width / 2; y = visibleFrame.minY
        case .leftCenter:
            x = visibleFrame.minX; y = visibleFrame.midY - size.height / 2
        case .rightCenter:
            x = visibleFrame.maxX - size.width; y = visibleFrame.midY - size.height / 2
        }
        return CGRect(x: x + offset.x, y: y - offset.y, width: size.width, height: size.height)
    }

    /// The reverse of ``frame(anchor:offset:size:in:)``: the offset that puts a widget at `frame`,
    /// rounded to whole points.
    public static func offset(of frame: CGRect, anchor: WidgetAnchor, in visibleFrame: CGRect) -> CGPoint {
        let home = self.frame(anchor: anchor, offset: .zero, size: frame.size, in: visibleFrame)
        // Adding zero turns -0 into 0.
        return CGPoint(x: (frame.minX - home.minX).rounded() + 0, y: (home.minY - frame.minY).rounded() + 0)
    }

    /// The anchor a widget at `frame` belongs to: the corner of the screen it is nearest to, or a
    /// centered one when it sits in the middle (within a point) in that direction.
    public static func nearestAnchor(of frame: CGRect, in visibleFrame: CGRect) -> WidgetAnchor {
        enum Side { case low, middle, high }
        func side(_ center: CGFloat, _ middle: CGFloat) -> Side {
            abs(center - middle) <= 1 ? .middle : center < middle ? .low : .high
        }
        // `y` is up: the low side is the bottom.
        switch (side(frame.midX, visibleFrame.midX), side(frame.midY, visibleFrame.midY)) {
        case (.low, .high): return .topLeft
        case (.high, .high): return .topRight
        case (.low, .low): return .bottomLeft
        case (.high, .low): return .bottomRight
        case (.middle, .middle): return .center
        case (.middle, .high): return .topCenter
        case (.middle, .low): return .bottomCenter
        case (.low, .middle): return .leftCenter
        case (.high, .middle): return .rightCenter
        }
    }

    /// The share (0...1) of `frame` that lies inside `visibleFrame`.
    public static func visibleFraction(of frame: CGRect, in visibleFrame: CGRect) -> Double {
        let area = frame.width * frame.height
        guard area > 0 else { return 1 }
        let overlap = frame.intersection(visibleFrame)
        guard !overlap.isNull else { return 0 }
        return Double((overlap.width * overlap.height) / area)
    }

    /// A message when any part of a widget is off the display, otherwise `nil`.
    ///
    /// The hint names the usual cause: offsets are measured from the anchor, with positive `y`
    /// moving down and positive `x` moving right, so a bottom or right anchor needs negative values.
    public static func offScreenWarning(name: String, anchor: WidgetAnchor, offset: CGPoint,
                                        frame: CGRect, in visibleFrame: CGRect) -> String? {
        let visible = visibleFraction(of: frame, in: visibleFrame)
        // A widget slightly cut by the edge is almost always a sign mistake, so any real overflow counts.
        guard visible < 0.995 else { return nil }
        let state = visible == 0 ? L("is outside the screen") : L("is partly outside the screen (%lld%% visible)", Int((visible * 100).rounded()))
        var hint = L("Offsets are measured from the anchor: positive x moves right, positive y moves down.")
        switch anchor {
        case .bottomLeft where offset.y > 0, .bottomRight where offset.y > 0, .bottomCenter where offset.y > 0:
            hint = L("On a bottom anchor, a positive y moves down, off the screen: use a negative y.")
        case .topRight where offset.x > 0, .bottomRight where offset.x > 0, .rightCenter where offset.x > 0:
            hint = L("On a right anchor, a positive x moves right, off the screen: use a negative x.")
        default: break
        }
        return L("%@: the widget %@ (position %@, offset x %lld, y %lld). %@", name, state, anchor.rawValue, Int(offset.x), Int(offset.y), hint)
    }
}
