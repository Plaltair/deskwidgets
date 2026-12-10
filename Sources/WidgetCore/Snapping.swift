import CoreGraphics

/// Helps to place a widget precisely while it is dragged: when it comes close to a line worth aligning
/// with, it jumps onto it. Pure math, in AppKit coordinates.
public enum Snapping {
    /// A line the widget is aligned with, to be drawn across the screen.
    public struct Guide: Equatable, Sendable {
        public enum Axis: Sendable { case vertical, horizontal }
        public let axis: Axis
        /// The `x` of a vertical line, the `y` of a horizontal one.
        public let position: CGFloat

        public init(_ axis: Axis, _ position: CGFloat) {
            self.axis = axis
            self.position = position
        }
    }

    /// Space left from the edge of the screen, the one new widgets have.
    public static let margin: CGFloat = 24
    /// Space left between two widgets placed next to each other.
    public static let gap: CGFloat = 12
    /// How close the widget must come to a line to jump onto it.
    public static let reach: CGFloat = 8

    /// Looks, separately for each direction, for the nearest of: the screen's edges, margins and center;
    /// the edges and centers of the other widgets; and a place right next to one of them.
    /// - Returns: Where the widget goes, and the lines it ended up on.
    public static func snap(_ frame: CGRect, in screen: CGRect, others: [CGRect]) -> (frame: CGRect, guides: [Guide]) {
        let x = snap(frame.minX, length: frame.width, screen: (screen.minX, screen.maxX),
                     others: others.map { ($0.minX, $0.maxX) })
        let y = snap(frame.minY, length: frame.height, screen: (screen.minY, screen.maxY),
                     others: others.map { ($0.minY, $0.maxY) })
        let result = CGRect(x: x.origin, y: y.origin, width: frame.width, height: frame.height)
        return (result, x.lines.map { Guide(.vertical, $0) } + y.lines.map { Guide(.horizontal, $0) })
    }

    private typealias Span = (min: CGFloat, max: CGFloat)

    private static func snap(_ origin: CGFloat, length: CGFloat, screen: Span, others: [Span])
        -> (origin: CGFloat, lines: [CGFloat]) {
        /// A place the widget can go, and the line that shows why.
        var places: [(origin: CGFloat, line: CGFloat)] = []
        func start(_ line: CGFloat) { places.append((line, line)) }
        func end(_ line: CGFloat) { places.append((line - length, line)) }
        func center(_ line: CGFloat) { places.append((line - length / 2, line)) }

        start(screen.min); start(screen.min + margin)
        center((screen.min + screen.max) / 2)
        end(screen.max - margin); end(screen.max)
        for other in others {
            start(other.min); end(other.max); center((other.min + other.max) / 2)
            start(other.max + gap); end(other.min - gap)
        }

        let near = places.filter { abs($0.origin - origin) <= reach }
        guard let best = near.min(by: { abs($0.origin - origin) < abs($1.origin - origin) }) else {
            return (origin, [])
        }
        // Several things can line up at once, such as two edges of widgets of the same size.
        let lines = Set(near.filter { abs($0.origin - best.origin) < 0.5 }.map(\.line))
        return (best.origin, lines.sorted())
    }
}
