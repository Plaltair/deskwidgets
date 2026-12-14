import Foundation

/// Everything `deskwidgets validate` has to say about a widget file.
public struct WidgetInspection: Sendable {
    /// `nil` when the file does not parse.
    public let definition: WidgetDefinition?
    /// Errors and warnings, in the order they were found.
    public let diagnostics: [WidgetError]

    public var errors: Int { diagnostics.filter { $0.severity == .error }.count }
    public var warnings: Int { diagnostics.filter { $0.severity == .warning }.count }
}

/// Parses a widget file and checks the scripts it runs. The warnings are heuristics, not a sandbox.
public enum WidgetInspector {
    public static func inspect(_ url: URL) -> WidgetInspection {
        let name = WidgetLayout.label(url)
        var found: [WidgetError] = []
        func warn(_ message: String) { found.append(WidgetError(severity: .warning, file: name, message: message)) }

        if let text = try? String(contentsOf: url, encoding: .utf8) {
            found += SuspiciousPatternScanner.scan(text, file: name)
        }
        let definition: WidgetDefinition
        do {
            definition = try WidgetParser.parse(file: url)
        } catch let error as WidgetError {
            return WidgetInspection(definition: nil, diagnostics: found + [error])
        } catch {
            return WidgetInspection(definition: nil, diagnostics: found + [
                WidgetError(file: name, message: error.localizedDescription)])
        }

        if !definition.layout.consoles.isEmpty {
            warn("this widget has a console: what is typed in it runs in a shell with your permissions")
        }
        var scripts: [(path: String, what: String)] = []
        if let source = definition.source { scripts.append((source.script, "script")) }
        for button in definition.layout.buttons {
            if case .runScript(let path, _, _) = button.action { scripts.append((path, "button script")) }
        }
        for field in definition.layout.fields where !field.script.isEmpty { scripts.append((field.script, "field script")) }
        for (path, what) in scripts {
            guard let script = ScriptPath.resolve(path, widgetFile: url) else {
                found.append(WidgetError(file: name, message:
                    "\(what) '\(path)' is outside the widget's folder; scripts must live next to the widget file"))
                continue
            }
            guard FileManager.default.fileExists(atPath: script.path) else {
                warn("\(what) not found: \(path)")
                continue
            }
            if !FileManager.default.isExecutableFile(atPath: script.path) {
                warn("\(what) is not executable (chmod +x \(path))")
            }
            if let text = try? String(contentsOf: script, encoding: .utf8) {
                found += SuspiciousPatternScanner.scan(text, file: path)
            }
        }
        return WidgetInspection(definition: definition, diagnostics: found)
    }
}
