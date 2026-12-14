import Foundation

/// Where widgets live in the widgets folder.
///
/// A widget has a folder of its own, `widgets/<name>/`, with `widget.yaml` and its `scripts` and
/// `images`. A single `widgets/<name>.yaml`, sharing `widgets/scripts` with others, is read too.
public enum WidgetLayout {
    public static let fileName = "widget.yaml"
    /// The folders single files share: no widget takes these names.
    private static let reserved: Set<String> = ["scripts", "images"]

    /// Every widget file in `widgetsDirectory`, both ways of keeping one.
    public static func files(in widgetsDirectory: URL) -> [URL] {
        let fm = FileManager.default
        let entries = (try? fm.contentsOfDirectory(atPath: widgetsDirectory.path)) ?? []
        return entries.sorted().compactMap { entry in
            let url = widgetsDirectory.appendingPathComponent(entry)
            if ["yaml", "yml"].contains(url.pathExtension.lowercased()) { return url }
            guard !entry.hasPrefix(".") else { return nil }
            let inside = url.appendingPathComponent(fileName)
            return fm.fileExists(atPath: inside.path) ? inside : nil
        }
    }

    /// The file a new widget called `name` is written to.
    public static func file(for name: String, in widgetsDirectory: URL) -> URL {
        widgetsDirectory.appendingPathComponent(name, isDirectory: true).appendingPathComponent(fileName)
    }

    /// The file of the widget kept under `name`, whichever way it is kept.
    public static func existingFile(for name: String, in widgetsDirectory: URL) -> URL? {
        [widgetsDirectory.appendingPathComponent("\(name).yaml"), widgetsDirectory.appendingPathComponent("\(name).yml"),
         file(for: name, in: widgetsDirectory)].first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Whether a new widget cannot be called `name`.
    public static func isTaken(_ name: String, in widgetsDirectory: URL) -> Bool {
        reserved.contains(name.lowercased()) || existingFile(for: name, in: widgetsDirectory) != nil
            || FileManager.default.fileExists(atPath: widgetsDirectory.appendingPathComponent(name).path)
    }

    /// Whether `file` is in a folder of its own.
    public static func hasOwnFolder(_ file: URL) -> Bool { file.lastPathComponent == fileName }

    /// How messages call a widget file: `clock/widget.yaml`, or `clock.yaml`.
    public static func label(_ file: URL) -> String {
        hasOwnFolder(file) ? "\(file.deletingLastPathComponent().lastPathComponent)/\(fileName)" : file.lastPathComponent
    }

    /// The config folder of a widget file that is in its place.
    public static func configDirectory(of file: URL) -> URL {
        let folder = file.deletingLastPathComponent()
        return (hasOwnFolder(file) ? folder.deletingLastPathComponent() : folder).deletingLastPathComponent()
    }
}
