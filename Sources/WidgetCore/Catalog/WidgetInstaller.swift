import Foundation

/// Saves a widget made in the editor.
public enum WidgetInstaller {
    /// First line of the files the editor writes.
    static let header = "# Made with the DeskWidgets editor.\n"

    /// Writes `definition` as a new widget in `widgetsDirectory`, with the bundled scripts it runs.
    ///
    /// Existing files are never overwritten; the widget file is named after `definition.name`.
    /// - Parameters:
    ///   - dataSource: Where the data comes from, so that `values` (its options, such as the city)
    ///     can be filled into its script.
    ///   - script: The user's own script, when the data comes from one.
    ///   - pictures: Name of a bundled folder of pictures to copy too (the photos of the slideshow).
    /// - Returns: The new widget file.
    @discardableResult
    public static func install(_ definition: WidgetDefinition, dataSource: DataSource? = nil,
                               values: [String: String] = [:], script: CustomScript? = nil,
                               pictures: String? = nil, in widgetsDirectory: URL) throws -> URL {
        guard Scaffold.isValidName(definition.name) else { throw ScaffoldError.invalidName(definition.name) }
        let file = widgetsDirectory.appendingPathComponent("\(definition.name).yaml")
        let fm = FileManager.default
        guard !fm.fileExists(atPath: file.path) else { throw ScaffoldError.alreadyExists(file.lastPathComponent) }

        // Read and check every script before writing anything.
        var scripts: [String: String] = [:]
        for path in definition.scriptPaths {
            let name = (path as NSString).lastPathComponent
            if let script, path == definition.source?.script {
                // One that is already in the folder stays where it is.
                if script.pathInWidgetsFolder == nil { scripts[path] = script.text }
            } else if let dataSource, name == dataSource.script {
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
            try fm.createDirectory(at: scripts.isEmpty ? widgetsDirectory : folder, withIntermediateDirectories: true)
            var installed: [String: String] = [:]
            for (path, text) in scripts.sorted(by: { $0.key < $1.key }) {
                let name = try BundledFiles.write(text, named: (path as NSString).lastPathComponent, in: folder)
                installed[path] = "./scripts/\(name)"
            }
            if let pictures { try copy(pictures: pictures, to: widgetsDirectory) }
            let yaml = try WidgetWriter.yaml(for: definition.replacingScriptPaths(installed))
            try (header + yaml).write(to: file, atomically: true, encoding: .utf8)
        } catch {
            throw DataSourceError.io(error.localizedDescription)
        }
        return file
    }

    /// Copies `images/<name>/`, if there is one bundled, unless the folder is already there.
    private static func copy(pictures name: String, to widgetsDirectory: URL) throws {
        guard let bundled = BundledFiles.url("images/\(name)") else { return }
        let images = widgetsDirectory.appendingPathComponent("images", isDirectory: true)
        let target = images.appendingPathComponent(name, isDirectory: true)
        guard !FileManager.default.fileExists(atPath: target.path) else { return }
        try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: bundled, to: target)
    }
}
