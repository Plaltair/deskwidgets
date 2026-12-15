import Foundation
import Yams

/// Parses and validates widget YAML into a ``WidgetDefinition``.
///
/// Parsing works on the YAML node tree rather than `Decodable` so that every
/// error can point at the exact line and column in the file.
public enum WidgetParser {
    /// Parses widget YAML text.
    /// - Parameters:
    ///   - yaml: File contents.
    ///   - file: File name used in error messages.
    /// - Throws: ``WidgetError`` describing the first problem found.
    public static func parse(yaml: String, file: String? = nil) throws -> WidgetDefinition {
        let reader = Reader(file: file)
        let root: Node
        do {
            guard let node = try Yams.compose(yaml: yaml) else {
                throw reader.error("the file is empty", at: nil)
            }
            root = node
        } catch let error as WidgetError {
            throw error
        } catch let error as YamlError {
            throw reader.yamlError(error)
        }
        return try reader.definition(root)
    }

    /// Reads and parses a widget file.
    public static func parse(file url: URL) throws -> WidgetDefinition {
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw WidgetError(file: url.path, message: "cannot read file: \(error.localizedDescription)")
        }
        return try parse(yaml: text, file: WidgetLayout.label(url))
    }
}

// MARK: - Reader

struct Reader {
    let file: String?

    func error(_ message: String, at node: Node?) -> WidgetError {
        let mark = node?.mark
        return WidgetError(file: file, line: mark?.line, column: mark?.column, message: message)
    }

    func yamlError(_ error: YamlError) -> WidgetError {
        switch error {
        case .scanner(_, let problem, let mark, _),
             .parser(_, let problem, let mark, _),
             .composer(_, let problem, let mark, _):
            return WidgetError(file: file, line: mark.line, column: mark.column, message: "invalid YAML: \(problem)")
        default:
            return WidgetError(file: file, message: "invalid YAML: \(error)")
        }
    }

    // MARK: Primitives

    func mapping(_ node: Node, _ context: String, allowed: [String]) throws -> [String: Node] {
        guard let map = node.mapping else { throw error("\(context) must be a mapping", at: node) }
        var result: [String: Node] = [:]
        for (keyNode, value) in map {
            guard let key = keyNode.scalar?.string else { throw error("keys must be plain text", at: keyNode) }
            guard allowed.contains(key) else {
                throw error("unknown key '\(key)' in \(context) (allowed: \(allowed.joined(separator: ", ")))", at: keyNode)
            }
            result[key] = value
        }
        return result
    }

    func string(_ node: Node, _ what: String) throws -> String {
        guard let s = node.scalar?.string else { throw error("\(what) must be text", at: node) }
        return s
    }

    /// Like `string`, but also checks that any `{{ }}` templates are well formed.
    func templated(_ node: Node, _ what: String) throws -> String {
        let s = try string(node, what)
        do { _ = try Template.parse(s) } catch let e as TemplateError {
            throw error("invalid template in \(what): \(e.message)", at: node)
        }
        if let name = Template.macVariables(in: s).unknown.first {
            let all = MacVariable.allPaths.joined(separator: ", ")
            throw error("unknown variable 'mac.\(name)' in \(what) (available: \(all))", at: node)
        }
        return s
    }

    func double(_ node: Node, _ what: String, min: Double? = nil, max: Double? = nil) throws -> Double {
        guard let s = node.scalar?.string, let n = Double(s), n.isFinite else {
            throw error("\(what) must be a number", at: node)
        }
        if let min, n < min { throw error("\(what) must be at least \(format(min))", at: node) }
        if let max, n > max { throw error("\(what) must be at most \(format(max))", at: node) }
        return n
    }

    func int(_ node: Node, _ what: String, min: Int? = nil) throws -> Int {
        guard let s = node.scalar?.string, let n = Int(s) else { throw error("\(what) must be a whole number", at: node) }
        if let min, n < min { throw error("\(what) must be at least \(min)", at: node) }
        return n
    }

    func bool(_ node: Node, _ what: String) throws -> Bool {
        switch node.scalar?.string.lowercased() {
        case "true": return true
        case "false": return false
        default: throw error("\(what) must be true or false", at: node)
        }
    }

