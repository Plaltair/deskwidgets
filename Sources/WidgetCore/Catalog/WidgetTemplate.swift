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
        WidgetTemplate("pomodoro", "Pomodoro", "Focus timer", "timer", data: "pomodoro"),
        WidgetTemplate("slideshow", "Photo frame", "Photos that change by themselves", "photo.on.rectangle"),
        WidgetTemplate("photo-of-the-day", "Picture of the day", "Wikipedia's featured photo", "photo", data: "photo-of-the-day"),
    ]

    /// Whether showing it can reach the internet or make macOS ask for a permission, so a preview
    /// should wait for the user to agree.
    public var needsConsentToPreview: Bool {
        guard let dataSource else { return false }
        return dataSource.usesNetwork || ["now-playing", "next-event"].contains(dataSource.id)
    }

    /// The widget as shipped, before any change.
    public func definition() throws -> WidgetDefinition {
        guard let url = BundledFiles.url("\(id).yaml") else { throw DataSourceError.missingScript("\(id).yaml") }
        return try WidgetParser.parse(file: url)
    }

    /// Writes `definition` (usually ``definition()`` after the user's changes) as a new widget in
    /// `widgetsDirectory`, together with the scripts and pictures it needs.
    ///
    /// Existing files are never overwritten; the widget file is named after `definition.name`.
    /// - Parameter values: The data source's options, such as the city.
    /// - Returns: The new widget file.
    @discardableResult
    public func install(_ definition: WidgetDefinition, values: [String: String] = [:],
                        in widgetsDirectory: URL) throws -> URL {
        guard Scaffold.isValidName(definition.name) else { throw ScaffoldError.invalidName(definition.name) }
        let file = widgetsDirectory.appendingPathComponent("\(definition.name).yaml")
        let fm = FileManager.default
        guard !fm.fileExists(atPath: file.path) else { throw ScaffoldError.alreadyExists(file.lastPathComponent) }

        // Read and check every script before writing anything.
        var scripts: [String: String] = [:]
        for path in definition.scriptPaths {
            let name = (path as NSString).lastPathComponent
            if let dataSource, name == dataSource.script {
                scripts[path] = try dataSource.scriptText(name, values: values)
            } else {
                guard let url = BundledFiles.url("scripts/\(name)"),
                      let text = try? String(contentsOf: url, encoding: .utf8) else {
                    throw DataSourceError.missingScript(name)
                }
                scripts[path] = text
            }
        }

        do {
            let folder = widgetsDirectory.appendingPathComponent("scripts", isDirectory: true)
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            var installed: [String: String] = [:]
            for (path, text) in scripts.sorted(by: { $0.key < $1.key }) {
                let name = try BundledFiles.write(text, named: (path as NSString).lastPathComponent, in: folder)
                installed[path] = "./scripts/\(name)"
            }
            try copyPictures(to: widgetsDirectory)
            let yaml = try WidgetWriter.yaml(for: definition.replacingScriptPaths(installed))
            try ("# Made with the DeskWidgets editor.\n" + yaml).write(to: file, atomically: true, encoding: .utf8)
        } catch {
            throw DataSourceError.io(error.localizedDescription)
        }
        return file
    }

    /// Copies `images/<id>/` (the photos of the slideshow) unless the folder is already there.
    private func copyPictures(to widgetsDirectory: URL) throws {
        guard let pictures = BundledFiles.url("images/\(id)") else { return }
        let images = widgetsDirectory.appendingPathComponent("images", isDirectory: true)
        let target = images.appendingPathComponent(id, isDirectory: true)
        guard !FileManager.default.fileExists(atPath: target.path) else { return }
        try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: pictures, to: target)
    }
}

extension WidgetDefinition {
    /// Every script the widget runs: its data script and the ones of its buttons.
    var scriptPaths: Set<String> {
        var paths = Set(layout.buttons.compactMap { button -> String? in
            if case .runScript(let path, _, _) = button.action { return path }
            return nil
        })
        if let source { paths.insert(source.script) }
        return paths
    }

    func replacingScriptPaths(_ new: [String: String]) -> WidgetDefinition {
        var copy = self
        if let script = copy.source?.script, let replacement = new[script] { copy.source?.script = replacement }
        copy.layout = copy.layout.transformed { node in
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
