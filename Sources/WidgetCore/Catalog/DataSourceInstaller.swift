import Foundation

public enum DataSourceError: Error, LocalizedError, Equatable {
    case invalidOption(String)
    case missingScript(String)
    case io(String)

    public var errorDescription: String? {
        switch self {
        case .invalidOption(let message): return message
        case .missingScript(let name): return "the script \(name) is missing from DeskWidgets"
        case .io(let message): return message
        }
    }
}

/// The scripts of a ``DataSource``, copied next to the widgets.
public struct InstalledDataSource: Equatable, Sendable {
    /// Ready to put in a ``WidgetDefinition``.
    public let source: SourceSpec
    /// Where each control script ended up, keyed by its bundled name (`music-control.sh`), as a path
    /// for a button's `run_script`.
    public let controlScripts: [String: String]
}

extension DataSource {
    /// The text of one of the bundled scripts, with `values` filled into its option lines.
    /// Options missing from `values` keep their default.
    public func scriptText(_ name: String, values: [String: String] = [:]) throws -> String {
        guard let url = Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "scripts"),
              var text = try? String(contentsOf: url, encoding: .utf8) else {
            throw DataSourceError.missingScript(name)
        }
        guard name == script else { return text }
        for option in options {
            guard let value = values[option.id], value != option.defaultValue else { continue }
            if let problem = option.problem(with: value) { throw DataSourceError.invalidOption(problem) }
            var lines = text.components(separatedBy: "\n")
            guard let index = lines.firstIndex(where: { $0.hasPrefix("\(option.id)=") }) else {
                throw DataSourceError.missingScript(name)
            }
            // Single quotes: the shell takes everything inside literally.
            lines[index] = "\(option.id)='\(value.replacingOccurrences(of: "'", with: "'\\''"))'"
            text = lines.joined(separator: "\n")
        }
        return text
    }

    /// Copies the scripts into `widgetsDirectory/scripts`.
    ///
    /// A file already there is never overwritten: if it is identical it is used as it is, otherwise the
    /// new one gets a numbered name (`weather-2.sh`), so a script the user edited, or one with another
    /// city, stays untouched.
    public func install(in widgetsDirectory: URL, values: [String: String] = [:]) throws -> InstalledDataSource {
        // Read and check everything before writing anything.
        let main = try scriptText(script, values: values)
        let controls = try controlScripts.map { ($0, try scriptText($0)) }
        let folder = widgetsDirectory.appendingPathComponent("scripts", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let installed = try Self.write(main, named: script, in: folder)
            var paths: [String: String] = [:]
            for (name, text) in controls {
                paths[name] = "./scripts/\(try Self.write(text, named: name, in: folder))"
            }
            return InstalledDataSource(
                source: SourceSpec(script: "./scripts/\(installed)", interval: interval, timeout: timeout),
                controlScripts: paths)
        } catch {
            throw DataSourceError.io(error.localizedDescription)
        }
    }

    /// Returns the name the text was found or written under.
    private static func write(_ text: String, named name: String, in folder: URL) throws -> String {
        let base = (name as NSString).deletingPathExtension
        var candidate = name
        var number = 2
        while true {
            let url = folder.appendingPathComponent(candidate)
            guard FileManager.default.fileExists(atPath: url.path) else {
                try text.write(to: url, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
                return candidate
            }
            if (try? String(contentsOf: url, encoding: .utf8)) == text { return candidate }
            candidate = "\(base)-\(number).sh"
            number += 1
        }
    }
}
