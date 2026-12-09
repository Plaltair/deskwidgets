import CoreGraphics

/// What the resolver needs to know about a connected display.
public struct DisplayInfo: Equatable, Sendable {
    public var name: String
    public var visibleFrame: CGRect
    public init(name: String, visibleFrame: CGRect) {
        self.name = name
        self.visibleFrame = visibleFrame
    }
}

/// Picks the display a widget goes on. Pure logic, so it can be tested without screens.
public enum DisplayResolver {
    public struct Resolution: Equatable, Sendable {
        /// Position in the `displays` list.
        public var index: Int
        /// `true` when the requested display is not connected and the main display is used instead.
        public var isFallback: Bool
    }

    /// - Parameters:
    ///   - selector: The widget's `display` value.
    ///   - displays: Connected displays. **The first is the main display** (the one with the menu bar).
    /// - Returns: `nil` only when no display is connected. A missing display falls back to the main one,
    ///   so a widget is never lost; it moves back as soon as the display returns.
    public static func resolve(_ selector: DisplaySelector, in displays: [DisplayInfo]) -> Resolution? {
        guard !displays.isEmpty else { return nil }
        switch selector {
        case .main:
            return Resolution(index: 0, isFallback: false)
        case .index(let i):
            return displays.indices.contains(i)
                ? Resolution(index: i, isFallback: false)
                : Resolution(index: 0, isFallback: true)
        case .named(let name):
            if let i = displays.firstIndex(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                return Resolution(index: i, isFallback: false)
            }
            return Resolution(index: 0, isFallback: true)
        }
    }
}
