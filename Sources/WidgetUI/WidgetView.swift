import AppKit
import SwiftUI
import WidgetCore
import WidgetRuntime

/// Renders a widget's layout tree, re-rendering when its data changes.
public struct WidgetView: View {
    private let definition: WidgetDefinition
    private let theme: WidgetTheme
    private let widgetFile: URL?
    private let performAction: ((ButtonInvocation) -> Void)?
    @ObservedObject private var store: WidgetStateStore
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - definition: The parsed widget.
    ///   - store: Holds the script data that `{{ }}` templates read.
    ///   - theme: Appearance, accent and font settings.
    ///   - widgetFile: The widget's YAML file; images are looked up next to it.
    ///   - performAction: Called when a button is clicked, with templates already filled in.
    @MainActor
    public init(definition: WidgetDefinition, store: WidgetStateStore,
                theme: WidgetTheme = WidgetTheme(), widgetFile: URL? = nil,
                performAction: ((ButtonInvocation) -> Void)? = nil) {
        self.performAction = performAction
        self.definition = definition
        self.store = store
        self.theme = theme
        self.widgetFile = widgetFile
        store.trackSeries(definition.layout.sparklineSeries)
    }

    /// Renders without live data: templates see an empty object.
    @MainActor
    public init(definition: WidgetDefinition) {
        self.init(definition: definition, store: WidgetStateStore())
    }

    public var body: some View {
        let context = RenderContext(theme: theme, increasedContrast: contrast == .increased,
                                    reduceMotion: reduceMotion, widgetFile: widgetFile,
                                    resolve: { store.resolve($0) }, perform: performAction,
                                    evaluate: { store.evaluate($0) },
                                    data: store.context, series: store.series)
        let margins = definition.layout.shadowMargins
        LayoutView(node: definition.layout, context: context)
            // Transparent room for the shadows that would otherwise be cut off at the window's edge.
            .padding(EdgeInsets(top: margins.top, leading: margins.leading, bottom: margins.bottom, trailing: margins.trailing))
            .fixedSize()
    }
}

private struct HighlightedElementKey: EnvironmentKey {
    static let defaultValue: LayoutPath? = nil
}

extension EnvironmentValues {
    /// The element the editor has selected, drawn with an outline in its preview. `nil` on the desktop.
    var highlightedElement: LayoutPath? {
        get { self[HighlightedElementKey.self] }
        set { self[HighlightedElementKey.self] = newValue }
    }
}

struct LayoutView: View {
    let node: LayoutNode
    let context: RenderContext
    /// Where this node is in the widget's tree, so the editor can mark the selected one.
    var path: LayoutPath = []
    @Environment(\.highlightedElement) private var highlighted

    /// `visible` leaves a component out altogether, so a stack does not keep room (or spacing) for it.
    private var isShown: Bool { node.style.visible.map { context.evaluate($0).isTruthy } ?? true }

    @ViewBuilder var body: some View {
        if isShown { shown }
    }