    func enumValue<E: RawRepresentable & CaseIterable>(_ node: Node, _ what: String, as: E.Type) throws -> E
    where E.RawValue == String {
        let s = try string(node, what)
        guard let value = E(rawValue: s) else {
            let all = E.allCases.map(\.rawValue).joined(separator: ", ")
            throw error("invalid \(what) '\(s)' (expected one of: \(all))", at: node)
        }
        return value
    }

    func color(_ node: Node, _ what: String) throws -> ColorValue {
        let s = try templated(node, what)
        if s.contains("{{") { return .template(s) }
        guard let c = FixedColor(s) else {
            throw error("invalid \(what) '\(s)' (use #RRGGBB, #RRGGBBAA, primary, secondary, accent, white, black or clear)", at: node)
        }
        return .fixed(c)
    }

    func duration(_ node: Node, _ what: String) throws -> TimeInterval {
        let s = try string(node, what)
        guard let d = DurationParser.parse(s) else {
            throw error("invalid \(what) '\(s)' (examples: 500ms, 2s, 1m)", at: node)
        }
        return d
    }

    private func format(_ n: Double) -> String {
        n == n.rounded() ? String(Int(n)) : String(n)
    }

    // MARK: Widget

    func definition(_ root: Node) throws -> WidgetDefinition {
        let keys = try mapping(root, "widget", allowed: ["name", "position", "offset", "display",
                                                         "click_through", "source", "theme", "accent", "layout"])
        guard let nameNode = keys["name"] else { throw error("missing required key 'name'", at: root) }
        let name = try string(nameNode, "name")
        let validName = !name.isEmpty && name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        guard validName else {
            throw error("invalid name '\(name)' (use letters, numbers, '-' and '_')", at: nameNode)
        }
        guard let layoutNode = keys["layout"] else { throw error("missing required key 'layout'", at: root) }

        let layout = try layout(layoutNode)
        if layout.isInteractive, let ct = keys["click_through"], try bool(ct, "click_through") {
            throw error("this widget has a button, a field, a folder, a console or a picture with play, so click_through must be false (a click-through widget ignores the mouse)", at: ct)
        }

        return WidgetDefinition(
            name: name,
            position: try keys["position"].map { try anchor($0) } ?? .topLeft,
            offset: try keys["offset"].map(offset) ?? .zero,
            display: try keys["display"].map(display) ?? .main,
            clickThrough: try keys["click_through"].map { try bool($0, "click_through") } ?? false,
            source: try keys["source"].map(source),
            theme: try keys["theme"].map { try enumValue($0, "theme", as: ThemeMode.self) },
            accent: try keys["accent"].map(accent),
            layout: layout
        )
    }

    /// A plain `#RRGGBB` / `#RRGGBBAA` color (no templates, no semantic names).
    /// Reads `position`. The centered edges also accept the words in the other order
    /// (`center-right` for `right-center`), since both read naturally.
    func anchor(_ node: Node) throws -> WidgetAnchor {
        let aliases = ["center-top": "top-center", "center-bottom": "bottom-center",
                       "center-left": "left-center", "center-right": "right-center"]
        if let text = node.scalar?.string, let canonical = aliases[text] {
            return WidgetAnchor(rawValue: canonical) ?? .center
        }
        return try enumValue(node, "position", as: WidgetAnchor.self)
    }

    func accent(_ node: Node) throws -> FixedColor {
        let s = try string(node, "accent")
        guard let c = FixedColor(s), case .rgba = c else {
            throw error("invalid accent '\(s)' (use #RRGGBB or #RRGGBBAA)", at: node)
        }
        return c
    }

    func offset(_ node: Node) throws -> Offset {
        let m = try mapping(node, "offset", allowed: ["x", "y"])
        return Offset(x: try m["x"].map { try double($0, "offset.x") } ?? 0,
                      y: try m["y"].map { try double($0, "offset.y") } ?? 0)
    }

    func display(_ node: Node) throws -> DisplaySelector {
        let s = try string(node, "display")
        if s == "main" { return .main }
        if let i = Int(s) {
            guard i >= 0 else { throw error("display index must be 0 or more", at: node) }
            return .index(i)
        }
        guard !s.isEmpty else { throw error("display must not be empty", at: node) }
        return .named(s)
    }

