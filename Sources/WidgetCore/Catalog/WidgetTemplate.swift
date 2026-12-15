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
        WidgetTemplate("clock", L("Clock"), L("Time and date"), "clock"),
        WidgetTemplate("analog-clock", L("Analog clock"), L("A round clock face with hands"), "clock"),
        WidgetTemplate("calendar", L("Calendar"), L("The current month"), "calendar"),
        WidgetTemplate("weather", L("Weather"), L("Current weather in your city"), "cloud.sun", data: "weather"),
        WidgetTemplate("battery", L("Battery"), L("Charge level and time left"), "battery.75", data: "battery"),
        WidgetTemplate("system", L("System bars"), L("CPU and memory as bars"), "chart.bar", data: "system"),
        WidgetTemplate("system-gauges", L("System rings"), L("CPU and memory as rings"), "gauge.with.needle", data: "system"),
        WidgetTemplate("system-history", L("System history"), L("CPU and memory over time"), "chart.xyaxis.line", data: "system"),
        WidgetTemplate("top-processes", L("Busiest apps"), L("The apps using the most CPU"), "flame", data: "top-processes"),
        WidgetTemplate("network", L("Network and disk"), L("Speed and free space"), "network", data: "network"),
        WidgetTemplate("now-playing", L("Now playing"), L("The song, with controls"), "music.note", data: "now-playing"),
        WidgetTemplate("next-event", L("Next event"), L("From your calendar"), "calendar.badge.clock", data: "next-event"),
        WidgetTemplate("notes", L("To-do list"), L("Tasks you can tick off"), "checklist", data: "notes"),
        WidgetTemplate("downloads", L("Recent downloads"), L("The newest files, like a small Finder"), "arrow.down.circle"),
        WidgetTemplate("folder-icons", L("Folder as icons"), L("Your Desktop with previews"), "square.grid.2x2"),
        WidgetTemplate("quick-note", L("Quick note"), L("Type a task, press Return"), "square.and.pencil", data: "notes"),
        WidgetTemplate("quick-search", L("Quick search"), L("A search capsule for the web"), "magnifyingglass"),
        WidgetTemplate("console", L("Console"), L("Type a command, see what it prints"), "terminal"),
        WidgetTemplate("pomodoro", L("Pomodoro"), L("Focus timer"), "timer", data: "pomodoro"),
        WidgetTemplate("slideshow", L("Photo frame"), L("Photos that change by themselves"), "photo.on.rectangle"),
        WidgetTemplate("gif", L("Animated picture"), L("A GIF that moves when you point at it"), "play.rectangle"),
        WidgetTemplate("photo-of-the-day", L("Picture of the day"), L("Wikipedia's featured photo"), "photo", data: "photo-of-the-day"),
    ]

    /// The widget as shipped, before any change, with the paths it has once it is in its own folder.
    public func definition() throws -> WidgetDefinition {
        guard let url = BundledFiles.url("\(id).yaml") else { throw DataSourceError.missingScript("\(id).yaml") }
        return try WidgetParser.parse(file: url).movedIntoOwnFolder()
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

extension WidgetTemplate {
    /// Adds the widget as shipped, under a name nothing else has: `clock`, then `clock-2`, `clock-3`…
    /// - Parameter taken: Names of the widgets already loaded, which need not match their file names.
    /// - Returns: The new widget file.
    public func installCopy(in widgetsDirectory: URL, taken: Set<String>) throws -> URL {
        var copy = try definition()
        var number = 2
        while taken.contains(copy.name)
            || WidgetLayout.isTaken(copy.name, in: widgetsDirectory) {
            copy.name = "\(id)-\(number)"
            number += 1
        }
        return try install(copy, in: widgetsDirectory)
    }
}

extension WidgetDefinition {
    /// The widget as it reads from a folder one level deeper: what it watches outside its own folder
    /// is one step further away.
    func movedIntoOwnFolder() -> WidgetDefinition {
        var copy = self
        copy.source?.on = (source?.on ?? []).map {
            if case .file(let path) = $0, path.hasPrefix("../") { return .file("../" + path) }
            return $0
        }
        return copy
    }

    /// Every script the widget runs: its data script and the ones of its buttons.
    public var scriptPaths: Set<String> {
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