    private var shown: some View {
        content
            .modifier(StyleModifier(style: node.style, context: context, alignment: frameAlignment))
            .overlay {
                if highlighted == path {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                        .background(RoundedRectangle(cornerRadius: 4).fill(Color.accentColor.opacity(0.1)))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            // Content gets the space it needs before spacers do; otherwise a spacer in the same row
            // would squeeze text into an equal share and truncate it. Set on the outermost view,
            // which is the one the parent stack reads.
            .layoutPriority(isSpacer ? 0 : 1)
    }

    private var isSpacer: Bool {
        if case .spacer = node.kind { return true }
        return false
    }

    /// With a fixed `width`/`height`, a vstack keeps its content on the side its `alignment` names,
    /// and an hstack starts at the leading edge.
    private var frameAlignment: Alignment {
        switch node.kind {
        case .vstack(let spec):
            switch spec.alignment {
            case .leading: return .leading
            case .trailing: return .trailing
            default: return .center
            }
        case .hstack(let spec):
            // Horizontally, content starts at the leading edge of a fixed-width row.
            switch spec.alignment {
            case .top: return Alignment(horizontal: .leading, vertical: .top)
            case .bottom: return Alignment(horizontal: .leading, vertical: .bottom)
            default: return .leading
            }
        case .zstack(let spec):
            // A fixed size keeps the layers where the stack's alignment puts them, not in the middle.
            return spec.alignment.swiftUI
        default:
            return .center
        }
    }

    @ViewBuilder private var content: some View {
        switch node.kind {
        case .vstack(let spec):
            VStack(alignment: spec.alignment.horizontal, spacing: spec.spacing.map { CGFloat($0) }) { children(spec.children) }
        case .hstack(let spec):
            HStack(alignment: spec.alignment.vertical, spacing: spec.spacing.map { CGFloat($0) }) { children(spec.children) }
        case .zstack(let spec):
            ZStack(alignment: spec.alignment.swiftUI) { children(spec.children) }
        case .text(let spec):
            Text(context.resolve(spec.value))
                .font(context.font(spec.font))
                .foregroundStyle(context.color(spec.color, fallback: .primary))
                .lineLimit(spec.lineLimit)
        case .icon(let spec):
            Image(systemName: context.resolve(spec.name))
                .font(.system(size: spec.size * context.theme.fontScale, weight: spec.weight.swiftUI))
                .foregroundStyle(context.color(spec.color, fallback: .primary))
                .accessibilityHidden(true)
        case .image(let spec):
            ImageNodeView(spec: spec, style: node.style, context: context)
        case .bar(let spec):
            BarView(spec: spec, context: context)
        case .gauge(let spec):
            GaugeView(spec: spec, context: context)
        case .button(let spec):
            ButtonNodeView(spec: spec, context: context)
        case .field(let spec):
            FieldNodeView(spec: spec, context: context)
        case .console(let spec):
            ConsoleNodeView(spec: spec, context: context)
        case .folder(let spec):
            FolderNodeView(spec: spec, context: context)
        case .shape(let spec):
            ShapeNodeView(spec: spec, context: context)
        case .sparkline(let spec):
            SparklineView(spec: spec, style: node.style, context: context)
        case .list(let spec):
            ListView(spec: spec, context: context)
        case .spacer(let minLength):
            Spacer(minLength: minLength.map { CGFloat($0) })
        }
    }

    private func children(_ nodes: [LayoutNode]) -> some View {
        ForEach(Array(nodes.enumerated()), id: \.offset) { index, child in
            LayoutView(node: child, context: context, path: path + [index])
        }
    }
}

/// A clickable button. Clicks go to ``RenderContext/perform``; the view itself never runs anything.
struct ButtonNodeView: View {
    let spec: ButtonSpec
    let context: RenderContext

    var body: some View {
        let tint = context.color(spec.color, fallback: .primary)
        let text = spec.label.map { context.resolve($0) }
        Button {
            context.perform?(ButtonInvocation(action: spec.action.resolvingTemplates(context.resolve),
                                              optimistic: spec.optimistic.mapValues(context.evaluate)))
        } label: {
            HStack(spacing: 6) {
                if let icon = spec.icon {
                    Image(systemName: context.resolve(icon))
                        .font(.system(size: spec.size * context.theme.fontScale, weight: .semibold))
                }
                if let text, !text.isEmpty {
                    Text(text)
                        .font(.system(size: spec.size * context.theme.fontScale, weight: .medium,
                                      design: (context.theme.fontDesign ?? .default).swiftUI))
                }
            }
            .foregroundStyle(tint)
            .padding(.horizontal, spec.look == .filled ? 10 : 2)
            .padding(.vertical, spec.look == .filled ? 5 : 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(WidgetButtonStyle(look: spec.look, increasedContrast: context.increasedContrast,
                                       reduceMotion: context.reduceMotion))
        .help(spec.help ?? "")
        // VoiceOver reads what is on the button; `help` is the hint, or the label of an icon-only button.
        .accessibilityLabel(Text(text.flatMap { $0.isEmpty ? nil : $0 } ?? spec.help ?? ""))
        .accessibilityHint(Text(text.flatMap { $0.isEmpty ? nil : $0 } != nil ? (spec.help ?? "") : ""))
    }
}

/// A line of text. Return hands it to the widget's script (see ``FieldSpec``) and empties the field.
struct FieldNodeView: View {
    let spec: FieldSpec
    let context: RenderContext
    @State private var text = ""

    var body: some View {
        TextField(spec.placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: spec.size * context.theme.fontScale,
                          design: (context.theme.fontDesign ?? .default).swiftUI))
            .padding(.horizontal, spec.look == .filled ? 10 : 0)
            .padding(.vertical, spec.look == .filled ? 5 : 0)
            .background {
                if spec.look == .filled { Capsule().fill(Color.primary.opacity(context.increasedContrast ? 0.3 : 0.12)) }
            }
            .onSubmit {
                let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !line.isEmpty else { return }
                context.perform?(spec.invocation(for: line))
                text = ""
            }
            .accessibilityLabel(Text(spec.placeholder))
    }
}

/// Soft background for `filled`; both looks dim while pressed.
struct WidgetButtonStyle: ButtonStyle {
    let look: ButtonLook
    let increasedContrast: Bool
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        let base = increasedContrast ? 0.3 : 0.12
        configuration.label
            .background {
                if look == .filled {
                    Capsule().fill(Color.primary.opacity(configuration.isPressed ? base * 2 : base))
                }
            }
            .opacity(look == .plain && configuration.isPressed ? 0.5 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct BarView: View {
    let spec: BarSpec
    let context: RenderContext

    var body: some View {
        let fraction = context.fraction(value: spec.value, max: spec.max)
        let tint = context.color(spec.color, fallback: context.accent)
        Capsule()
            .fill(context.track)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule().fill(tint).frame(width: proxy.size.width * fraction)
                }
            }
            .frame(minWidth: 60, minHeight: spec.height, maxHeight: spec.height)
            .animation(context.animation, value: fraction)
            .accessibilityElement()
            .accessibilityValue(Text(L("%lld percent", Int((fraction * 100).rounded()))))
    }
}

struct GaugeView: View {
    let spec: GaugeSpec
    let context: RenderContext

    var body: some View {
        let fraction = context.fraction(value: spec.value, max: spec.max)
        let tint = context.color(spec.color, fallback: context.accent)
        ZStack {
            Circle().stroke(context.track, lineWidth: spec.lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(tint, style: StrokeStyle(lineWidth: spec.lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if let label = spec.label {
                Text(context.resolve(label))
                    .font(.system(size: spec.size * 0.26 * context.theme.fontScale, weight: .semibold,
                                  design: (context.theme.fontDesign ?? .rounded).swiftUI))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(spec.lineWidth + 2)
            }
        }
        .padding(spec.lineWidth / 2)
        .frame(width: spec.size, height: spec.size)
        .animation(context.animation, value: fraction)
        .accessibilityElement()
        .accessibilityValue(Text(L("%lld percent", Int((fraction * 100).rounded()))))
    }
}

struct ImageNodeView: View {
    let spec: ImageSpec
    let style: Style
    let context: RenderContext
    @Environment(\.pictureOverrides) private var pictureOverrides

    private var transition: AnyTransition {
        switch spec.transition {
        case .none: return .identity
        case .fade: return .opacity
        case .slide: return .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity))
        case .scale: return .scale(scale: 0.92).combined(with: .opacity)
        }
    }

    var body: some View {
        if let url = pictureURL(), let animation = ImageCache.animation(at: url) {
            PlayablePicture(animation: animation, spec: spec, style: style, context: context,
                            framed: { framed($0, natural: animation.pixelSize) })
        } else if let url = pictureURL(), let image = ImageCache.image(at: url) {
            framed(Image(nsImage: image), natural: image.size)
        } else {
            // Missing file, or a path outside the widget's folder.
            Image(systemName: "photo")
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text(L("Image not found")))
        }
    }

    private func framed(_ picture: Image, natural: CGSize) -> some View {
        let bothUnset = style.width == nil && style.height == nil
        // The picture gets its own frame, then is clipped to it: with `fill`, the part that does not
        // fit is cut off instead of spilling out of the widget.
        return ZStack {
            picture
                .resizable()
                .aspectRatio(contentMode: spec.fit == .fill ? .fill : .fit)
                .frame(width: style.width.map { CGFloat($0) } ?? (bothUnset ? natural.width : nil),
                       height: style.height.map { CGFloat($0) } ?? (bothUnset ? natural.height : nil))
                .clipShape(RoundedRectangle(cornerRadius: spec.radius, style: .continuous))
                .id(context.resolve(spec.path))
                .transition(transition)
        }
        // The change is animated as `transition`/`duration` say, unless the user asked for reduced motion.
        .animation(context.reduceMotion || spec.transition == .none ? nil : .easeInOut(duration: spec.duration),
                   value: context.resolve(spec.path))
    }

    private func pictureURL() -> URL? {
        if let file = pictureOverrides[context.resolve(spec.path)] { return file }
        guard let widgetFile = context.widgetFile else { return nil }
        return ScriptPath.resolve(context.resolve(spec.path), widgetFile: widgetFile)
    }
}

/// An animated picture: still on `frame`, moving only while the pointer is over it (`play: hover`) or
/// between two clicks (`play: click`). The timeline runs only while it plays, and never with Reduce Motion.
struct PlayablePicture<Framed: View>: View {
    let animation: AnimatedPicture
    let spec: ImageSpec
    let style: Style
    let context: RenderContext
    let framed: (Image) -> Framed
    @State private var startedAt: Date?

    private var stillIndex: Int { min(spec.frame, animation.count) - 1 }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: startedAt == nil)) { timeline in
            let index = startedAt.map { animation.index(at: timeline.date.timeIntervalSince($0)) } ?? stillIndex
            if let frame = animation.frame(index) {
                framed(Image(decorative: frame, scale: 1))
            }
        }
        // SwiftUI's `onHover` does nothing in a window that is not the active one, which a widget's hardly ever is.
        .overlay(PointerTracker { inside in
            guard spec.play == .hover, !context.reduceMotion else { return }
            startedAt = inside ? Date() : nil
        })
        .onTapGesture {
            guard spec.play == .click, !context.reduceMotion else { return }
            startedAt = startedAt == nil ? Date() : nil
        }
        .onChange(of: context.reduceMotion) { _, reduce in if reduce { startedAt = nil } }
    }
}