    func source(_ node: Node) throws -> SourceSpec {
        let m = try mapping(node, "source", allowed: ["script", "interval", "timeout", "format", "on"])
        guard let scriptNode = m["script"] else { throw error("source is missing required key 'script'", at: node) }
        let script = try string(scriptNode, "source.script")
        guard !script.isEmpty else { throw error("source.script must not be empty", at: scriptNode) }

        var spec = SourceSpec(script: script)
        if let n = m["interval"], n.scalar?.string == "never" {
            spec.interval = SourceSpec.never
        } else if let n = m["interval"] {
            spec.interval = try duration(n, "source.interval")
            if spec.interval < SourceSpec.minimumInterval {
                throw error("source.interval must be at least 500ms", at: n)
            }
        }
        if let n = m["timeout"] {
            spec.timeout = try duration(n, "source.timeout")
            if spec.timeout <= 0 { throw error("source.timeout must be greater than 0", at: n) }
        }
        if let n = m["format"] { spec.format = try enumValue(n, "source.format", as: SourceFormat.self) }
        if let n = m["on"] {
            guard let items = n.sequence else {
                throw error("source.on must be a list, such as [power, day] or [{ file: ../notes.txt }]", at: n)
            }
            spec.on = try items.map(sourceEvent)
        }
        // Without a timer or an event the data would be read once and never again.
        if spec.interval == SourceSpec.never, spec.on.isEmpty {
            throw error("source.interval 'never' needs at least one event in source.on", at: m["interval"] ?? node)
        }
        return spec
    }

    private func sourceEvent(_ node: Node) throws -> SourceEvent {
        if node.mapping != nil {
            let m = try mapping(node, "source.on", allowed: ["file"])
            guard let pathNode = m["file"] else { throw error("source.on needs 'file' or an event name", at: node) }
            let path = try string(pathNode, "source.on.file")
            guard !path.isEmpty else { throw error("source.on.file must not be empty", at: pathNode) }
            guard !path.contains("{{") else { throw error("source.on.file cannot use templates", at: pathNode) }
            return .file(path)
        }
        let name = try string(node, "source.on")
        if let event = SourceEvent.named.first(where: { $0.name == name }) { return event }
        let names = SourceEvent.named.compactMap(\.name).joined(separator: ", ")
        throw error("unknown event '\(name)' in source.on (use \(names) or { file: path })", at: node)
    }

    // MARK: Layout

    private static let styleKeys = ["padding", "background", "width", "height", "opacity", "shadow", "rotate", "visible"]

