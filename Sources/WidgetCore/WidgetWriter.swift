import Foundation
import Yams

/// Turns a ``WidgetDefinition`` back into widget YAML, the reverse of ``WidgetParser``.
///
/// Parsing the result gives back the same definition. Values equal to their default are left out,
/// so the file stays short. Comments and formatting of a hand-written file are not part of a
/// definition, so writing over such a file loses them.
///
/// Colors are written as `#RRGGBB` or `#RRGGBBAA`, so a color built in code is rounded to 8 bits
/// per channel.
public enum WidgetWriter {
    /// The YAML text for `definition`.
    /// - Throws: `YamlError` if the text cannot be produced.
    public static func yaml(for definition: WidgetDefinition) throws -> String {
        try Yams.serialize(node: widget(definition), width: -1, allowUnicode: true)
    }

    // MARK: Widget

    private static func widget(_ w: WidgetDefinition) -> Node {
        var map = Fields()
        map.add("name", text(w.name))
        map.add("position", text(w.position.rawValue))
        if w.offset != .zero {
            map.add("offset", flow([("x", number(w.offset.x)), ("y", number(w.offset.y))]))
        }
        switch w.display {
        case .main: break
        case .index(let i): map.add("display", number(Double(i)))
        case .named(let name): map.add("display", text(name))
        }
        if w.clickThrough { map.add("click_through", bool(true)) }
        if let theme = w.theme { map.add("theme", text(theme.rawValue)) }
        if let accent = w.accent { map.add("accent", text(string(accent))) }
        if let source = w.source { map.add("source", self.source(source)) }
        map.add("layout", layout(w.layout))
        return map.node
    }

    private static func source(_ s: SourceSpec) -> Node {
        let standard = SourceSpec(script: s.script)
        var map = Fields()
        map.add("script", text(s.script))
        map.add("interval", text(duration(s.interval)))
        if s.timeout != standard.timeout { map.add("timeout", text(duration(s.timeout))) }
        if s.format != standard.format { map.add("format", text(s.format.rawValue)) }
        if !s.on.isEmpty { map.add("on", sequence(s.on.map(event))) }
        return map.node
    }

    private static func event(_ e: SourceEvent) -> Node {
        switch e {
        case .file(let path): return mapping([("file", text(path))], style: .flow)
        default: return text(e.name ?? "")
        }
    }

    // MARK: Layout

