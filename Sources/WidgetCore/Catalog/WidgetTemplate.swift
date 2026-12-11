import Foundation

/// A ready-made widget the editor starts from. Each one is one of the example widgets.
public struct WidgetTemplate: Identifiable, Equatable, Sendable {
    /// Also the file name of the example.
    public let id: String
    public let title: String
    public let summary: String
    /// SF Symbol shown in the gallery.
    public let symbol: String
    /// The catalog source behind it, which gives its options and notice. `nil` when it has neither.
    public let dataSource: DataSource?

    init(_ id: String, _ title: String, _ summary: String, _ symbol: String, data: String? = nil) {
        self.id = id
        self.title = title
        self.summary = summary
        self.symbol = symbol
        self.dataSource = data.flatMap(DataCatalog.source)
    }

    public static let all: [WidgetTemplate] = [
        WidgetTemplate("clock", "Clock", "Time and date", "clock", data: "clock"),
        WidgetTemplate("calendar", "Calendar", "The current month", "calendar"),
        WidgetTemplate("weather", "Weather", "Current weather in your city", "cloud.sun", data: "weather"),
        WidgetTemplate("battery", "Battery", "Charge level and time left", "battery.75", data: "battery"),
        WidgetTemplate("system", "System bars", "CPU and memory as bars", "chart.bar", data: "system"),
        WidgetTemplate("system-gauges", "System rings", "CPU and memory as rings", "gauge.with.needle", data: "system"),
        WidgetTemplate("system-history", "System history", "CPU and memory over time", "chart.xyaxis.line", data: "system"),
        WidgetTemplate("top-processes", "Busiest apps", "The apps using the most CPU", "flame", data: "top-processes"),
        WidgetTemplate("network", "Network and disk", "Speed and free space", "network", data: "network"),
        WidgetTemplate("now-playing", "Now playing", "The song, with controls", "music.note", data: "now-playing"),
        WidgetTemplate("next-event", "Next event", "From your calendar", "calendar.badge.clock", data: "next-event"),
        WidgetTemplate("notes", "To-do list", "Tasks you can tick off", "checklist", data: "notes"),
        WidgetTemplate("downloads", "Recent downloads", "The newest files, like a small Finder", "arrow.down.circle"),
        WidgetTemplate("folder-icons", "Folder as icons", "Your Desktop with previews", "square.grid.2x2"),
        WidgetTemplate("quick-note", "Quick note", "Type a task, press Return", "square.and.pencil", data: "notes"),
        WidgetTemplate("quick-search", "Quick search", "A search capsule for the web", "magnifyingglass"),
        WidgetTemplate("pomodoro", "Pomodoro", "Focus timer", "timer", data: "pomodoro"),
        WidgetTemplate("slideshow", "Photo frame", "Photos that change by themselves", "photo.on.rectangle"),
        WidgetTemplate("photo-of-the-day", "Picture of the day", "Wikipedia's featured photo", "photo", data: "photo-of-the-day"),
    ]

    /// The widget as shipped, before any change.
    public func definition() throws -> WidgetDefinition {
        guard let url = BundledFiles.url("\(id).yaml") else { throw DataSourceError.missingScript("\(id).yaml") }
        return try WidgetParser.parse(file: url)
    }

    /// Writes `definition` (usually ``definition()`` after the user's changes) as a new widget in
    /// `widgetsDirectory`, together with the scripts and pictures it needs. See ``WidgetInstaller``.
    @discardableResult
    public func install(_ definition: WidgetDefinition, values: [String: String] = [:],
                        in widgetsDirectory: URL) throws -> URL {
        try WidgetInstaller.install(definition, dataSource: dataSource, values: values, pictures: id,
                                    in: widgetsDirectory)
    }
}

extension WidgetDefinition {
    /// Every script the widget runs: its data script and the ones of its buttons.
    var scriptPaths: Set<String> {
        var paths = Set(layout.buttons.compactMap { button -> String? in
            if case .runScript(let path, _, _) = button.action { return path }
            return nil
        })
        paths.formUnion(layout.fields.map(\.script).filter { !$0.isEmpty })
        if let source { paths.insert(source.script) }
        return paths
    }

    func replacingScriptPaths(_ new: [String: String]) -> WidgetDefinition {
        var copy = self
        if let script = copy.source?.script, let replacement = new[script] { copy.source?.script = replacement }
        copy.layout = copy.layout.transformed { node in
            if case .field(var field) = node.kind, !field.script.isEmpty, let replacement = new[field.script] {
                field.script = replacement
                node.kind = .field(field)
            }
            guard case .button(var button) = node.kind,
                  case .runScript(let path, let args, let timeout) = button.action,
                  let replacement = new[path] else { return }
            button.action = .runScript(path: replacement, args: args, timeout: timeout)
            node.kind = .button(button)
        }
        return copy
    }
}

extension LayoutNode {
    /// A copy with `change` applied to this node and every node inside it.
    func transformed(_ change: (inout LayoutNode) -> Void) -> LayoutNode {
        var node = self
        switch node.kind {
        case .vstack(var s):
            s.children = s.children.map { $0.transformed(change) }
            node.kind = .vstack(s)
        case .hstack(var s):
            s.children = s.children.map { $0.transformed(change) }
            node.kind = .hstack(s)
        case .zstack(var s):
            s.children = s.children.map { $0.transformed(change) }
            node.kind = .zstack(s)
        case .list(var s):
            s.item = s.item.transformed(change)
            node.kind = .list(s)
        default:
            break
        }
        change(&node)
        return node
    }
}