    func layout(_ node: Node) throws -> LayoutNode {
        guard let map = node.mapping, let typeNode = map["type"] else {
            throw error("layout node needs a 'type' key", at: node)
        }
        let type = try string(typeNode, "type")
        let style = Self.styleKeys
        switch type {
        case "vstack", "hstack":
            let m = try mapping(node, type, allowed: ["type", "spacing", "alignment", "children"] + style)
            let isV = type == "vstack"
            var spec = StackSpec(children: [])
            spec.spacing = try m["spacing"].map { try double($0, "spacing", min: 0) }
            if let a = m["alignment"] {
                let alignment: StackAlignment = try enumValue(a, "alignment", as: StackAlignmentChoice.self).value
                let allowed: [StackAlignment] = isV ? [.leading, .center, .trailing] : [.top, .center, .bottom]
                guard allowed.contains(alignment) else {
                    throw error("alignment '\(alignment.rawValue)' is not valid for \(type) (use \(allowed.map(\.rawValue).joined(separator: ", ")))", at: a)
                }
                spec.alignment = alignment
            }
            if let c = m["children"] {
                guard let seq = c.sequence else { throw error("children must be a list", at: c) }
                spec.children = try seq.map(layout)
            }
            return LayoutNode(isV ? .vstack(spec) : .hstack(spec), style: try styleSpec(m))

        case "zstack":
            let m = try mapping(node, type, allowed: ["type", "alignment", "children"] + style)
            var spec = ZStackSpec(children: [])
            if let a = m["alignment"] { spec.alignment = try enumValue(a, "alignment", as: ZStackAlignment.self) }
            if let c = m["children"] {
                guard let seq = c.sequence else { throw error("children must be a list", at: c) }
                spec.children = try seq.map(layout)
            }
            return LayoutNode(.zstack(spec), style: try styleSpec(m))

        case "gauge":
            let m = try mapping(node, type, allowed: ["type", "value", "max", "size", "line_width", "color", "label"] + style)
            guard let v = m["value"] else { throw error("gauge is missing required key 'value'", at: node) }
            let maxValue = try m["max"].map { try double($0, "max") } ?? 100
            if let mn = m["max"], maxValue <= 0 { throw error("max must be greater than 0", at: mn) }
            let size = try m["size"].map { try double($0, "size", min: 8) } ?? 56
            let lineWidth = try m["line_width"].map { try double($0, "line_width", min: 1) } ?? 6
            if let ln = m["line_width"], lineWidth * 2 > size { throw error("line_width is too large for a gauge of size \(Int(size))", at: ln) }
            return LayoutNode(.gauge(GaugeSpec(
                value: try templated(v, "value"), max: maxValue, size: size, lineWidth: lineWidth,
                color: try m["color"].map { try color($0, "color") },
                label: try m["label"].map { try templated($0, "label") }
            )), style: try styleSpec(m))

        case "image":
            let m = try mapping(node, type, allowed: ["type", "path", "fit", "radius", "transition", "duration", "play", "frame"] + style)
            guard let p = m["path"] else { throw error("image is missing required key 'path'", at: node) }
            return LayoutNode(.image(ImageSpec(
                path: try templated(p, "path"),
                fit: try m["fit"].map { try enumValue($0, "fit", as: ImageFit.self) } ?? .fit,
                radius: try m["radius"].map { try double($0, "radius", min: 0) } ?? 0,
                transition: try m["transition"].map { try enumValue($0, "transition", as: ImageTransition.self) } ?? .fade,
                duration: try m["duration"].map { try double($0, "duration", min: 0.05) } ?? 0.6,
                play: try m["play"].map { try enumValue($0, "play", as: ImagePlay.self) } ?? .none,
                frame: try m["frame"].map { try int($0, "frame", min: 1) } ?? 1
            )), style: try styleSpec(m))

        case "text":
            let m = try mapping(node, type, allowed: ["type", "value", "font", "color", "line_limit"] + style)
            guard let v = m["value"] else { throw error("text is missing required key 'value'", at: node) }
            return LayoutNode(.text(TextSpec(
                value: try templated(v, "value"),
                font: try m["font"].map(font) ?? FontSpec(),
                color: try m["color"].map { try color($0, "color") },
                lineLimit: try m["line_limit"].map { try int($0, "line_limit", min: 1) }
            )), style: try styleSpec(m))

        case "icon":
            let m = try mapping(node, type, allowed: ["type", "name", "size", "weight", "color"] + style)
            guard let n = m["name"] else { throw error("icon is missing required key 'name'", at: node) }
            return LayoutNode(.icon(IconSpec(
                name: try templated(n, "name"),
                size: try m["size"].map { try double($0, "size", min: 1) } ?? 16,
                weight: try m["weight"].map { try enumValue($0, "weight", as: FontWeight.self) } ?? .regular,
                color: try m["color"].map { try color($0, "color") }
            )), style: try styleSpec(m))

        case "bar":
            let m = try mapping(node, type, allowed: ["type", "value", "max", "color", "bar_height"] + style)
            guard let v = m["value"] else { throw error("bar is missing required key 'value'", at: node) }
            let maxValue = try m["max"].map { try double($0, "max") } ?? 100
            if let mn = m["max"], maxValue <= 0 { throw error("max must be greater than 0", at: mn) }
            return LayoutNode(.bar(BarSpec(
                value: try templated(v, "value"),
                max: maxValue,
                height: try m["bar_height"].map { try double($0, "bar_height", min: 1) } ?? 6,
                color: try m["color"].map { try color($0, "color") }
            )), style: try styleSpec(m))

        case "shape":
            let m = try mapping(node, type, allowed: ["type", "shape", "fill", "stroke", "line_width", "radius"] + style)
            let kind = try m["shape"].map { try enumValue($0, "shape", as: ShapeKind.self) } ?? .rect
            if let r = m["radius"], kind != .rect { throw error("radius only applies to a rect shape", at: r) }
            return LayoutNode(.shape(ShapeSpec(
                shape: kind,
                fill: try m["fill"].map { try color($0, "fill") },
                stroke: try m["stroke"].map { try color($0, "stroke") },
                lineWidth: try m["line_width"].map { try double($0, "line_width", min: 0) } ?? 1,
                radius: try m["radius"].map { try double($0, "radius", min: 0) } ?? 0
            )), style: try styleSpec(m))

        case "sparkline":
            let m = try mapping(node, type, allowed: ["type", "values", "value", "points", "min", "max", "color",
                                                      "line_width", "fill"] + style)
            if m["values"] != nil && m["value"] != nil {
                throw error("sparkline takes either 'values' (a list from the data) or 'value' (one number to remember), not both", at: node)
            }
            if m["values"] == nil && m["value"] == nil {
                throw error("sparkline needs 'values' (a list from the data) or 'value' (one number to remember)", at: node)
            }
            let lowest = try m["min"].map { try double($0, "min") }
            let highest = try m["max"].map { try double($0, "max") }
            if let lowest, let highest, let n = m["max"], highest <= lowest {
                throw error("max must be greater than min", at: n)
            }
            if m["points"] != nil && m["value"] == nil, let n = m["points"] {
                throw error("points only applies with 'value' (with 'values' the list decides how many points there are)", at: n)
            }
            var points = 30
            if let n = m["points"] {
                points = try int(n, "points", min: 2)
                if points > 500 { throw error("points must be at most 500", at: n) }
            }
            return LayoutNode(.sparkline(SparklineSpec(
                values: try m["values"].map { try templated($0, "values") },
                value: try m["value"].map { try templated($0, "value") },
                points: points, min: lowest, max: highest,
                color: try m["color"].map { try color($0, "color") },
                lineWidth: try m["line_width"].map { try double($0, "line_width", min: 0.5) } ?? 1.5,
                fill: try m["fill"].map { try bool($0, "fill") } ?? false
            )), style: try styleSpec(m))

        case "list":
            let m = try mapping(node, type, allowed: ["type", "items", "range", "limit", "spacing", "direction", "item"] + style)
            if m["items"] != nil && m["range"] != nil {
                throw error("list takes either 'items' (a list from the data) or 'range' (a number of copies), not both", at: node)
            }
            if m["items"] == nil && m["range"] == nil { throw error("list is missing required key 'items' (or use 'range')", at: node) }
            guard let itemNode = m["item"] else { throw error("list is missing required key 'item' (the layout of one entry)", at: node) }
            var range: Int?
            if let r = m["range"] {
                let count = try int(r, "range", min: 1)
                guard count <= ListSpec.maxRange else { throw error("range must be at most \(ListSpec.maxRange)", at: r) }
                if let l = m["limit"] { throw error("limit does not apply with range", at: l) }
                range = count
            }
            return LayoutNode(.list(ListSpec(
                items: try m["items"].map { try templated($0, "items") } ?? "",
                range: range,
                limit: try m["limit"].map { try int($0, "limit", min: 1) } ?? 10,
                spacing: try m["spacing"].map { try double($0, "spacing", min: 0) },
                direction: try m["direction"].map { try enumValue($0, "direction", as: ListDirection.self) } ?? .column,
                item: try layout(itemNode)
            )), style: try styleSpec(m))

        case "button":
            let m = try mapping(node, type, allowed: ["type", "label", "icon", "help", "size", "color", "look", "action", "optimistic"] + style)
            guard let actionNode = m["action"] else { throw error("button is missing required key 'action'", at: node) }
            let label = try m["label"].map { try templated($0, "label") }
            let icon = try m["icon"].map { try templated($0, "icon") }
            let help = try m["help"].map { try string($0, "help") }
            guard label != nil || icon != nil else { throw error("button needs a 'label' or an 'icon'", at: node) }
            guard label != nil || help != nil else {
                throw error("a button with only an icon needs 'help' (the tooltip, and what VoiceOver reads)", at: node)
            }
            let action = try buttonAction(actionNode)
            var optimistic: [String: String] = [:]
            if let o = m["optimistic"] {
                guard case .runScript = action else {
                    throw error("optimistic only applies to a run_script action (it shows the result at once while the script runs)", at: o)
                }
                guard let map = o.mapping else { throw error("optimistic must be a mapping of data names to values", at: o) }
                for (keyNode, valueNode) in map {
                    let key = try string(keyNode, "optimistic key")
                    let valid = key.first.map { $0.isLetter || $0 == "_" } == true && key.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
                    guard valid else { throw error("optimistic key '\(key)' must be a data name (letters, numbers and '_')", at: keyNode) }
                    optimistic[key] = try templated(valueNode, "optimistic.\(key)")
                }
            }
            return LayoutNode(.button(ButtonSpec(
                label: label, icon: icon, help: help,
                size: try m["size"].map { try double($0, "size", min: 1) } ?? 13,
                color: try m["color"].map { try color($0, "color") },
                look: try m["look"].map { try enumValue($0, "look", as: ButtonLook.self) } ?? .filled,
                action: action,
                optimistic: optimistic
            )), style: try styleSpec(m))

        case "console":
            let m = try mapping(node, type, allowed: ["type", "path", "rows", "size", "timeout"] + style)
            var spec = ConsoleSpec()
            if let n = m["path"] {
                spec.path = try string(n, "path")
                if spec.path.isEmpty || spec.path.contains("{{") {
                    throw error("path must be a folder written in the widget (no templates)", at: n)
                }
            }
            if let n = m["rows"] {
                spec.rows = try int(n, "rows", min: 3)
                if spec.rows > 60 { throw error("rows must be 60 at most", at: n) }
            }
            if let n = m["size"] { spec.size = try double(n, "size", min: 6) }
            if let n = m["timeout"] {
                spec.timeout = try duration(n, "timeout")
                if spec.timeout <= 0 { throw error("timeout must be greater than 0", at: n) }
            }
            return LayoutNode(.console(spec), style: try styleSpec(m))

        case "field":
            let m = try mapping(node, type, allowed: ["type", "placeholder", "size", "look", "submit"] + style)
            guard let submitNode = m["submit"] else {
                throw error("field is missing required key 'submit' (submit: { run_script: ./scripts/add.sh } or submit: { open_url: \"https://example.com/?q={{ text }}\" })", at: node)
            }
            var spec = FieldSpec(
                placeholder: try m["placeholder"].map { try string($0, "placeholder") } ?? "Type here…",
                size: try m["size"].map { try double($0, "size", min: 1) } ?? 13,
                look: try m["look"].map { try enumValue($0, "look", as: ButtonLook.self) } ?? .filled)
            switch try fieldAction(submitNode) {
            case .runScript(let path, let args, let timeout):
                spec.script = path; spec.args = args; spec.timeout = timeout
            case .openURL(let url):
                spec.url = url
            default:
                throw error("submit must be run_script or open_url", at: submitNode)
            }
            return LayoutNode(.field(spec), style: try styleSpec(m))

        case "folder":
            let m = try mapping(node, type, allowed: ["type", "path", "view", "sort", "limit", "show_hidden", "columns", "detail", "drop"] + style)
            guard let pathNode = m["path"] else { throw error("folder is missing required key 'path' (for example path: \"~/Downloads\")", at: node) }
            let path = try string(pathNode, "path")
            guard !path.isEmpty, !path.contains("{{") else {
                throw error("folder path must be a folder, without templates (for example \"~/Downloads\")", at: pathNode)
            }
            return LayoutNode(.folder(FolderSpec(
                path: path,
                view: try m["view"].map { try enumValue($0, "view", as: FolderView.self) } ?? .list,
                sort: try m["sort"].map { try enumValue($0, "sort", as: FolderSort.self) } ?? .modified,
                limit: try m["limit"].map { try int($0, "limit", min: 1) } ?? 8,
                showHidden: try m["show_hidden"].map { try bool($0, "show_hidden") } ?? false,
                columns: try m["columns"].map { try int($0, "columns", min: 1) } ?? 4,
                detail: try m["detail"].map { try enumValue($0, "detail", as: FolderDetail.self) } ?? .date,
                drop: try m["drop"].map { try enumValue($0, "drop", as: FolderDrop.self) } ?? .none
            )), style: try styleSpec(m))

        case "spacer":
            let m = try mapping(node, type, allowed: ["type", "min_length"] + style)
            return LayoutNode(.spacer(minLength: try m["min_length"].map { try double($0, "min_length", min: 0) }),
                              style: try styleSpec(m))

        default:
            let known = "vstack, hstack, zstack, text, icon, image, bar, gauge, shape, sparkline, list, button, field, folder, console, spacer"
            throw error("unknown component type '\(type)' (available: \(known))", at: typeNode)
        }
    }