    private static func layout(_ node: LayoutNode) -> Node {
        var map = Fields()
        // Children go last, after the style, so a container reads top-down.
        var children: [(String, Node)] = []

        switch node.kind {
        case .vstack(let s), .hstack(let s):
            if case .vstack = node.kind { map.add("type", text("vstack")) } else { map.add("type", text("hstack")) }
            if s.alignment != .center { map.add("alignment", text(s.alignment.rawValue)) }
            if let spacing = s.spacing { map.add("spacing", number(spacing)) }
            if !s.children.isEmpty { children.append(("children", sequence(s.children.map(layout)))) }

        case .zstack(let s):
            map.add("type", text("zstack"))
            if s.alignment != .center { map.add("alignment", text(s.alignment.rawValue)) }
            if !s.children.isEmpty { children.append(("children", sequence(s.children.map(layout)))) }

        case .text(let s):
            map.add("type", text("text"))
            map.add("value", text(s.value))
            if let font = font(s.font) { map.add("font", font) }
            if let c = s.color { map.add("color", color(c)) }
            if let limit = s.lineLimit { map.add("line_limit", number(Double(limit))) }

        case .icon(let s):
            let standard = IconSpec(name: s.name)
            map.add("type", text("icon"))
            map.add("name", text(s.name))
            if s.size != standard.size { map.add("size", number(s.size)) }
            if s.weight != standard.weight { map.add("weight", text(s.weight.rawValue)) }
            if let c = s.color { map.add("color", color(c)) }

        case .image(let s):
            let standard = ImageSpec(path: s.path)
            map.add("type", text("image"))
            map.add("path", text(s.path))
            if s.fit != standard.fit { map.add("fit", text(s.fit.rawValue)) }
            if s.radius != standard.radius { map.add("radius", number(s.radius)) }
            if s.transition != standard.transition { map.add("transition", text(s.transition.rawValue)) }
            if s.duration != standard.duration { map.add("duration", number(s.duration)) }
            if s.play != standard.play { map.add("play", text(s.play.rawValue)) }
            if s.frame != standard.frame { map.add("frame", number(Double(s.frame))) }

        case .bar(let s):
            let standard = BarSpec(value: s.value)
            map.add("type", text("bar"))
            map.add("value", text(s.value))
            if s.max != standard.max { map.add("max", number(s.max)) }
            if s.height != standard.height { map.add("bar_height", number(s.height)) }
            if let c = s.color { map.add("color", color(c)) }

        case .gauge(let s):
            let standard = GaugeSpec(value: s.value)
            map.add("type", text("gauge"))
            map.add("value", text(s.value))
            if s.max != standard.max { map.add("max", number(s.max)) }
            if s.size != standard.size { map.add("size", number(s.size)) }
            if s.lineWidth != standard.lineWidth { map.add("line_width", number(s.lineWidth)) }
            if let c = s.color { map.add("color", color(c)) }
            if let label = s.label { map.add("label", text(label)) }

        case .shape(let s):
            let standard = ShapeSpec()
            map.add("type", text("shape"))
            if s.shape != standard.shape { map.add("shape", text(s.shape.rawValue)) }
            if let c = s.fill { map.add("fill", color(c)) }
            if let c = s.stroke { map.add("stroke", color(c)) }
            if s.lineWidth != standard.lineWidth { map.add("line_width", number(s.lineWidth)) }
            if s.radius != standard.radius { map.add("radius", number(s.radius)) }

        case .sparkline(let s):
            let standard = SparklineSpec()
            map.add("type", text("sparkline"))
            if let values = s.values { map.add("values", text(values)) }
            if let value = s.value {
                map.add("value", text(value))
                if s.points != standard.points { map.add("points", number(Double(s.points))) }
            }
            if let min = s.min { map.add("min", number(min)) }
            if let max = s.max { map.add("max", number(max)) }
            if let c = s.color { map.add("color", color(c)) }
            if s.lineWidth != standard.lineWidth { map.add("line_width", number(s.lineWidth)) }
            if s.fill { map.add("fill", bool(true)) }

        case .list(let s):
            map.add("type", text("list"))
            if let range = s.range { map.add("range", number(Double(range))) } else { map.add("items", text(s.items)) }
            if s.range == nil, s.limit != ListSpec(items: s.items, item: s.item).limit { map.add("limit", number(Double(s.limit))) }
            if s.direction != .column { map.add("direction", text(s.direction.rawValue)) }
            if let spacing = s.spacing { map.add("spacing", number(spacing)) }
            children.append(("item", layout(s.item)))

        case .button(let s):
            let standard = ButtonSpec(action: s.action)
            map.add("type", text("button"))
            if let label = s.label { map.add("label", text(label)) }
            if let icon = s.icon { map.add("icon", text(icon)) }
            if let help = s.help { map.add("help", text(help)) }
            if s.size != standard.size { map.add("size", number(s.size)) }
            if let c = s.color { map.add("color", color(c)) }
            if s.look != standard.look { map.add("look", text(s.look.rawValue)) }
            map.add("action", action(s.action))
            if !s.optimistic.isEmpty {
                let values = s.optimistic.sorted { $0.key < $1.key }.map { ($0.key, text($0.value)) }
                map.add("optimistic", mapping(values))
            }

        case .field(let s):
            let standard = FieldSpec()
            map.add("type", text("field"))
            if s.placeholder != standard.placeholder { map.add("placeholder", text(s.placeholder)) }
            if s.size != standard.size { map.add("size", number(s.size)) }
            if s.look != standard.look { map.add("look", text(s.look.rawValue)) }
            map.add("submit", action(s.url.map { .openURL($0) } ?? .runScript(path: s.script, args: s.args, timeout: s.timeout)))

        case .console(let s):
            let standard = ConsoleSpec()
            map.add("type", text("console"))
            if s.path != standard.path { map.add("path", text(s.path)) }
            if s.rows != standard.rows { map.add("rows", number(Double(s.rows))) }
            if s.size != standard.size { map.add("size", number(s.size)) }
            if s.timeout != standard.timeout { map.add("timeout", text(Self.duration(s.timeout))) }

        case .folder(let s):
            let standard = FolderSpec(path: s.path)
            map.add("type", text("folder"))
            map.add("path", text(s.path))
            if s.view != standard.view { map.add("view", text(s.view.rawValue)) }
            if s.sort != standard.sort { map.add("sort", text(s.sort.rawValue)) }
            if s.limit != standard.limit { map.add("limit", number(Double(s.limit))) }
            if s.showHidden { map.add("show_hidden", bool(true)) }
            if s.columns != standard.columns { map.add("columns", number(Double(s.columns))) }
            if s.detail != standard.detail { map.add("detail", text(s.detail.rawValue)) }
            if s.drop != standard.drop { map.add("drop", text(s.drop.rawValue)) }

        case .spacer(let minLength):
            map.add("type", text("spacer"))
            if let minLength { map.add("min_length", number(minLength)) }
        }

        addStyle(node.style, to: &map)
        for (key, value) in children { map.add(key, value) }
        return map.node
    }