struct StyleModifier: ViewModifier {
    let style: Style
    let context: RenderContext
    var alignment: Alignment = .center

    func body(content: Content) -> some View {
        content
            .padding(EdgeInsets(top: style.padding.top, leading: style.padding.leading,
                                bottom: style.padding.bottom, trailing: style.padding.trailing))
            .frame(width: style.width.map { CGFloat($0) }, height: style.height.map { CGFloat($0) }, alignment: alignment)
            .background { backgroundView }
            .modifier(RotationModifier(spec: style.rotate, context: context))
            .opacity(style.opacity)
            .modifier(ShadowModifier(shadow: style.shadow, context: context))
    }

    @ViewBuilder private var backgroundView: some View {
        if let bg = style.background {
            ZStack {
                if let material = bg.material { VisualEffectView(material: material.appKit, radius: bg.radius) }
                if let fixed = bg.color?.resolved(using: context.resolve) { context.color(fixed) }
                if let gradient = bg.gradient { gradientView(gradient) }
            }
            .clipShape(RoundedRectangle(cornerRadius: bg.radius, style: .continuous))
        }
    }
}

extension StyleModifier {
    /// Colors that are not valid after templates are filled in are skipped, so the rest still shows.
    @ViewBuilder func gradientView(_ spec: GradientSpec) -> some View {
        let colors = spec.colors.compactMap { $0.resolved(using: context.resolve) }.map { context.color($0) }
        if colors.count >= 2 {
            let points = spec.unitPoints
            LinearGradient(colors: colors,
                           startPoint: UnitPoint(x: points.start.x, y: points.start.y),
                           endPoint: UnitPoint(x: points.end.x, y: points.end.y))
        }
    }
}