    /// A field's `submit`: a script, or an address whose site is fixed and that holds `{{ text }}` once.
    func fieldAction(_ node: Node) throws -> ButtonAction {
        let action = try buttonAction(node)
        switch action {
        case .runScript:
            return action
        case .openURL(let url):
            let token = FieldSpec.textToken
            let rest = url.replacingOccurrences(of: token, with: "")
            guard url.contains(token), !rest.contains("{{") else {
                throw error("a field's open_url must hold \(token) and no other template (the typed text goes there)", at: node)
            }
            // The site cannot depend on what is typed: it must be spelled out before the text.
            let prefix = String(url[..<url.range(of: token)!.lowerBound])
            guard let schemeEnd = prefix.range(of: "://"), ["http", "https"].contains(prefix[..<schemeEnd.lowerBound]),
                  prefix[schemeEnd.upperBound...].contains(where: { $0 == "/" || $0 == "?" }) else {
                throw error("a field's open_url must start with https://site/ (the site is fixed; only the text after it is typed)", at: node)
            }
            return action
        default:
            throw error("submit must be run_script or open_url", at: node)
        }
    }

    /// Reads a button's `action`: exactly one of `open_url`, `open_app`, `open_path`, `run_script` or `refresh`.
    func buttonAction(_ node: Node) throws -> ButtonAction {
        let m = try mapping(node, "action", allowed: ["open_url", "open_app", "open_path", "run_script", "args", "timeout", "refresh"])
        let choices = ["open_url", "open_app", "open_path", "run_script", "refresh"].filter { m[$0] != nil }
        guard choices.count == 1, let choice = choices.first, let value = m[choice] else {
            throw error(choices.isEmpty
                ? "action needs one of: open_url, open_app, open_path, run_script, refresh"
                : "action takes only one of open_url, open_app, open_path, run_script, refresh (found: \(choices.joined(separator: ", ")))",
                at: node)
        }
        if choice != "run_script" {
            for extra in ["args", "timeout"] {
                if let n = m[extra] { throw error("'\(extra)' only applies to run_script", at: n) }
            }
        }
        switch choice {
        case "open_url":
            let url = try templated(value, "open_url")
            if !url.contains("{{"), ActionPolicy.url(url) == nil {
                let schemes = ActionPolicy.allowedURLSchemes.sorted().joined(separator: ", ")
                throw error("open_url '\(url)' is not allowed (use an address starting with one of: \(schemes))", at: value)
            }
            return .openURL(url)
        case "open_app":
            let name = try string(value, "open_app")
            guard !name.isEmpty, !name.contains("{{") else { throw error("open_app must be an app name or bundle identifier, without templates", at: value) }
            return .openApp(name)
        case "open_path":
            let path = try string(value, "open_path")
            guard !path.isEmpty, !path.contains("{{") else { throw error("open_path must be a file or folder path, without templates", at: value) }
            return .openPath(path)
        case "run_script":
            let path = try string(value, "run_script")
            guard !path.isEmpty, !path.contains("{{") else { throw error("run_script must be a script path, without templates", at: value) }
            var args: [String] = []
            if let a = m["args"] {
                guard let seq = a.sequence else { throw error("args must be a list", at: a) }
                args = try seq.map { n in
                    let arg = try string(n, "args item")
                    if arg.contains("{{") { throw error("args cannot contain templates", at: n) }
                    return arg
                }
            }
            let timeout = try m["timeout"].map { try duration($0, "timeout") } ?? 10
            if timeout <= 0 { throw error("timeout must be greater than 0", at: m["timeout"] ?? node) }
            return .runScript(path: path, args: args, timeout: timeout)
        default:
            guard try bool(value, "refresh") else { throw error("refresh must be true (or leave the key out)", at: value) }
            return .refresh
        }
    }

