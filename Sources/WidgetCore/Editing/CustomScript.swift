import Foundation

/// A script of the user's own, chosen in the editor as the source of a widget's data.
///
/// The engine only runs scripts that sit in the widgets folder, so one from elsewhere is copied there
/// when the widget is saved.
public struct CustomScript: Equatable, Sendable {
    public static let maximumBytes = 1_000_000

    /// The file the user chose.
    public let file: URL
    public let text: String
    /// Its path relative to the widgets folder, when it is already inside it and so needs no copy.
    public let pathInWidgetsFolder: String?

    public var name: String { file.lastPathComponent }

    /// The `source.script` of a widget that uses it, before saving.
    public var scriptPath: String { pathInWidgetsFolder ?? "./scripts/\(name)" }

    /// Reads and checks the file.
    /// - Throws: ``CustomScriptError`` saying what is wrong with it.
    public init(file: URL, widgetsDirectory: URL) throws {
        let fm = FileManager.default
        guard let size = (try? fm.attributesOfItem(atPath: file.resolvingSymlinksInPath().path))?[.size] as? Int else {
            throw CustomScriptError.unreadable(file.lastPathComponent)
        }
        guard size <= Self.maximumBytes else { throw CustomScriptError.tooBig(file.lastPathComponent) }
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            throw CustomScriptError.notAScript(file.lastPathComponent)
        }
        guard text.hasPrefix("#!") else { throw CustomScriptError.notAScript(file.lastPathComponent) }
        self.file = file
        self.text = text

        let folder = widgetsDirectory.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        let path = file.resolvingSymlinksInPath().standardizedFileURL.path
        if path.hasPrefix(folder) {
            guard fm.isExecutableFile(atPath: path) else { throw CustomScriptError.notExecutable(path) }
            pathInWidgetsFolder = "./" + path.dropFirst(folder.count)
        } else {
            pathInWidgetsFolder = nil
        }
    }

    /// Puts a copy in `widgetsDirectory/scripts`, so that it can be run from there.
    /// Does nothing for a script that is already in the widgets folder.
    /// - Returns: The `source.script` to use.
    @discardableResult
    public func copy(to widgetsDirectory: URL) throws -> String {
        if let pathInWidgetsFolder { return pathInWidgetsFolder }
        let folder = widgetsDirectory.appendingPathComponent("scripts", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return "./scripts/\(try BundledFiles.write(text, named: name, in: folder))"
    }
}

/// Why a file cannot be used as a data script.
public enum CustomScriptError: Error, Equatable, LocalizedError {
    case unreadable(String)
    case tooBig(String)
    case notAScript(String)
    case notExecutable(String)

    public var errorDescription: String? {
        switch self {
        case .unreadable(let name): return L("%@ cannot be read", name)
        case .tooBig(let name): return L("%@ is too big to be a script", name)
        case .notAScript(let name): return L("%@ is not a script: its first line must start with #! (such as #!/bin/sh)", name)
        case .notExecutable(let path): return L("The script is not executable (run: chmod +x %@)", path)
        }
    }
}

extension DataSource {
    /// Describes what a script of the user's own printed, so the editor can offer its values by name.
    public static func describing(_ output: TemplateValue, scriptName: String) -> DataSource {
        DataSource(id: "custom-script", title: scriptName, summary: L("Your own script"), symbol: "terminal",
                   script: scriptName, interval: 5, fields: fields(of: output, path: "", depth: 0))
    }

    private static func fields(of value: TemplateValue, path: String, depth: Int) -> [DataField] {
        guard case .object(let object) = value else { return [] }
        return object.keys.sorted().filter(isName).flatMap { key -> [DataField] in
            let full = path.isEmpty ? key : "\(path).\(key)"
            let child = object[key] ?? .null
            if case .object = child {
                return depth < 2 ? fields(of: child, path: full, depth: depth + 1) : []
            }
            if case .array(let entries) = child {
                var items = fields(of: entries.first ?? .null, path: "item", depth: 1)
                if items.isEmpty { items = [DataField("item", L("Entry"), .text)] }
                return [DataField(full, full, .list(itemFields: items))]
            }
            return [DataField(full, full, kind(of: child, named: key))]
        }
    }

    private static func kind(of value: TemplateValue, named key: String) -> DataField.Kind {
        if case .bool = value { return .flag }
        guard let number = value.asNumber else { return .text }
        return key.lowercased().contains("percent") && (0...100).contains(number) ? .percent : .number
    }

    /// Whether a template can refer to this key.
    private static func isName(_ key: String) -> Bool {
        key.range(of: "^[A-Za-z_][A-Za-z0-9_]*$", options: .regularExpression) != nil
    }
}
