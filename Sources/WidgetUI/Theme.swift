import AppKit
import SwiftUI
import WidgetCore

/// The look a widget is rendered with: global settings, overridden by the widget's own keys.
public struct WidgetTheme: Equatable {
    public var mode: ThemeMode
    public var accent: FixedColor?
    public var fontDesign: FontDesign?
    public var fontScale: Double

    public init(mode: ThemeMode = .system, accent: FixedColor? = nil, fontDesign: FontDesign? = nil, fontScale: Double = 1) {
        self.mode = mode
        self.accent = accent
        self.fontDesign = fontDesign
        self.fontScale = fontScale
    }

    /// Global config first, then the widget's own `theme` and `accent` on top.
    public init(global: GlobalConfig, definition: WidgetDefinition) {
        self.init(mode: definition.theme ?? global.theme,
                  accent: definition.accent ?? global.accent,
                  fontDesign: global.fontDesign,
                  fontScale: global.fontScale)
    }

    /// `nil` follows the system, switching live when the user changes between light and dark.
    var appearance: NSAppearance? {
        switch mode {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

/// Everything a layout node needs to draw itself.
struct RenderContext {
    let theme: WidgetTheme
    let increasedContrast: Bool
    let reduceMotion: Bool
    let widgetFile: URL?
    var resolve: (String) -> String
    /// Carries out a button's action (templates already filled in). `nil` when nothing handles clicks, e.g. previews.
    var perform: ((ButtonInvocation) -> Void)? = nil
    /// Evaluates a template against the current data, keeping its type (for optimistic values).
    var evaluate: (String) -> TemplateValue = { .string($0) }
    /// The widget's current data, and the numbers remembered for sparklines (see ``WidgetStateStore/series``).
    var data: TemplateValue = .object([:])
    var series: [String: [Double]] = [:]

    /// The same context with extra names in the data (`item`, `index`), for one entry of a `list`.
    func scoped(_ extra: [String: TemplateValue]) -> RenderContext {
        let scopedData = data.adding(extra)
        let resolver = TemplateResolver()
        var copy = self
        copy.data = scopedData
        copy.resolve = { resolver.resolve($0, context: scopedData) }
        copy.evaluate = { OptimisticValue.evaluate($0, in: scopedData) }
        return copy
    }

    /// The accent color: the theme's, or the system's.
    var accent: Color {
        if case .rgba(let r, let g, let b, let a)? = theme.accent { return Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
        return .accentColor
    }

    func color(_ fixed: FixedColor) -> Color {
        switch fixed {
        case .rgba(let r, let g, let b, let a): return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
        case .primary: return .primary
        // With "Increase Contrast" on, secondary text becomes full-strength.
        case .secondary: return increasedContrast ? .primary : .secondary
        case .accent: return accent
        }
    }

    func color(_ value: ColorValue?, fallback: Color) -> Color {
        guard let fixed = value?.resolved(using: resolve) else { return fallback }
        return color(fixed)
    }

    /// Background of bar and gauge tracks.
    var track: Color { Color.primary.opacity(increasedContrast ? 0.4 : 0.15) }

    /// Value changes ease in, unless "Reduce Motion" is on.
    var animation: Animation? { reduceMotion ? nil : .easeOut(duration: 0.3) }

    func font(_ spec: FontSpec) -> Font {
        let design = spec.design ?? theme.fontDesign ?? .default
        return .system(size: spec.size * theme.fontScale, weight: spec.weight.swiftUI, design: design.swiftUI)
    }

    func fraction(value: String, max: Double) -> Double {
        let number = Double(resolve(value).trimmingCharacters(in: .whitespaces)) ?? 0
        return min(Swift.max(number / max, 0), 1)
    }
}

/// Loads images from disk, remembering them until the file changes.
@MainActor
enum ImageCache {
    private static var cache: [String: (modified: Date, image: NSImage)] = [:]

    static func image(at url: URL) -> NSImage? {
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        if let hit = cache[url.path], hit.modified == modified { return hit.image }
        guard let image = NSImage(contentsOf: url) else { return nil }
        cache[url.path] = (modified, image)
        return image
    }

    private static var animations: [String: (modified: Date, picture: AnimatedPicture?)] = [:]

    /// The frames of the file when it is an animated picture, `nil` for any other.
    static func animation(at url: URL) -> AnimatedPicture? {
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        if let hit = animations[url.path], hit.modified == modified { return hit.picture }
        let picture = AnimatedPicture(url: url)
        animations[url.path] = (modified, picture)
        return picture
    }
}