    func font(_ node: Node) throws -> FontSpec {
        let m = try mapping(node, "font", allowed: ["size", "weight", "design"])
        return FontSpec(
            size: try m["size"].map { try double($0, "font.size", min: 1) } ?? 13,
            weight: try m["weight"].map { try enumValue($0, "font.weight", as: FontWeight.self) } ?? .regular,
            design: try m["design"].map { try enumValue($0, "font.design", as: FontDesign.self) }
        )
    }

    func styleSpec(_ m: [String: Node]) throws -> Style {
        Style(
            padding: try m["padding"].map(insets) ?? .zero,
            background: try m["background"].map(background),
            width: try m["width"].map { try double($0, "width", min: 0) },
            height: try m["height"].map { try double($0, "height", min: 0) },
            opacity: try m["opacity"].map { try double($0, "opacity", min: 0, max: 1) } ?? 1,
            shadow: try m["shadow"].map(shadow),
            rotate: try m["rotate"].map(rotation),
            visible: try m["visible"].map { try templated($0, "visible") }
        )
    }

    func rotation(_ node: Node) throws -> RotationSpec {
        let m = try mapping(node, "rotate", allowed: ["angle", "clock", "timezone"])
        if m["angle"] != nil && m["clock"] != nil {
            throw error("rotate takes either 'angle' or 'clock', not both", at: node)
        }
        if m["angle"] == nil && m["clock"] == nil {
            throw error("rotate needs 'angle' (degrees, may be a template) or 'clock' (hour, minute or second)", at: node)
        }
        if let z = m["timezone"] {
            if m["clock"] == nil { throw error("timezone only applies with 'clock'", at: z) }
            let id = try string(z, "rotate.timezone")
            if TimeZone(identifier: id) == nil { throw error("unknown time zone '\(id)' (use a name like Europe/Rome)", at: z) }
        }
        return RotationSpec(
            angle: try m["angle"].map { try templated($0, "rotate.angle") },
            clock: try m["clock"].map { try enumValue($0, "rotate.clock", as: ClockHand.self) },
            timezone: try m["timezone"].map { try string($0, "rotate.timezone") }
        )
    }

