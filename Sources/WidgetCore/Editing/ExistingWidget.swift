import Foundation

extension WidgetInstaller {
    /// Whether the editor can write over `file` without losing anything: it is exactly what the editor
    /// would write. A file written or touched by hand may have comments and a layout of its own.
    public static func isAsTheEditorWroteIt(_ file: URL) -> Bool {
        guard let text = try? String(contentsOf: file, encoding: .utf8),
              let definition = try? WidgetParser.parse(yaml: text),
              let yaml = try? WidgetWriter.yaml(for: definition) else { return false }
        return text == header + yaml
    }

    /// Where a changed copy of the widget at `original` goes. For one with a folder of its own, a new
    /// folder with a copy of everything beside its file.
    public static func prepareCopy(of original: URL, named name: String) throws -> URL {
        guard Scaffold.isValidName(name) else { throw ScaffoldError.invalidName(name) }
        let parent = original.deletingLastPathComponent()
        guard WidgetLayout.hasOwnFolder(original) else { return parent.appendingPathComponent("\(name).yaml") }
        let widgets = parent.deletingLastPathComponent()
        guard !WidgetLayout.isTaken(name, in: widgets) else { throw ScaffoldError.alreadyExists(name) }
        let file = WidgetLayout.file(for: name, in: widgets)
        let folder = file.deletingLastPathComponent()
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            for entry in try fm.contentsOfDirectory(atPath: parent.path)
            where entry != WidgetLayout.fileName && !entry.hasPrefix(".") {
                try fm.copyItem(at: parent.appendingPathComponent(entry), to: folder.appendingPathComponent(entry))
            }
        } catch {
            throw DataSourceError.io(error.localizedDescription)
        }
        return file
    }

    /// Saves a changed version of a widget that already exists.
    ///
    /// Scripts that are already there are left as they are. Bundled ones the widget now needs are added,
    /// never writing over a file.
    /// - Parameters:
    ///   - file: Where to write it.
    ///   - overwriting: Whether `file` is the widget being changed. If not, it must not exist yet.
    ///   - newData: Set when the user picked other data or other options, so a new data script is needed.
    ///   - values: The options of `newData`.
    ///   - script: Set when the user picked a script of their own for the data.
    public static func save(_ definition: WidgetDefinition, to file: URL, overwriting: Bool,
                            newData: DataSource? = nil, values: [String: String] = [:],
                            script: CustomScript? = nil) throws {
        guard Scaffold.isValidName(definition.name) else { throw ScaffoldError.invalidName(definition.name) }
        let fm = FileManager.default
        if !overwriting, fm.fileExists(atPath: file.path) { throw ScaffoldError.alreadyExists(file.lastPathComponent) }
        let directory = file.deletingLastPathComponent()
        // Checked first, so that a bad option writes nothing.
        let dataScript = try newData.map { ($0.script, try $0.scriptText($0.script, values: values)) }

        do {
            let folder = directory.appendingPathComponent("scripts", isDirectory: true)
            var replacements: [String: String] = [:]
            for path in definition.scriptPaths.sorted() {
                let name = (path as NSString).lastPathComponent
                let text: String
                if let script, path == definition.source?.script {
                    if script.pathInWidgetFolder == nil { replacements[path] = try script.copy(to: directory) }
                    continue
                } else if let dataScript, path == definition.source?.script {
                    text = dataScript.1
                } else {
                    let existing = URL(fileURLWithPath: path, relativeTo: directory)
                    guard !fm.fileExists(atPath: existing.path), let bundled = BundledFiles.url("scripts/\(name)") else {
                        continue
                    }
                    text = try String(contentsOf: bundled, encoding: .utf8)
                }
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                let preferred = dataScript.map { path == definition.source?.script ? $0.0 : name } ?? name
                replacements[path] = "./scripts/\(try BundledFiles.write(text, named: preferred, in: folder))"
            }
            let yaml = try WidgetWriter.yaml(for: definition.replacingScriptPaths(replacements))
            // Writing to a link would replace it with a plain file.
            try (header + yaml).write(to: file.resolvingSymlinksInPath(), atomically: true, encoding: .utf8)
        } catch {
            throw DataSourceError.io(error.localizedDescription)
        }
    }
}

extension DataCatalog {
    /// Recognizes a script as one of the catalog's, possibly with other options.
    /// - Returns: The source and the options the script has, or `nil` for any other script.
    public static func match(script: URL) -> (source: DataSource, values: [String: String])? {
        guard let text = try? String(contentsOf: script, encoding: .utf8) else { return nil }
        let lines = text.components(separatedBy: "\n")
        for source in all {
            var values: [String: String] = [:]
            for option in source.options {
                let prefix = "\(option.id)="
                guard let line = lines.first(where: { $0.hasPrefix(prefix) }) else { continue }
                var value = String(line.dropFirst(prefix.count))
                if value.count >= 2, let quote = value.first, "'\"".contains(quote), value.last == quote {
                    value = String(value.dropFirst().dropLast()).replacingOccurrences(of: "'\\''", with: "'")
                }
                values[option.id] = value
            }
            if (try? source.scriptText(source.script, values: values)) == text { return (source, values) }
        }
        return nil
    }
}