    private static func action(_ action: ButtonAction) -> Node {
        switch action {
        case .openURL(let url): return mapping([("open_url", text(url))])
        case .openApp(let app): return mapping([("open_app", text(app))])
        case .openPath(let path): return mapping([("open_path", text(path))])
        case .refresh: return mapping([("refresh", bool(true))])
        case .runScript(let path, let args, let timeout):
            var map = Fields()
            map.add("run_script", text(path))
            if !args.isEmpty { map.add("args", sequence(args.map(text), style: .flow)) }
            // 10 seconds is what the parser assumes when the key is missing.
            if timeout != 10 { map.add("timeout", text(duration(timeout))) }
            return map.node
        }
    }

    // MARK: Style

    private static func addStyle(_ style: Style, to map: inout Fields) {
        if style.padding != .zero { map.add("padding", padding(style.padding)) }
        if let width = style.width { map.add("width", number(width)) }
        if let height = style.height { map.add("height", number(height)) }
        if let background = style.background { map.add("background", self.background(background)) }
        if style.opacity != 1 { map.add("opacity", number(style.opacity)) }
        if let shadow = style.shadow { map.add("shadow", self.shadow(shadow)) }
        if let rotate = style.rotate { map.add("rotate", self.rotation(rotate)) }
        if let visible = style.visible { map.add("visible", text(visible)) }
    }

    private static func rotation(_ r: RotationSpec) -> Node {
        var map = Fields()
        if let angle = r.angle { map.add("angle", text(angle)) }
        if let clock = r.clock { map.add("clock", text(clock.rawValue)) }
        if let zone = r.timezone { map.add("timezone", text(zone)) }
        return map.node
    }

    private static func padding(_ p: Insets) -> Node {
        if p.top == p.bottom && p.leading == p.trailing {
            if p.top == p.leading { return number(p.top) }
            return flow([("horizontal", number(p.leading)), ("vertical", number(p.top))])
        }
        return flow([("top", number(p.top)), ("leading", number(p.leading)),
                     ("bottom", number(p.bottom)), ("trailing", number(p.trailing))])
    }

    private static func background(_ b: BackgroundSpec) -> Node {
        var map = Fields()
        if let material = b.material { map.add("material", text(material.rawValue)) }
        if let c = b.color { map.add("color", color(c)) }
        if let gradient = b.gradient {
            var inner = Fields()
            inner.add("colors", sequence(gradient.colors.map(color), style: .flow))
            if gradient.angle != GradientSpec(colors: []).angle { inner.add("angle", number(gradient.angle)) }
            map.add("gradient", inner.node)
        }
        if b.radius != 0 { map.add("radius", number(b.radius)) }
        return map.node
    }