    func insets(_ node: Node) throws -> Insets {
        if node.scalar != nil { return Insets(all: try double(node, "padding", min: 0)) }
        let m = try mapping(node, "padding", allowed: ["top", "bottom", "leading", "trailing", "horizontal", "vertical"])
        func v(_ k: String) throws -> Double? { try m[k].map { try double($0, "padding.\(k)", min: 0) } }
        let h = try v("horizontal"), vert = try v("vertical")
        return Insets(top: try v("top") ?? vert ?? 0, leading: try v("leading") ?? h ?? 0,
                      bottom: try v("bottom") ?? vert ?? 0, trailing: try v("trailing") ?? h ?? 0)
    }

    func shadow(_ node: Node) throws -> ShadowSpec {
        let m = try mapping(node, "shadow", allowed: ["color", "radius", "x", "y"])
        let standard = ShadowSpec()
        return ShadowSpec(
            color: try m["color"].map { try color($0, "shadow.color") } ?? standard.color,
            radius: try m["radius"].map { try double($0, "shadow.radius", min: 0, max: 100) } ?? standard.radius,
            x: try m["x"].map { try double($0, "shadow.x") } ?? standard.x,
            y: try m["y"].map { try double($0, "shadow.y") } ?? standard.y
        )
    }

    func gradient(_ node: Node) throws -> GradientSpec {
        let m = try mapping(node, "gradient", allowed: ["colors", "angle"])
        guard let colorsNode = m["colors"] else { throw error("gradient is missing required key 'colors'", at: node) }
        guard let list = colorsNode.sequence else { throw error("gradient.colors must be a list of colors", at: colorsNode) }
        guard list.count >= 2 else { throw error("gradient.colors needs at least 2 colors", at: colorsNode) }
        guard list.count <= GradientSpec.maxColors else {
            throw error("gradient.colors takes at most \(GradientSpec.maxColors) colors", at: colorsNode)
        }
        return GradientSpec(colors: try list.map { try color($0, "gradient color") },
                            angle: try m["angle"].map { try double($0, "gradient.angle", min: 0, max: 360) } ?? 180)
    }

    func background(_ node: Node) throws -> BackgroundSpec {
        let m = try mapping(node, "background", allowed: ["material", "color", "gradient", "radius"])
        return BackgroundSpec(
            material: try m["material"].map { try enumValue($0, "background.material", as: BackgroundMaterial.self) },
            color: try m["color"].map { try color($0, "background.color") },
            gradient: try m["gradient"].map(gradient),
            radius: try m["radius"].map { try double($0, "background.radius", min: 0) } ?? 0
        )
    }
}

/// Lets `enumValue` validate alignment words before the per-stack check.
private enum StackAlignmentChoice: String, CaseIterable {
    case leading, center, trailing, top, bottom
    var value: StackAlignment { StackAlignment(rawValue: rawValue) ?? .center }
}