struct ShadowModifier: ViewModifier {
    let shadow: ShadowSpec?
    let context: RenderContext

    func body(content: Content) -> some View {
        if let shadow {
            content.shadow(color: context.color(shadow.color, fallback: .black.opacity(0.5)),
                           radius: shadow.radius, x: shadow.x, y: shadow.y)
        } else {
            content
        }
    }
}

/// On the desktop a material blurs what is behind the widget's window. A preview inside another
/// window sets this, so that it blurs the preview's own backdrop instead.
private struct MaterialBlendsWithinWindowKey: EnvironmentKey {
    static let defaultValue = false
}

private struct PictureOverridesKey: EnvironmentKey {
    static let defaultValue: [String: URL] = [:]
}

extension EnvironmentValues {
    /// Files to show for some image paths. Only the editor sets it, for pictures that are chosen but not
    /// copied into the widget's folder yet.
    var pictureOverrides: [String: URL] {
        get { self[PictureOverridesKey.self] }
        set { self[PictureOverridesKey.self] = newValue }
    }

    var materialBlendsWithinWindow: Bool {
        get { self[MaterialBlendsWithinWindowKey.self] }
        set { self[MaterialBlendsWithinWindowKey.self] = newValue }
    }
}

struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    /// Corner radius of the blur. The blur is drawn by the window server, so a SwiftUI clip alone can leave
    /// its corners square after the widget changes size; AppKit's own `maskImage` is what it follows.
    var radius: Double = 0

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = context.environment.materialBlendsWithinWindow ? .withinWindow : .behindWindow
        view.state = .active
        view.material = material
        view.maskImage = Self.mask(radius: radius)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.maskImage = Self.mask(radius: radius)
    }

    /// A stretchable rounded rectangle: only the corners keep their size.
    private static func mask(radius: Double) -> NSImage? {
        guard radius > 0 else { return nil }
        let edge = CGFloat(radius) * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: CGFloat(radius), yRadius: CGFloat(radius)).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: CGFloat(radius), left: CGFloat(radius),
                                       bottom: CGFloat(radius), right: CGFloat(radius))
        image.resizingMode = .stretch
        return image
    }
}