    private static func shadow(_ s: ShadowSpec) -> Node {
        let standard = ShadowSpec()
        var map = Fields()
        // The default color's 50% alpha has no exact hex form, so it must be left out.
        if s.color != standard.color { map.add("color", color(s.color)) }
        if s.radius != standard.radius { map.add("radius", number(s.radius)) }
        if s.x != standard.x { map.add("x", number(s.x)) }
        if s.y != standard.y { map.add("y", number(s.y)) }
        return map.node
    }

    private static func font(_ f: FontSpec) -> Node? {
        let standard = FontSpec()
        var pairs: [(String, Node)] = []
        if f.size != standard.size { pairs.append(("size", number(f.size))) }
        if f.weight != standard.weight { pairs.append(("weight", text(f.weight.rawValue))) }
        if let design = f.design { pairs.append(("design", text(design.rawValue))) }
        return pairs.isEmpty ? nil : flow(pairs)
    }

    // MARK: Values

    private static func color(_ value: ColorValue) -> Node {
        switch value {
        case .fixed(let c): return text(string(c))
        case .template(let t): return text(t)
        }
    }

    private static func string(_ color: FixedColor) -> String {
        switch color {
        case .primary: return "primary"
        case .secondary: return "secondary"
        case .accent: return "accent"
        case .rgba(let r, let g, let b, let a):
            func byte(_ v: Double) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
            let rgb = String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
            return byte(a) == 255 ? rgb : rgb + String(format: "%02X", byte(a))
        }
    }

    /// The shortest spelling that ``DurationParser`` reads back as exactly `seconds`.
    private static func duration(_ seconds: TimeInterval) -> String {
        if seconds == SourceSpec.never { return "never" }
        let units: [(String, Double)] = [("h", 3600), ("m", 60), ("s", 1), ("ms", 0.001)]
        for (suffix, factor) in units {
            let amount = (seconds / factor).rounded()
            guard amount >= 1 else { continue }
            let candidate = plain(amount) + suffix
            if DurationParser.parse(candidate) == seconds { return candidate }
        }
        return plain(seconds) + "s"
    }

    private static func plain(_ n: Double) -> String {
        if n == n.rounded(), abs(n) < 1e15 { return String(Int(n)) }
        return String(n)
    }

    // MARK: Nodes

    /// A mapping built key by key, keeping the order.
    private struct Fields {
        private var pairs: [(String, Node)] = []
        mutating func add(_ key: String, _ value: Node) { pairs.append((key, value)) }
        var node: Node { WidgetWriter.mapping(pairs) }
    }

    private static func mapping(_ pairs: [(String, Node)], style: Node.Mapping.Style = .block) -> Node {
        .mapping(Node.Mapping(pairs.map { (text($0.0), $0.1) }, .implicit, style))
    }

    /// A one-line `{ a: 1, b: 2 }` mapping, for small groups of values.
    private static func flow(_ pairs: [(String, Node)]) -> Node { mapping(pairs, style: .flow) }

    private static func sequence(_ nodes: [Node], style: Node.Sequence.Style = .block) -> Node {
        .sequence(Node.Sequence(nodes, .implicit, style))
    }

    private static func number(_ n: Double) -> Node { .scalar(.init(plain(n), .implicit, .plain)) }

    private static func bool(_ b: Bool) -> Node { .scalar(.init(b ? "true" : "false", .implicit, .plain)) }

    /// A text value, quoted unless it is a simple word or path that no YAML reader could take for something else.
    private static func text(_ s: String) -> Node {
        .scalar(.init(s, .implicit, isSimpleWord(s) ? .plain : .doubleQuoted))
    }

    private static func isSimpleWord(_ s: String) -> Bool {
        let reserved: Set<String> = ["true", "false", "null", "yes", "no", "on", "off"]
        guard let first = s.first, let last = s.last, !reserved.contains(s.lowercased()) else { return false }
        guard first.isASCII, first.isLetter || s.hasPrefix("./"), last != " " else { return false }
        return s.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || " -_./".contains($0)) }
    }
}
