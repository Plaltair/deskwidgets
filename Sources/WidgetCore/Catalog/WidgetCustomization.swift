import Foundation

/// The changes a user can make to a template without touching its layout.
public struct WidgetCustomization: Equatable, Sendable {
    public enum Background: Equatable, Sendable {
        /// Whatever the template has.
        case original
        case darkGlass
        case lightGlass
        case color(FixedColor)
        case none
    }

    public static let scaleRange = 0.7...2.0

    public var name: String
    public var position: WidgetAnchor
    /// Distance in points from the left or right edge. Ignored when centered horizontally.
    public var horizontalDistance: Double
    /// Distance in points from the top or bottom edge. Ignored when centered vertically.
    public var verticalDistance: Double
    /// 1 is the template's size.
    public var scale: Double
    public var background: Background
    public var cornerRadius: Double
    /// `nil` keeps the template's accent (or the one in `config.yaml`).
    public var accent: FixedColor?

    /// A nudge away from the center, on an axis the widget was centered on to begin with.
    private var centerNudge: Offset
    private let originalPosition: WidgetAnchor

    /// Starts from what the widget already says.
    public init(for definition: WidgetDefinition) {
        name = definition.name
        position = definition.position
        originalPosition = definition.position
        centerNudge = definition.offset
        // Negative when the widget reaches past its edge.
        horizontalDistance = definition.offset.x * (Self.horizontalSign(definition.position) ?? 0) + 0
        verticalDistance = definition.offset.y * (Self.verticalSign(definition.position) ?? 0) + 0
        scale = 1
        background = .original
        cornerRadius = definition.layout.style.background?.radius ?? 14
        accent = definition.accent
    }

    public func apply(to definition: WidgetDefinition) -> WidgetDefinition {
        var result = definition
        result.name = name
        result.position = position
        result.offset = offset
        result.accent = accent
        if scale != 1 { result.layout = result.layout.scaled(by: scale) }

        let radius = scale == 1 ? cornerRadius : (cornerRadius * scale).rounded()
        var panel = result.layout.style.background ?? BackgroundSpec()
        switch background {
        case .original:
            if result.layout.style.background != nil { result.layout.style.background?.radius = radius }
            return result
        case .darkGlass:
            panel = BackgroundSpec(material: .hudWindow, radius: radius)
            result.theme = .dark
        case .lightGlass:
            panel = BackgroundSpec(material: .popover, radius: radius)
            result.theme = .light
        case .color(let color):
            panel = BackgroundSpec(color: .fixed(color), radius: radius)
            // Text follows the theme, so pick the one that can be read on this color.
            result.theme = color.isLight ? .light : .dark
        case .none:
            result.layout.style.background = nil
            return result
        }
        result.layout.style.background = panel
        return result
    }

    /// Offsets are measured from the anchor, positive to the right and down.
    private var offset: Offset {
        let x = Self.horizontalSign(position).map { horizontalDistance * $0 + 0 }
            ?? (Self.horizontalSign(originalPosition) == nil ? centerNudge.x : 0)
        let y = Self.verticalSign(position).map { verticalDistance * $0 + 0 }
            ?? (Self.verticalSign(originalPosition) == nil ? centerNudge.y : 0)
        return Offset(x: x, y: y)
    }

    /// Which way "away from the edge" goes; `nil` when centered on that axis.
    private static func horizontalSign(_ anchor: WidgetAnchor) -> Double? {
        switch anchor {
        case .topLeft, .leftCenter, .bottomLeft: return 1
        case .topRight, .rightCenter, .bottomRight: return -1
        case .topCenter, .center, .bottomCenter: return nil
        }
    }

    private static func verticalSign(_ anchor: WidgetAnchor) -> Double? {
        switch anchor {
        case .topLeft, .topCenter, .topRight: return 1
        case .bottomLeft, .bottomCenter, .bottomRight: return -1
        case .leftCenter, .center, .rightCenter: return nil
        }
    }
}

extension FixedColor {
    /// Whether dark text reads better than light text on it.
    var isLight: Bool {
        guard case .rgba(let r, let g, let b, _) = self else { return false }
        return 0.299 * r + 0.587 * g + 0.114 * b > 0.6
    }
}

extension LayoutNode {
    /// A copy with every size multiplied by `factor`.
    func scaled(by factor: Double) -> LayoutNode {
        func s(_ v: Double) -> Double { (v * factor * 10).rounded() / 10 }
        return transformed { node in
            node.style.padding = Insets(top: s(node.style.padding.top), leading: s(node.style.padding.leading),
                                        bottom: s(node.style.padding.bottom), trailing: s(node.style.padding.trailing))
            node.style.width = node.style.width.map(s)
            node.style.height = node.style.height.map(s)
            if let radius = node.style.background?.radius { node.style.background?.radius = s(radius) }
            if var shadow = node.style.shadow {
                shadow.radius = Swift.min(s(shadow.radius), 100)
                shadow.x = s(shadow.x)
                shadow.y = s(shadow.y)
                node.style.shadow = shadow
            }
            switch node.kind {
            case .vstack(var spec):
                spec.spacing = spec.spacing.map(s)
                node.kind = .vstack(spec)
            case .hstack(var spec):
                spec.spacing = spec.spacing.map(s)
                node.kind = .hstack(spec)
            case .zstack:
                break
            case .text(var spec):
                spec.font.size = s(spec.font.size)
                node.kind = .text(spec)
            case .icon(var spec):
                spec.size = s(spec.size)
                node.kind = .icon(spec)
            case .image(var spec):
                spec.radius = s(spec.radius)
                node.kind = .image(spec)
            case .bar(var spec):
                spec.height = s(spec.height)
                node.kind = .bar(spec)
            case .gauge(var spec):
                spec.size = s(spec.size)
                spec.lineWidth = s(spec.lineWidth)
                node.kind = .gauge(spec)
            case .sparkline(var spec):
                spec.lineWidth = s(spec.lineWidth)
                // Without a size of its own it has a default one, which must grow too.
                node.style.width = node.style.width ?? s(SparklineSpec.defaultSize.width)
                node.style.height = node.style.height ?? s(SparklineSpec.defaultSize.height)
                node.kind = .sparkline(spec)
            case .button(var spec):
                spec.size = s(spec.size)
                node.kind = .button(spec)
            case .shape(var spec):
                spec.lineWidth = s(spec.lineWidth)
                spec.radius = s(spec.radius)
                node.kind = .shape(spec)
            case .folder:
                break
            case .console(var spec):
                spec.size = s(spec.size)
                node.kind = .console(spec)
            case .field(var spec):
                spec.size = s(spec.size)
                node.kind = .field(spec)
            case .list(var spec):
                spec.spacing = spec.spacing.map(s)
                node.kind = .list(spec)
            case .spacer(let minLength):
                node.kind = .spacer(minLength: minLength.map(s))
            }
        }
    }
}