/// One copy of the `item` layout per entry of the list in the data.
struct ListView: View {
    let spec: ListSpec
    let context: RenderContext

    private var entries: [TemplateValue] {
        if let range = spec.range { return (0..<range).map { .number(Double($0)) } }
        return context.evaluate(spec.items).listEntries(limit: spec.limit)
    }

    var body: some View {
        let spacing = spec.spacing.map { CGFloat($0) }
        switch spec.direction {
        case .column: VStack(alignment: .leading, spacing: spacing) { rows }
        case .row: HStack(spacing: spacing) { rows }
        case .layers: ZStack { rows }
        }
    }

    private var rows: some View {
        ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
            LayoutView(node: spec.item,
                       context: context.scoped(["item": entry, "index": .number(Double(index)),
                                                "number": .number(Double(index + 1))]))
        }
    }
}

/// A line through the numbers, scaled to the box (or to `min`/`max` when given).
struct SparklineView: View {
    let spec: SparklineSpec
    let style: Style
    let context: RenderContext

    private var numbers: [Double] {
        if let values = spec.values {
            return context.evaluate(values).numbers
        }
        return spec.value.flatMap { context.series[$0] } ?? []
    }

    var body: some View {
        let numbers = numbers
        let tint = context.color(spec.color, fallback: context.accent)
        let width = style.width ?? SparklineSpec.defaultSize.width
        let height = style.height ?? SparklineSpec.defaultSize.height
        ZStack {
            if spec.fill {
                SparklinePath(numbers: numbers, min: spec.min, max: spec.max, closed: true)
                    .fill(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
            }
            SparklinePath(numbers: numbers, min: spec.min, max: spec.max, closed: false)
                .stroke(tint, style: StrokeStyle(lineWidth: spec.lineWidth, lineCap: .round, lineJoin: .round))
        }
        .frame(width: width, height: height)
        .accessibilityElement()
        .accessibilityLabel(L("Trend"))
        .accessibilityValue(numbers.last.map { TemplateValue.number($0).displayString } ?? L("No numbers yet"))
    }
}

struct SparklinePath: Shape {
    let numbers: [Double]
    let min: Double?
    let max: Double?
    let closed: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard numbers.count >= 2 else { return path }
        let low = min ?? numbers.min() ?? 0
        var high = max ?? numbers.max() ?? 1
        if high <= low { high = low + 1 }
        // Keep the line's thickness inside the box.
        let inset: CGFloat = 1.5
        let h = rect.height - inset * 2
        func point(_ i: Int) -> CGPoint {
            let x = rect.minX + rect.width * CGFloat(i) / CGFloat(numbers.count - 1)
            let fraction = Swift.min(Swift.max((numbers[i] - low) / (high - low), 0), 1)
            return CGPoint(x: x, y: rect.maxY - inset - h * CGFloat(fraction))
        }
        path.move(to: point(0))
        for i in 1..<numbers.count { path.addLine(to: point(i)) }
        if closed {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}

/// Tells when the pointer is over the view it is laid over, even if its window is not the active one.
/// It never takes a click: those go to whatever is under it.
struct PointerTracker: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> TrackerView {
        let view = TrackerView()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: TrackerView, context: Context) { view.onChange = onChange }

    final class TrackerView: NSView {
        var onChange: ((Bool) -> Void)?
        private var area: NSTrackingArea?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let area { removeTrackingArea(area) }
            let new = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
            addTrackingArea(new)
            area = new
        }

        override func mouseEntered(with event: NSEvent) { onChange?(true) }
        override func mouseExited(with event: NSEvent) { onChange?(false) }
    }
}
